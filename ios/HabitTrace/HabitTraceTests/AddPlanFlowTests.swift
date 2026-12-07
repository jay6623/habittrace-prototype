import Foundation
import Testing
@testable import HabitTrace

extension StubbedNetworkSuites {

/// The "Add a Plan" run as Shortcuts and Siri drive it: structured
/// parameters, questions for what is missing, a read-back whenever a value
/// was interpreted or defaulted, nothing saved on cancel, and no duplicate
/// plan on a repeat. Runs against the stubbed backend so the saved body is
/// checked too.
@MainActor
@Suite
struct AddPlanFlowTests {
    private let calendar = Calendar.current
    // Tuesday 10 Nov 2026, 1:07 PM local time.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 13, minute: 7))!

    @MainActor
    final class Script {
        var title: String?
        var startTime: Date?
        var duration: Int?
        var cancels = false

        private(set) var prompts: [String] = []
        private(set) var confirmation: String?

        var conversation: PlanConversation {
            PlanConversation(
                askTitle: { [self] prompt in
                    prompts.append(prompt)
                    return title ?? ""
                },
                askStartTime: { [self] prompt in
                    prompts.append(prompt)
                    return startTime
                },
                askDuration: { [self] prompt in
                    prompts.append(prompt)
                    return duration
                },
                confirm: { [self] summary in
                    confirmation = summary
                        .replacingOccurrences(of: "\u{202F}", with: " ")
                        .replacingOccurrences(of: "\u{00A0}", with: " ")
                    if cancels { throw CancellationError() }
                }
            )
        }
    }

    private func date(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: hour, minute: minute))!
    }

    /// The clock text the app would speak, in the test device's 12- or
    /// 24-hour style, with plain spaces.
    private func clock(_ hour: Int, _ minute: Int = 0) -> String {
        TaskTimeFormatting.displayTime(date(hour, minute))
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    private func makeService() -> PlanIntentService {
        PlanIntentService(
            taskService: TaskService(apiClient: APIClient(session: StubURLProtocol.makeSession())),
            tokenProvider: { "token" },
            now: { now }
        )
    }

    private func taskJSON(id: String, title: String, time: String, status: String = "pending") -> [String: Any] {
        [
            "id": id, "user_id": "u", "title": title, "task_category": "Work",
            "planned_date": "2026-11-10", "planned_start_time": time, "planned_duration_min": 30,
            "importance": 3, "energy_level": 3, "focus_level": 3, "total_tasks_today": 1,
            "task_status": status, "created_at": "c",
        ]
    }

    /// Backend with the given same-day plans that echoes creations.
    private func stubBackend(existing: [[String: Any]] = []) {
        let list = StubURLProtocol.encode(existing)
        let created = StubURLProtocol.encode(taskJSON(id: "new", title: "Write report", time: "2:00 PM"))
        StubURLProtocol.install { request in
            request.method == "POST" ? .json(201, created) : .json(200, list)
        }
    }

    private func run(_ input: StructuredPlanFlow.Input, script: Script, service: PlanIntentService) async throws -> NaturalLanguagePlanOutcome {
        try await StructuredPlanFlow.run(input: input, now: now, calendar: calendar, conversation: script.conversation, service: service)
    }

    private var writes: [StubURLProtocol.RecordedRequest] {
        StubURLProtocol.recordedRequests.filter { $0.method == "POST" }
    }

    // Fully structured Shortcuts input: title, start, length, and category
    // all supplied by the user, so nothing was interpreted and no prompt.
    @Test func fullyStructuredInputSavesWithoutQuestionsOrConfirmation() async throws {
        stubBackend()
        let script = Script()

        let outcome = try await run(
            StructuredPlanFlow.Input(utterance: "Write report", explicitStart: date(14), explicitDuration: 45, explicitCategory: .work),
            script: script,
            service: makeService()
        )

        #expect(script.prompts.isEmpty)
        #expect(script.confirmation == nil)
        #expect(outcome.request.needsConfirmation == false)
        let body = try #require(writes.first?.body)
        #expect(body["title"] as? String == "Write report")
        #expect(body["planned_duration_min"] as? Int == 45)
        #expect(body["task_category"] as? String == "Work")
        #expect(body["planned_date"] as? String == "2026-11-10")
        StubURLProtocol.reset()
    }

    // A structured run that leaves the length out gets the default read back.
    @Test func structuredInputWithDefaultedLengthIsConfirmedFirst() async throws {
        stubBackend()
        let script = Script()

        _ = try await run(
            StructuredPlanFlow.Input(utterance: "Write report", explicitStart: date(14), explicitCategory: .work),
            script: script,
            service: makeService()
        )

        #expect(script.prompts.isEmpty)
        #expect(script.confirmation == "Add “Write report” today at \(clock(14)) for 30 min under Work? 30 min is your default length.")
        #expect(writes.first?.body?["planned_duration_min"] as? Int == 30)
        StubURLProtocol.reset()
    }

    // Missing parameters are asked for, then the interpreted result is confirmed.
    @Test func missingStartTimeIsAskedThenConfirmed() async throws {
        stubBackend()
        let script = Script()
        script.startTime = date(15, 30)

        let outcome = try await run(StructuredPlanFlow.Input(utterance: "Write report"), script: script, service: makeService())

        #expect(script.prompts == ["What time should “Write report” start?"])
        #expect(script.confirmation == "Add “Write report” today at \(clock(15, 30)) for 30 min? 30 min is your default length.")
        #expect(outcome.result.createdTask?.id == "new")
        #expect(writes.count == 1)
        StubURLProtocol.reset()
    }

    @Test func missingTitleIsAskedFor() async throws {
        stubBackend()
        let script = Script()
        script.title = "Write report"

        _ = try await run(
            StructuredPlanFlow.Input(utterance: "", explicitStart: date(14), explicitDuration: 30, explicitCategory: .work),
            script: script,
            service: makeService()
        )

        // The structured time, length, and category already count as details.
        #expect(script.prompts == ["I have the details. What should I call this plan?"])
        #expect(writes.first?.body?["title"] as? String == "Write report")
        StubURLProtocol.reset()
    }

    @Test func noAnswerForStartTimeSavesNothing() async {
        stubBackend()
        let script = Script()

        await #expect(throws: PlanIntentError.missingStartTime) {
            try await run(StructuredPlanFlow.Input(utterance: "Write report"), script: script, service: makeService())
        }
        #expect(writes.isEmpty)
        StubURLProtocol.reset()
    }

    // Cancelling the read-back writes nothing.
    @Test func cancelledConfirmationSavesNothing() async {
        stubBackend()
        let script = Script()
        script.cancels = true

        await #expect(throws: CancellationError.self) {
            try await run(StructuredPlanFlow.Input(utterance: "Write report", explicitStart: date(14)), script: script, service: makeService())
        }
        #expect(script.confirmation != nil)
        #expect(writes.isEmpty)
        StubURLProtocol.reset()
    }

    // Free-form sentences are always read back, exactly as before.
    @Test func parsedSentenceIsAlwaysConfirmed() async throws {
        stubBackend()
        let script = Script()

        let outcome = try await run(StructuredPlanFlow.Input(utterance: "Write report at 2 PM for 45 minutes"), script: script, service: makeService())

        #expect(outcome.request.needsConfirmation)
        #expect(script.confirmation == "Add “Write report” today at \(clock(14)) for 45 min under Work? I guessed the category.")
        StubURLProtocol.reset()
    }

    // A repeat of the same plan on the same day returns the existing one.
    @Test func duplicateRequestReturnsTheExistingPlanWithoutCreating() async throws {
        stubBackend(existing: [taskJSON(id: "existing", title: "Write report", time: "2:00 PM")])
        let script = Script()

        let outcome = try await run(
            StructuredPlanFlow.Input(utterance: "Write report", explicitStart: date(14), explicitDuration: 30, explicitCategory: .work),
            script: script,
            service: makeService()
        )

        if case .duplicate(let task) = outcome.result {
            #expect(task.id == "existing")
        } else {
            Issue.record("expected the existing plan to be returned")
        }
        #expect(writes.isEmpty)
        StubURLProtocol.reset()
    }
}

}

private extension PlanIntentService.AddResult {
    var createdTask: HabitTraceTask? {
        if case .created(let task) = self { return task }
        return nil
    }
}
