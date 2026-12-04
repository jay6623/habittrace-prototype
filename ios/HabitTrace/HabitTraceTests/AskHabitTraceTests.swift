import Foundation
import Testing
@testable import HabitTrace

// MARK: - Policy

/// Open questions go to the coach; clearly imperative requests to change
/// preferences, draft a schedule, or add plans are declined on the device.
/// This is a courtesy filter; the backend's read-only mode is the boundary.
struct CoachQuestionPolicyTests {
    @Test(arguments: [
        "I have two hours free tonight. Based on my schedule and task history, what should I work on?",
        "Why do my Study plans keep failing?",
        "When do I complete focused work most reliably?",
        "Should I schedule my gym session earlier in the day?",
        "What are my current preferences for day start and end?",
        "How did last week go compared with the week before?",
        "Is it a good idea to add more buffer between my plans?",
    ])
    func openQuestionsAreForwarded(question: String) {
        #expect(CoachQuestionPolicy.verdict(for: question) == .ask, "\(question)")
    }

    @Test(arguments: [
        ("Set my day start to 8 AM", "preferences"),
        ("Please change my coaching style to direct", "preferences"),
        ("Remember that my working hours end at 6", "preferences"),
        ("Plan my day: finish my report, go to the gym, and buy groceries.", "schedule draft"),
        ("Can you generate a daily schedule for tomorrow", "schedule draft"),
        ("Add a task called laundry at 5 PM", "add anything"),
        ("Schedule a study session tomorrow at 9", "add anything"),
        ("Remind me to call mom tonight", "add anything"),
    ])
    func writeRequestsAreDeclinedWithAReason(question: String, fragment: String) {
        guard case .decline(let reason) = CoachQuestionPolicy.verdict(for: question) else {
            Issue.record("expected a decline for: \(question)")
            return
        }
        #expect(reason.contains(fragment), "\(question) → \(reason)")
        #expect(reason.hasPrefix("From Siri I can only answer questions"))
    }
}

// MARK: - Formatting

/// Markdown becomes speakable sentences; long replies are cut at a
/// sentence boundary while the full text is kept.
struct SpokenAnswerFormatterTests {
    @Test func markdownIsFlattenedIntoSentences() {
        let markdown = """
        ## Tonight's pick

        Work on **Capstone slides** first — it's your *highest-priority* pending plan.

        - It fits the 2 hours you have
        - Your success rate after 7 PM is `72%` ([details](https://example.com))

        | Plan | Minutes |
        |------|---------|
        | Slides | 60 |

        ```json
        {"ignored": true}
        ```
        > Then review algorithms if time remains
        """
        let text = SpokenAnswerFormatter.plainText(fromMarkdown: markdown)
        #expect(text == "Tonight's pick. Work on Capstone slides first — it's your highest-priority pending plan. It fits the 2 hours you have. Your success rate after 7 PM is 72% (details). Plan, Minutes. Slides, 60. Then review algorithms if time remains.")
        #expect(text.contains("`") == false)
        #expect(text.contains("**") == false)
        #expect(text.contains("ignored") == false)
    }

    @Test func shortRepliesAreSpokenWhole() {
        let (spoken, shortened) = SpokenAnswerFormatter.spoken(from: "Work on your slides first. Then rest.", limit: 100)
        #expect(spoken == "Work on your slides first. Then rest.")
        #expect(shortened == false)
    }

    @Test func longRepliesStopAtASentenceBoundary() {
        let text = "First sentence is here. Second sentence follows it. Third sentence would push past the limit entirely."
        // The first two sentences are 51 characters together.
        let (spoken, shortened) = SpokenAnswerFormatter.spoken(from: text, limit: 55)
        #expect(spoken == "First sentence is here. Second sentence follows it.")
        #expect(shortened)
    }

    @Test func aSingleOverlongSentenceIsCutAtAWord() {
        let text = String(repeating: "word ", count: 40).trimmingCharacters(in: .whitespaces)
        let (spoken, shortened) = SpokenAnswerFormatter.spoken(from: text, limit: 23)
        #expect(spoken == "word word word word…")
        #expect(shortened)
    }

    @Test func answersCarryTimeoutAndProposalNotes() {
        let answer = CoachAnswer.answered(question: "q", markdown: "Do **this** first.", timedOut: true, receivedProposal: true)
        #expect(answer.fullText == "Do this first.")
        #expect(answer.spokenText == "Do this first. That's as far as the coach got before time ran out. The coach also drafted a proposal. Review it in the HabitTrace Coach before anything is added.")
        #expect(answer.kind == .answered)

        let declined = CoachAnswer.declined(question: "q", reason: "No.")
        #expect(declined.kind == .declined)
        #expect(declined.spokenText == "No.")
    }
}

// MARK: - Stream parsing

/// The mode acknowledgement is a first-class event; everything else parses
/// as before.
struct ReadOnlyStreamParsingTests {
    @Test func modeFramesBecomeEvents() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        #expect(try ChatStreamParser.events(fromLine: "data: {\"mode\": \"read_only\"}", decoder: decoder) == [.mode("read_only")])
        #expect(try ChatStreamParser.events(fromLine: "data: {\"token\": \"hi\"}", decoder: decoder) == [.token("hi")])
        #expect(try ChatStreamParser.events(fromLine: "data: [DONE]", decoder: decoder) == [.done])
    }
}

// MARK: - Service against the stubbed backend

extension StubbedNetworkSuites {

/// The question goes to `POST /chat` exactly as spoken with `read_only`
/// set, only after `/health` confirms the backend enforces it, and only
/// an acknowledged stream is trusted. Failures become spoken errors and
/// nothing else is ever requested.
@MainActor
@Suite
struct CoachQuestionServiceTests {
    private func makeService(token: String? = "token", timeout: Duration = .seconds(5)) -> CoachQuestionService {
        CoachQuestionService(
            apiClient: APIClient(session: StubURLProtocol.makeSession()),
            tokenProvider: {
                guard let token else { throw PlanIntentError.signedOut }
                return token
            },
            timeout: timeout,
            timeZoneName: "Asia/Kuala_Lumpur",
            spokenLimit: 120
        )
    }

    nonisolated private static func sse(_ frames: [String], acknowledged: Bool = true) -> Data {
        let all = (acknowledged ? [json(["mode": "read_only"])] : []) + frames
        return Data(all.map { "data: \($0)\n\n" }.joined().utf8)
    }

    nonisolated private static func json(_ object: [String: Any]) -> String {
        String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    }

    /// `/health` as the upgraded backend reports it, or an older shape.
    nonisolated private static func health(supportsReadOnly: Bool?) -> Data {
        var body: [String: Any] = [
            "status": "ok", "ready": true, "ml_models_loaded": true, "ai_v2_models_loaded": true,
            "supabase_configured": true, "ai_supabase_configured": true, "auth_supabase_configured": true,
        ]
        if let supportsReadOnly { body["coach_read_only_supported"] = supportsReadOnly }
        return StubURLProtocol.encode(body)
    }

    /// Routes the stub: `/health` to the given body, everything else to `chat`.
    nonisolated private static func install(
        health: Data? = health(supportsReadOnly: true),
        chat: @escaping @Sendable (StubURLProtocol.RecordedRequest) throws -> StubURLProtocol.Response
    ) {
        StubURLProtocol.install { request in
            if request.path.hasSuffix("/health") {
                guard let health else { return .detail(500, "health unavailable") }
                return .json(200, health)
            }
            return try chat(request)
        }
    }

    private let question = "I have two hours free tonight. Based on my schedule and task history, what should I work on?"

    @Test func checksCapabilityThenForwardsTheQuestionReadOnly() async throws {
        let body = Self.sse([
            Self.json(["conversation_id": "conv-1"]),
            Self.json(["token": "Based on your schedule, "]),
            Self.json(["token": "work on **Capstone slides** first.\n\n- It is high priority\n- It fits your two hours"]),
            Self.json(["chart": ["chart_type": "bar", "title": "ignored"]]),
            "[DONE]",
        ])
        Self.install { _ in .json(200, body) }

        let answer = try await makeService().ask(question)

        #expect(answer.kind == .answered)
        #expect(answer.fullText == "Based on your schedule, work on Capstone slides first. It is high priority. It fits your two hours.")
        #expect(answer.spokenText == answer.fullText)
        #expect(answer.wasShortened == false)
        #expect(answer.timedOut == false)
        #expect(answer.receivedProposal == false)

        let requests = StubURLProtocol.recordedRequests
        #expect(requests.map(\.method) == ["GET", "POST"], "one capability check, one chat turn, nothing else")
        #expect(requests.map(\.path) == ["/health", "/chat"])
        let sent = try #require(requests[1].body)
        #expect(sent["message"] as? String == question, "the dictated question is forwarded verbatim")
        #expect(sent["read_only"] as? Bool == true, "the backend is asked to enforce read-only mode")
        #expect((sent["history"] as? [Any])?.isEmpty == true)
        #expect(sent["conversation_id"] is NSNull || sent["conversation_id"] == nil)
        #expect(sent["timezone_name"] as? String == "Asia/Kuala_Lumpur")
        StubURLProtocol.reset()
    }

    @Test func backendsWithoutReadOnlySupportAreNeverAsked() async {
        Self.install(health: Self.health(supportsReadOnly: nil)) { _ in .detail(500, "chat must not be called") }
        await #expect(throws: CoachIntentError.readOnlyUnavailable) {
            try await makeService().ask(question)
        }
        #expect(StubURLProtocol.recordedRequests.map(\.path) == ["/health"])

        Self.install(health: Self.health(supportsReadOnly: false)) { _ in .detail(500, "chat must not be called") }
        await #expect(throws: CoachIntentError.readOnlyUnavailable) {
            try await makeService().ask(question)
        }
        #expect(StubURLProtocol.recordedRequests.map(\.path) == ["/health"])

        Self.install(health: nil) { _ in .detail(500, "chat must not be called") }
        await #expect(throws: CoachIntentError.unavailable("health unavailable")) {
            try await makeService().ask(question)
        }
        #expect(StubURLProtocol.recordedRequests.map(\.path) == ["/health"])
        StubURLProtocol.reset()
    }

    @Test func unacknowledgedStreamsAreDiscarded() async {
        // A server that advertises support but answers without the mode frame
        // (for example an older instance behind the same load balancer).
        let body = Self.sse([Self.json(["token": "An answer that ran with write tools available."]), "[DONE]"], acknowledged: false)
        Self.install { _ in .json(200, body) }

        await #expect(throws: CoachIntentError.readOnlyUnavailable) {
            try await makeService().ask(question)
        }
        StubURLProtocol.reset()
    }

    @Test func longAnswersAreShortenedForSpeechButKeptInTheResult() async throws {
        let long = (1...8).map { "Sentence number \($0) explains another part of the reasoning." }.joined(separator: " ")
        let body = Self.sse([Self.json(["token": long]), "[DONE]"])
        Self.install { _ in .json(200, body) }

        let answer = try await makeService().ask(question)

        #expect(answer.wasShortened)
        #expect(answer.fullText == long)
        #expect(answer.spokenText.count <= 120)
        #expect(answer.spokenText.hasSuffix("."))
        #expect(answer.spokenText.hasPrefix("Sentence number 1"))
        StubURLProtocol.reset()
    }

    @Test func proposalsAreReportedNeverConfirmed() async throws {
        let proposal: [String: Any] = [
            "id": "p1",
            "task": ["title": "Laundry", "task_category": "Other", "planned_start_time": "17:00", "planned_date": "2026-11-22", "planned_duration_min": 30, "importance": 3, "energy_level": 3, "focus_level": 3, "total_tasks_today": 1],
            "options": [["start": "2026-11-22T17:00:00+08:00", "end": "2026-11-22T17:30:00+08:00", "score": 0.7, "reasons": ["free"]]],
        ]
        let body = Self.sse([Self.json(["token": "I found a slot at 5 PM."]), Self.json(["proposal": proposal]), "[DONE]"])
        Self.install { _ in .json(200, body) }

        let answer = try await makeService().ask("When would be a good time for laundry?")

        #expect(answer.receivedProposal)
        #expect(answer.spokenText.hasSuffix("Review it in the HabitTrace Coach before anything is added."))
        #expect(StubURLProtocol.recordedRequests.map(\.path) == ["/health", "/chat"], "no confirm or dismiss call follows")
        StubURLProtocol.reset()
    }

    @Test func coachErrorFramesBecomeSpokenErrors() async {
        let body = Self.sse([Self.json(["error": "OPENAI_API_KEY is required when LLM_PROVIDER=openai."]), "[DONE]"])
        Self.install { _ in .json(200, body) }

        await #expect(throws: CoachIntentError.coach("OPENAI_API_KEY is required when LLM_PROVIDER=openai.")) {
            try await makeService().ask(question)
        }
        StubURLProtocol.reset()
    }

    @Test func httpFailuresAreMappedForSiri() async {
        Self.install { _ in .detail(429, "Too many requests.") }
        await #expect(throws: CoachIntentError.rateLimited) {
            try await makeService().ask(question)
        }

        Self.install { _ in .detail(503, "Database is not configured.") }
        await #expect(throws: CoachIntentError.unavailable("Database is not configured.")) {
            try await makeService().ask(question)
        }

        let empty = Self.sse(["[DONE]"])
        Self.install { _ in .json(200, empty) }
        await #expect(throws: CoachIntentError.noAnswer) {
            try await makeService().ask(question)
        }
        StubURLProtocol.reset()
    }

    @Test func slowCoachesHitTheDeadlineInsteadOfHangingSiri() async {
        Self.install { _ in
            Thread.sleep(forTimeInterval: 1.5)
            return .json(200, Data("data: {\"token\": \"late\"}\n\n".utf8))
        }

        let started = ContinuousClock.now
        await #expect(throws: CoachIntentError.timedOut) {
            try await makeService(timeout: .milliseconds(300)).ask(question)
        }
        #expect(ContinuousClock.now - started < .seconds(1.2), "the deadline, not the slow server, ends the wait")
        StubURLProtocol.reset()
    }

    @Test func declinedAndEmptyQuestionsNeverReachTheNetwork() async throws {
        StubURLProtocol.install { _ in .detail(500, "should not be called") }

        let declined = try await makeService().ask("Set my day start to 8 AM")
        #expect(declined.kind == .declined)
        #expect(declined.spokenText.hasPrefix("From Siri I can only answer questions"))

        await #expect(throws: CoachIntentError.emptyQuestion) {
            try await makeService().ask("   ")
        }
        await #expect(throws: PlanIntentError.signedOut) {
            try await makeService(token: nil).ask(question)
        }
        #expect(StubURLProtocol.recordedRequests.isEmpty)
        StubURLProtocol.reset()
    }

    /// The Coach tab's own requests are unchanged: no `read_only` key is
    /// sent unless a caller asks for it.
    @Test func defaultChatRequestsOmitReadOnly() async throws {
        let body = Data("data: {\"token\": \"hi\"}\n\ndata: [DONE]\n\n".utf8)
        StubURLProtocol.install { _ in .json(200, body) }
        let client = APIClient(session: StubURLProtocol.makeSession())

        var events: [ChatStreamEvent] = []
        for try await event in client.streamChat(accessToken: "t", message: "hello", history: [], conversationID: nil, timezoneName: "UTC") {
            events.append(event)
        }

        #expect(events == [.token("hi"), .done])
        let sent = try #require(StubURLProtocol.recordedRequests.first?.body)
        #expect(sent["read_only"] == nil, "PWA-parity requests carry no read-only flag")
        #expect(sent["message"] as? String == "hello")
        StubURLProtocol.reset()
    }
}

}
