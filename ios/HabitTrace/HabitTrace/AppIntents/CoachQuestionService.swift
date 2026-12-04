import Foundation

/// Sends one spoken question to the existing AI Coach (`POST /chat`, the
/// same authenticated SSE stream the Coach tab uses) and turns the reply
/// into something Siri can say.
///
/// Read-only by construction on this side: the only request made is the
/// chat turn itself, with no history and no conversation to continue;
/// proposals the coach attaches are never confirmed, and the confirm,
/// dismiss, and preference endpoints are never called. The stream is read
/// under a deadline so Siri is never left waiting.
@MainActor
final class CoachQuestionService {
    typealias TokenProvider = @Sendable () async throws -> String

    private let apiClient: APIClient
    private let tokenProvider: TokenProvider
    private let timeout: Duration
    private let timeZoneName: String
    private let spokenLimit: Int

    nonisolated init(
        apiClient: APIClient,
        tokenProvider: @escaping TokenProvider = PlanIntentAuth.accessToken,
        timeout: Duration = .seconds(25),
        timeZoneName: String = TimeZone.current.identifier,
        spokenLimit: Int = SpokenAnswerFormatter.defaultSpokenLimit
    ) {
        self.apiClient = apiClient
        self.tokenProvider = tokenProvider
        self.timeout = timeout
        self.timeZoneName = timeZoneName
        self.spokenLimit = spokenLimit
    }

    func ask(_ question: String) async throws -> CoachAnswer {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw CoachIntentError.emptyQuestion }

        if case .decline(let reason) = CoachQuestionPolicy.verdict(for: trimmed) {
            return .declined(question: trimmed, reason: reason)
        }

        let token = try await tokenProvider()

        // Fail closed: the question is sent only to a backend that declares
        // support for read-only turns. Older deployments would silently
        // ignore the flag and keep their write tools available.
        let health: HealthResponse
        do {
            health = try await apiClient.fetchHealth(accessToken: token)
        } catch {
            throw CoachIntentError.unavailable(ErrorPresentation.message(for: error))
        }
        guard health.coachReadOnlySupported == true else {
            throw CoachIntentError.readOnlyUnavailable
        }

        let stream = apiClient.streamChat(
            accessToken: token,
            message: trimmed,
            history: [],
            conversationID: nil,
            timezoneName: timeZoneName,
            readOnly: true
        )

        let collector = StreamCollector()
        let outcome: StreamOutcome
        do {
            outcome = try await Self.consume(stream, into: collector, timeout: timeout)
        } catch let error as ChatStreamError {
            throw CoachIntentError.coach(error.message)
        } catch let error as PlanIntentError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if (error as? APIError)?.statusCode == 429 {
                throw CoachIntentError.rateLimited
            }
            throw CoachIntentError.unavailable(ErrorPresentation.message(for: error))
        }

        let snapshot = collector.snapshot()
        let text = snapshot.text.trimmingCharacters(in: .whitespacesAndNewlines)

        // The acknowledgement is the first frame of a read-only turn. Without
        // it the answer is discarded: the server that produced it may not
        // have enforced the mode.
        guard snapshot.sawReadOnlyAck else {
            if case .timedOut = outcome, text.isEmpty { throw CoachIntentError.timedOut }
            throw CoachIntentError.readOnlyUnavailable
        }

        switch outcome {
        case .timedOut:
            // A partial reply is worth speaking only when it has a whole sentence.
            guard text.contains(where: { ".!?".contains($0) }) else { throw CoachIntentError.timedOut }
            return .answered(question: trimmed, markdown: text, timedOut: true, receivedProposal: snapshot.sawProposal, spokenLimit: spokenLimit)
        case .finished:
            guard !text.isEmpty else { throw CoachIntentError.noAnswer }
            return .answered(question: trimmed, markdown: text, timedOut: false, receivedProposal: snapshot.sawProposal, spokenLimit: spokenLimit)
        }
    }

    // MARK: - Bounded stream reading

    nonisolated enum StreamOutcome: Sendable {
        case finished
        case timedOut
    }

    /// Reads the stream until `[DONE]` or the deadline, whichever is first.
    /// Errors from the stream propagate. At the deadline the caller is
    /// resumed immediately and the request is cancelled in the background,
    /// so a stalled connection never holds Siri past the limit.
    nonisolated static func consume(
        _ stream: AsyncThrowingStream<ChatStreamEvent, Error>,
        into collector: StreamCollector,
        timeout: Duration
    ) async throws -> StreamOutcome {
        let gate = OnceContinuation<StreamOutcome>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                gate.arm(continuation)
                let consumer = Task {
                    do {
                        for try await event in stream {
                            switch event {
                            case .token(let piece):
                                collector.append(piece)
                            case .proposal:
                                collector.markProposal()
                            case .mode(let mode) where mode == "read_only":
                                collector.markReadOnlyAck()
                            case .conversation, .chart, .mode, .done:
                                break
                            }
                        }
                        gate.resume(.success(.finished))
                    } catch {
                        gate.resume(.failure(error))
                    }
                }
                let timer = Task {
                    try? await Task.sleep(for: timeout)
                    gate.resume(.success(.timedOut))
                }
                gate.setCleanup {
                    consumer.cancel()
                    timer.cancel()
                }
            }
        } onCancel: {
            gate.resume(.failure(CancellationError()))
        }
    }
}

/// Resumes a continuation exactly once from whichever task finishes
/// first, then runs a cleanup that cancels the others.
nonisolated final class OnceContinuation<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?
    private var cleanup: (@Sendable () -> Void)?
    private var resumed = false

    func arm(_ continuation: CheckedContinuation<Value, Error>) {
        lock.withLock { self.continuation = continuation }
    }

    /// Runs immediately if the continuation has already been resumed.
    func setCleanup(_ cleanup: @escaping @Sendable () -> Void) {
        let runNow = lock.withLock { () -> Bool in
            if resumed { return true }
            self.cleanup = cleanup
            return false
        }
        if runNow { cleanup() }
    }

    func resume(_ result: Result<Value, Error>) {
        let (continuation, cleanup) = lock.withLock { () -> (CheckedContinuation<Value, Error>?, (@Sendable () -> Void)?) in
            guard !resumed else { return (nil, nil) }
            resumed = true
            let pair = (self.continuation, self.cleanup)
            self.continuation = nil
            self.cleanup = nil
            return pair
        }
        guard let continuation else { return }
        continuation.resume(with: result)
        cleanup?()
    }
}

/// Collects streamed text so a partial reply survives a timeout.
nonisolated final class StreamCollector: @unchecked Sendable {
    struct Snapshot: Sendable {
        var text: String
        var sawProposal: Bool
        var sawReadOnlyAck: Bool
    }

    private let lock = NSLock()
    private var text = ""
    private var sawProposal = false
    private var sawReadOnlyAck = false

    func append(_ piece: String) {
        lock.withLock { text += piece }
    }

    func markProposal() {
        lock.withLock { sawProposal = true }
    }

    func markReadOnlyAck() {
        lock.withLock { sawReadOnlyAck = true }
    }

    func snapshot() -> Snapshot {
        lock.withLock { Snapshot(text: text, sawProposal: sawProposal, sawReadOnlyAck: sawReadOnlyAck) }
    }
}
