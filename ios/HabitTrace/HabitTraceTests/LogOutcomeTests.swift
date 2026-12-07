import Foundation
import Testing
@testable import HabitTrace

// MARK: - Parser

/// Spoken outcome reports become structured drafts; nothing is guessed.
struct OutcomeReportParserTests {
    private let calendar = Calendar.current
    // Wednesday 2 Dec 2026, 8:30 PM local time.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20, minute: 30))!

    private func parse(_ text: String) -> OutcomeReport {
        OutcomeReportParser.parse(text, now: now, calendar: calendar)
    }

    private var today: Date { calendar.startOfDay(for: now) }

    @Test func finishedPresentationIsCompleted() {
        let report = parse("I finished my Capstone presentation.")
        #expect(report.activity == "Capstone presentation")
        #expect(report.result == .completed)
        #expect(report.resultSource == .stated)
        #expect(report.minutes == nil)
        #expect(report.day == nil)
    }

    @Test func completedInMinutesReadsTheDuration() {
        let report = parse("I completed my operating systems reading in 45 minutes.")
        #expect(report.activity == "Operating systems reading")
        #expect(report.result == .completed)
        #expect(report.minutes == 45)
    }

    @Test func studiedButDidNotFinishIsNotCompletedWithMinutes() {
        let report = parse("I studied algorithms for 20 minutes but didn't finish.")
        #expect(report.activity == "Studied algorithms")
        #expect(report.result == .notCompleted)
        #expect(report.didNotStart == false)
        #expect(report.minutes == 20)
    }

    @Test func couldNotCompleteTodayPinsTheDay() {
        let report = parse("I couldn't complete my workout today.")
        #expect(report.activity == "Workout")
        #expect(report.result == .notCompleted)
        #expect(report.day == today)
    }

    @Test func plainPastTenseIsInferredCompleted() {
        let report = parse("I worked out for 30 minutes.")
        #expect(report.activity == "Worked out")
        #expect(report.result == .completed)
        #expect(report.resultSource == .inferred)
        #expect(report.minutes == 30)
    }

    @Test func statedPercentIsPartial() {
        let report = parse("I did about 50 percent of my essay")
        #expect(report.activity == "Essay")
        #expect(report.result == .partial(percent: 50))
    }

    @Test func reasonIsReadAndRemoved() {
        let report = parse("I couldn't finish my workout because I got interrupted")
        #expect(report.activity == "Workout")
        #expect(report.result == .notCompleted)
        #expect(report.reason == .interruption)
    }

    @Test func skippedIsNotStarted() {
        let report = parse("I skipped my run this morning")
        #expect(report.activity == "Run")
        #expect(report.result == .notCompleted)
        #expect(report.didNotStart)
        #expect(report.day == today)
    }

    @Test func yesterdayRangeGivesBothTimes() {
        let report = parse("I finished my reading yesterday from 3 to 4 PM")
        #expect(report.activity == "Reading")
        #expect(report.day == calendar.date(byAdding: .day, value: -1, to: today))
        #expect(report.startMinutes == 15 * 60)
        #expect(report.endMinutes == 16 * 60)
    }

    @Test func finishedAtIsAFinishTime() {
        let report = parse("I finished the report at 4:30 PM")
        #expect(report.activity == "Report")
        #expect(report.endMinutes == 16 * 60 + 30)
        #expect(report.startMinutes == nil)
    }

    @Test func clockValueWithoutAMOrPMIsDroppedNotGuessed() {
        let report = parse("I finished my essay at 4")
        #expect(report.activity == "Essay")
        #expect(report.startMinutes == nil)
        #expect(report.endMinutes == nil)
    }

    @Test func bareActivityLeavesTheResultOpen() {
        let report = parse("my capstone presentation")
        #expect(report.activity == "Capstone presentation")
        #expect(report.result == nil)
        #expect(report.recognizedAnyCue == false)
    }

    @Test func timeSpentWithoutAVerdictLeavesTheResultOpen() {
        let report = parse("I spent 20 minutes on algorithms")
        #expect(report.activity == "Algorithms")
        #expect(report.result == nil)
        #expect(report.minutes == 20)
    }

    // Planned length is never time spent.
    @Test func descriptiveLengthIsNotRecordedAsTimeSpent() {
        let report = parse("I finished my 30 minute workout")
        #expect(report.activity == "Workout")
        #expect(report.result == .completed)
        #expect(report.minutes == nil)

        let lab = parse("I did a 2 hour lab")
        #expect(lab.activity == "Lab")
        #expect(lab.minutes == nil)
    }

    @Test func finishedInMinutesIsTimeSpent() {
        // "my task" names no plan, so the flow will ask which one; the
        // minutes and the result are still read correctly.
        let report = parse("I finished my task in 35 minutes")
        #expect(report.activityLooksUnreliable)
        #expect(report.result == .completed)
        #expect(report.minutes == 35)

        let essay = parse("I finished my essay in 35 minutes")
        #expect(essay.activity == "Essay")
        #expect(essay.minutes == 35)
    }

    @Test func descriptiveLengthAndTimeSpentAreToldApart() {
        let report = parse("I finished my 30 minute workout in 25 minutes")
        #expect(report.activity == "Workout")
        #expect(report.minutes == 25)
    }

    @Test func weekdayReadsBackwards() {
        // 2 Dec 2026 is a Wednesday; "on Monday" is 30 Nov.
        let report = parse("I finished my lab on Monday")
        #expect(report.day == calendar.date(from: DateComponents(year: 2026, month: 11, day: 30)))
    }
}

// MARK: - Matcher

@MainActor
struct OutcomeTaskMatcherTests {
    private let calendar = Calendar.current
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20, minute: 30))!

    private func task(_ id: String, _ title: String, dayOffset: Int = 0, status: String = "pending") -> HabitTraceTask {
        let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: now))!
        return HabitTraceTask(
            id: id, title: title, notes: nil, taskCategory: "Study",
            plannedDate: TaskTimeFormatting.isoDate(from: day), plannedStartTime: "9:00 AM", plannedDurationMin: 30,
            importance: 3, energyLevel: 3, focusLevel: 3, taskStatus: status, createdAt: "c"
        )
    }

    private func match(_ activity: String, _ tasks: [HabitTraceTask], day: Date? = nil) -> OutcomeTaskMatcher.Outcome {
        OutcomeTaskMatcher.match(activity: activity, in: tasks, day: day, now: now, calendar: calendar)
    }

    @Test func exactTitleWins() {
        let tasks = [task("a", "Capstone presentation"), task("b", "Gym")]
        #expect(match("Capstone presentation", tasks) == .single(tasks[0]))
    }

    @Test func stemmedWordsMatchTitles() {
        #expect(OutcomeTaskMatcher.score(activity: "Studied algorithms", title: "Study algorithms") == 1)
        #expect(OutcomeTaskMatcher.score(activity: "Worked out", title: "Workout") == 1)
        #expect(OutcomeTaskMatcher.score(activity: "Operating systems reading", title: "Operating Systems reading chapter 4") == 0.9)
    }

    @Test func similarTitlesOnTheSameDayAreAmbiguous() {
        let tasks = [task("a", "Reading chapter 3"), task("b", "Reading chapter 4")]
        #expect(match("reading", tasks) == .ambiguous(tasks))
    }

    @Test func unrelatedTitlesDoNotMatch() {
        #expect(match("Dentist", [task("a", "Capstone presentation")]) == .none)
    }

    @Test func statedDayRestrictsTheSearch() {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))
        let tasks = [task("today", "Reading"), task("yesterday", "Reading", dayOffset: -1)]
        #expect(match("reading", tasks, day: yesterday) == .single(tasks[1]))
        #expect(match("reading", tasks) == .single(tasks[0]))
    }

    @Test func weakMatchTodayDoesNotBeatExactTitleTomorrow() {
        let tasks = [task("today", "Chapter notes review"), task("tomorrow", "Reading notes", dayOffset: 1)]
        if case .ambiguous(let offered) = match("reading notes", tasks) {
            #expect(Set(offered.map(\.id)) == ["today", "tomorrow"])
        } else {
            Issue.record("expected both plans to be offered")
        }
    }

    @Test func pastPlansOutsideTheRadiusAreIgnored() {
        #expect(match("reading", [task("old", "Reading", dayOffset: -10)]) == .none)
    }
}

// MARK: - Request builder

@MainActor
struct OutcomeLogRequestBuilderTests {
    private let calendar = Calendar.current
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20, minute: 30))!

    private var task: HabitTraceTask {
        HabitTraceTask(
            id: "t", title: "Essay", notes: nil, taskCategory: "Study",
            plannedDate: TaskTimeFormatting.isoDate(from: now), plannedStartTime: "9:00 AM", plannedDurationMin: 30,
            importance: 3, energyLevel: 3, focusLevel: 3, taskStatus: "pending", createdAt: "c"
        )
    }

    private func draft(
        _ result: OutcomeReport.Result,
        didNotStart: Bool = false,
        minutes: Int? = nil,
        start: Int? = nil,
        end: Int? = nil,
        reason: FailureReason? = nil,
        active: HabitTraceExecution? = nil
    ) -> OutcomeLogDraft {
        OutcomeLogDraft(
            target: .existing(task), result: result, didNotStart: didNotStart, minutes: minutes,
            day: calendar.startOfDay(for: now), startMinutes: start, endMinutes: end, reason: reason,
            activeExecution: active
        )
    }

    private func build(_ draft: OutcomeLogDraft) throws -> ExecutionOutcomeRequest {
        try OutcomeLogRequestBuilder.build(draft, now: now, calendar: calendar)
    }

    @Test func completedWithoutTimesLeavesTheFinishUnknown() throws {
        let request = try build(draft(.completed))
        #expect(request.taskStatus == "success")
        #expect(request.outcomeStatus == .completed)
        #expect(request.completionRatio == 1)
        #expect(request.actualEndUnknown)
        #expect(request.activeMinutes == nil)
        #expect(request.stoppedEarly == false)
    }

    @Test func notCompletedWithMinutesIsAbandonedAndStoppedEarly() throws {
        let request = try build(draft(.notCompleted, minutes: 20, reason: .interruption))
        #expect(request.taskStatus == "failed")
        #expect(request.outcomeStatus == .abandoned)
        #expect(request.completionRatio == 0)
        #expect(request.stoppedEarly)
        #expect(request.activeMinutes == 20)
        #expect(request.failureReason == .interruption)
    }

    @Test func didNotStartCarriesNoActivity() throws {
        let request = try build(draft(.notCompleted, didNotStart: true, reason: .lowReadiness))
        #expect(request.outcomeStatus == .notStarted)
        #expect(request.interruptionCount == 0)
        #expect(request.activeMinutes == nil)
        #expect(request.actualEndUnknown == false)
        #expect(request.failureReason == .lowReadiness)
    }

    @Test func partialUsesTheStatedShare() throws {
        let request = try build(draft(.partial(percent: 50), minutes: 20))
        #expect(request.outcomeStatus == .partial)
        #expect(request.completionRatio == 0.5)
        #expect(request.stoppedEarly)
    }

    @Test func statedTimesAreSentAsDates() throws {
        let request = try build(draft(.completed, start: 15 * 60, end: 16 * 60))
        #expect(request.actualStartTime == calendar.date(bySettingHour: 15, minute: 0, second: 0, of: now))
        #expect(request.actualEndTime == calendar.date(bySettingHour: 16, minute: 0, second: 0, of: now))
        #expect(request.actualEndUnknown == false)
    }

    @Test func futureFinishIsRejected() {
        #expect(throws: OutcomeValidationError.timeInFuture("finish")) {
            try build(draft(.completed, end: 23 * 60))
        }
    }

    @Test func minutesBeyondTheRangeAreRejected() {
        #expect(throws: OutcomeValidationError.minutesExceedElapsed) {
            try build(draft(.notCompleted, minutes: 90, start: 15 * 60, end: 16 * 60))
        }
    }

    @Test func notStartedIsRefusedWhileATimerRuns() {
        let active = HabitTraceExecution(
            id: "e", taskId: "t", userId: "u", actualStartTime: "2026-12-02T15:00:00+00:00", actualEndTime: nil,
            interruptionCount: nil, stoppedEarly: false, taskStatus: nil, failureReason: nil, createdAt: "c"
        )
        #expect(throws: OutcomeValidationError.notStartedWhileActive) {
            try build(draft(.notCompleted, didNotStart: true, active: active))
        }
    }
}

// MARK: - Flow against the stubbed backend

/// JSON fixtures shared by the flow tests; static so the stub handler can
/// use them from its `@Sendable` closure.
nonisolated enum OutcomeStubs {
    static func taskJSON(id: String, title: String, date: String, time: String = "9:00 AM", category: String = "Study", status: String = "pending") -> [String: Any] {
        [
            "id": id, "user_id": "u", "title": title, "task_category": category,
            "planned_date": date, "planned_start_time": time, "planned_duration_min": 30,
            "importance": 3, "energy_level": 3, "focus_level": 3, "total_tasks_today": 1,
            "task_status": status, "created_at": "c",
        ]
    }

    /// Echoes an outcome write the way the server would.
    static func executionJSON(id: String, taskID: String, body: [String: Any]?) -> Data {
        var object: [String: Any] = [
            "id": id, "task_id": taskID, "user_id": "u",
            "actual_start_time": body?["actual_start_time"] ?? NSNull(),
            "actual_end_time": body?["actual_end_time"] ?? NSNull(),
            "interruption_count": body?["interruption_count"] ?? NSNull(),
            "stopped_early": body?["stopped_early"] ?? false,
            "task_status": body?["task_status"] ?? "success",
            "failure_reason": body?["failure_reason"] ?? NSNull(),
            "outcome_status": body?["outcome_status"] ?? "completed",
            "completion_ratio": body?["completion_ratio"] ?? 1,
            "created_at": "c",
        ]
        if let minutes = body?["active_minutes"] {
            object["active_minutes"] = minutes
        }
        return StubURLProtocol.encode(object)
    }

    static func finishedExecutionJSON(id: String, taskID: String, outcome: String, minutes: Int? = nil) -> [String: Any] {
        var object: [String: Any] = [
            "id": id, "task_id": taskID, "user_id": "u",
            "actual_start_time": NSNull(), "actual_end_time": NSNull(),
            "interruption_count": NSNull(), "stopped_early": outcome != "completed",
            "task_status": outcome == "completed" ? "success" : "failed", "failure_reason": NSNull(),
            "outcome_status": outcome, "completion_ratio": outcome == "completed" ? "1" : "0",
            "created_at": "c",
        ]
        if let minutes {
            object["active_minutes"] = minutes
        }
        return object
    }

    /// Created task echoed from the request body.
    static func createdTaskJSON(id: String, body: [String: Any]?) -> Data {
        StubURLProtocol.encode([
            "id": id, "user_id": "u",
            "title": body?["title"] ?? "", "task_category": body?["task_category"] ?? "Other",
            "planned_date": body?["planned_date"] ?? "", "planned_start_time": body?["planned_start_time"] ?? "",
            "planned_duration_min": body?["planned_duration_min"] ?? 0,
            "importance": 3, "energy_level": 3, "focus_level": 3,
            "total_tasks_today": body?["total_tasks_today"] ?? 1,
            "task_status": "pending", "created_at": "c",
        ])
    }
}

extension StubbedNetworkSuites {

/// The "Log an outcome" conversation end to end: parse, match, ask only
/// for what is missing, read back, write through the real request path,
/// and never write before the confirmation or on cancel.
@MainActor
@Suite
struct LogOutcomeFlowTests {
    private let calendar = Calendar.current
    // Wednesday 2 Dec 2026, 8:30 PM local time.
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 20, minute: 30))!

    private let presentationID = "1B2C3D4E-0000-4000-8000-000000000001"
    private let algorithmsID = "1B2C3D4E-0000-4000-8000-000000000002"
    private let readingAID = "1B2C3D4E-0000-4000-8000-000000000003"
    private let readingBID = "1B2C3D4E-0000-4000-8000-000000000004"
    private let executionID = "exec-1"

    /// Answers the flow's questions from fixed values and records what was
    /// asked, offered, and read back.
    @MainActor
    final class Script {
        var reportAnswer = ""
        var resultAnswer: OutcomeResultOption?
        var minutesAnswer: Int?
        var startTimeAnswer: Date?
        var chooseIndex = 0
        var cancels = false
        var onConfirm: (@MainActor () -> Void)?

        private(set) var prompts: [String] = []
        private(set) var offered: [HabitTraceTask] = []
        private(set) var confirmation: String?

        var conversation: OutcomeConversation {
            OutcomeConversation(
                askReport: { [self] prompt in
                    prompts.append(prompt)
                    return reportAnswer
                },
                askResult: { [self] prompt in
                    prompts.append(prompt)
                    return resultAnswer
                },
                askMinutes: { [self] prompt in
                    prompts.append(prompt)
                    return minutesAnswer
                },
                askStartTime: { [self] prompt in
                    prompts.append(prompt)
                    return startTimeAnswer
                },
                choosePlan: { [self] prompt, tasks in
                    prompts.append(prompt)
                    offered = tasks
                    return tasks.indices.contains(chooseIndex) ? tasks[chooseIndex] : nil
                },
                confirm: { [self] summary in
                    // Formatted times use a narrow no-break space before AM/PM;
                    // store a plain-space copy so expectations stay readable.
                    confirmation = summary
                        .replacingOccurrences(of: "\u{202F}", with: " ")
                        .replacingOccurrences(of: "\u{00A0}", with: " ")
                    onConfirm?()
                    if cancels { throw CancellationError() }
                }
            )
        }
    }

    private var todayKey: String { TaskTimeFormatting.isoDate(from: now) }

    /// The clock text the app would speak for a local time, in whatever
    /// 12- or 24-hour style the test device uses, with plain spaces.
    private func clock(_ hour: Int, _ minute: Int = 0) -> String {
        TaskTimeFormatting.displayTime(calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now)!)
            .replacingOccurrences(of: "\u{202F}", with: " ")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
    }

    private var defaultTasks: [[String: Any]] {
        [
            OutcomeStubs.taskJSON(id: presentationID, title: "Capstone presentation", date: todayKey, category: "Work"),
            OutcomeStubs.taskJSON(id: algorithmsID, title: "Study algorithms", date: todayKey, time: "5:00 PM"),
        ]
    }

    private func makeTaskService() -> TaskService {
        TaskService(apiClient: APIClient(session: StubURLProtocol.makeSession()))
    }

    private func makeService(_ taskService: TaskService, token: String? = "token") -> OutcomeLogService {
        OutcomeLogService(
            taskService: taskService,
            tokenProvider: {
                guard let token else { throw PlanIntentError.signedOut }
                return token
            }
        )
    }

    /// Backend with the given plans, no running timers, the given finished
    /// executions, and writes echoed back.
    private func stubBackend(
        tasks: [[String: Any]],
        finished: [[String: Any]] = [],
        writeStatus: Int = 201,
        createdTaskID: String = "1B2C3D4E-0000-4000-8000-00000000AAAA",
        executionWriteFails: Bool = false
    ) {
        let taskData = StubURLProtocol.encode(tasks)
        let finishedData = StubURLProtocol.encode(finished)
        let executionID = executionID
        StubURLProtocol.install { request in
            switch (request.method, request.path) {
            case ("GET", "/tasks"):
                return .json(200, taskData)
            case ("GET", "/executions"):
                return request.queryParameters["active"] == "true"
                    ? .json(200, StubURLProtocol.encode([[String: Any]]()))
                    : .json(200, finishedData)
            case ("POST", "/executions"):
                if executionWriteFails { return .detail(500, "database unavailable") }
                let taskID = request.body?["task_id"] as? String ?? ""
                return .json(writeStatus, OutcomeStubs.executionJSON(id: "exec-new", taskID: taskID, body: request.body))
            case ("PATCH", "/executions/\(executionID)"):
                let body = request.body
                return .json(200, OutcomeStubs.executionJSON(id: executionID, taskID: (finished.first?["task_id"] as? String) ?? "", body: body))
            case ("POST", "/tasks"):
                return .json(201, OutcomeStubs.createdTaskJSON(id: createdTaskID, body: request.body))
            default:
                return .detail(500, "unexpected \(request.method) \(request.path)")
            }
        }
    }

    private func run(_ text: String, script: Script, service: OutcomeLogService, presets: OutcomeLogPresets = OutcomeLogPresets()) async throws -> OutcomeLogResult {
        try await OutcomeLogFlow.run(
            report: text,
            presets: presets,
            now: now,
            calendar: calendar,
            conversation: script.conversation,
            service: service
        )
    }

    private var writes: [StubURLProtocol.RecordedRequest] {
        StubURLProtocol.recordedRequests.filter { $0.method != "GET" }
    }

    // 1. Existing task completed, 14. persisted and visible afterwards.
    @Test func finishedPlanIsLoggedCompletedAndSharedStateUpdates() async throws {
        stubBackend(tasks: defaultTasks)
        let taskService = makeTaskService()
        await taskService.loadTasks(accessToken: "token")
        let script = Script()

        let result = try await run("I finished my Capstone presentation", script: script, service: makeService(taskService))

        #expect(script.prompts.isEmpty)
        #expect(script.confirmation == "I found “Capstone presentation” planned today at \(clock(9)). Mark it completed?")
        #expect(result.kind == .recorded)
        #expect(result.task.id == presentationID)
        #expect(result.spokenText == "Marked “Capstone presentation” completed.")

        let write = try #require(writes.first)
        #expect(writes.count == 1)
        #expect(write.method == "POST" && write.path == "/executions")
        let body = try #require(write.body)
        #expect(body["task_id"] as? String == presentationID)
        #expect(body["idempotency_key"] as? String == presentationID)
        #expect(body["task_status"] as? String == "success")
        #expect(body["outcome_status"] as? String == "completed")
        #expect(body["actual_end_unknown"] as? Bool == true)
        #expect(body["active_minutes"] == nil)

        // The shared array mirrors the server's status, as it does for the sheet.
        #expect(taskService.tasks.first { $0.id == presentationID }?.taskStatus == "success")
        StubURLProtocol.reset()
    }

    // 2 and 4. Not completed with the stated duration.
    @Test func notFinishedWithMinutesIsLoggedAbandoned() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        let result = try await run("I studied algorithms for 20 minutes but didn't finish", script: script, service: makeService(makeTaskService()))

        #expect(script.confirmation == "I found “Study algorithms” planned today at \(clock(17)). Mark it not completed with 20 min of work?")
        #expect(result.kind == .recorded)
        let body = try #require(writes.first?.body)
        #expect(body["task_id"] as? String == algorithmsID)
        #expect(body["task_status"] as? String == "failed")
        #expect(body["outcome_status"] as? String == "abandoned")
        #expect(body["active_minutes"] as? Int == 20)
        #expect(body["stopped_early"] as? Bool == true)
        #expect(body["completion_ratio"] as? Double == 0)
        #expect(result.spokenText == "Marked “Study algorithms” not completed. 20 min recorded.")
        StubURLProtocol.reset()
    }

    // 3. Partial progress only with a stated share.
    @Test func statedPercentIsLoggedPartial() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        _ = try await run("I did 50 percent of my capstone presentation in 30 minutes", script: script, service: makeService(makeTaskService()))

        #expect(script.confirmation == "I found “Capstone presentation” planned today at \(clock(9)). Mark it 50 percent done with 30 min of work?")
        let body = try #require(writes.first?.body)
        #expect(body["outcome_status"] as? String == "partial")
        #expect(body["completion_ratio"] as? Double == 0.5)
        #expect(body["task_status"] as? String == "failed")
        StubURLProtocol.reset()
    }

    // Completed with an explicit actual duration: active_minutes is exactly what was said.
    @Test func completedWithExplicitMinutesSendsOnlyThoseMinutes() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        _ = try await run("I finished my capstone presentation in 35 minutes", script: script, service: makeService(makeTaskService()))

        let body = try #require(writes.first?.body)
        #expect(body["task_status"] as? String == "success")
        #expect(body["outcome_status"] as? String == "completed")
        #expect(body["active_minutes"] as? Int == 35)
        #expect(body["actual_start_time"] == nil)
        #expect(body["actual_end_unknown"] as? Bool == true)
        StubURLProtocol.reset()
    }

    // Planned duration (30 min on the stubbed plan) never becomes active_minutes.
    @Test func plannedDurationIsNeverCopiedIntoActiveMinutes() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        _ = try await run("I finished my 30 minute capstone presentation", script: script, service: makeService(makeTaskService()))

        let body = try #require(writes.first?.body)
        #expect(body["task_id"] as? String == presentationID)
        #expect(body["active_minutes"] == nil)
        #expect(body["completion_ratio"] as? Double == 1)
        StubURLProtocol.reset()
    }

    // 5. Missing duration is left unknown, never asked for on an existing plan.
    @Test func missingDurationIsNotInvented() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        _ = try await run("I completed my capstone presentation", script: script, service: makeService(makeTaskService()))

        #expect(script.prompts.isEmpty)
        #expect(writes.first?.body?["active_minutes"] == nil)
        StubURLProtocol.reset()
    }

    // 6. Ambiguous titles are asked about and resolved by id.
    @Test func ambiguousTitleAsksWhichPlan() async throws {
        stubBackend(tasks: [
            OutcomeStubs.taskJSON(id: readingAID, title: "Reading chapter 3", date: todayKey),
            OutcomeStubs.taskJSON(id: readingBID, title: "Reading chapter 4", date: todayKey, time: "2:00 PM"),
        ])
        let script = Script()
        script.chooseIndex = 1

        let result = try await run("I finished my reading", script: script, service: makeService(makeTaskService()))

        #expect(script.prompts == ["Which plan do you mean by “Reading”?"])
        #expect(script.offered.map(\.id) == [readingAID, readingBID])
        #expect(result.task.id == readingBID)
        #expect(writes.first?.body?["task_id"] as? String == readingBID)
        StubURLProtocol.reset()
    }

    @Test func declinedDisambiguationWritesNothing() async {
        stubBackend(tasks: [
            OutcomeStubs.taskJSON(id: readingAID, title: "Reading chapter 3", date: todayKey),
            OutcomeStubs.taskJSON(id: readingBID, title: "Reading chapter 4", date: todayKey),
        ])
        let script = Script()
        script.chooseIndex = 99

        await #expect(throws: OutcomeIntentError.noPlanChosen) {
            try await run("I finished my reading", script: script, service: makeService(makeTaskService()))
        }
        #expect(writes.isEmpty)
        StubURLProtocol.reset()
    }

    // 7. No matching plan for a not-completed report: nothing is touched.
    @Test func unmatchedNotCompletedReportWritesNothing() async {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        await #expect(throws: OutcomeIntentError.noMatchingPlan("Dentist appointment")) {
            try await run("I couldn't make it to my dentist appointment", script: script, service: makeService(makeTaskService()))
        }
        #expect(script.confirmation == nil)
        #expect(writes.isEmpty)
        StubURLProtocol.reset()
    }

    // 8. Unplanned completed activity: created, then logged, after one confirmation.
    @Test func unplannedActivityIsCreatedThenLogged() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()
        script.startTimeAnswer = calendar.date(bySettingHour: 19, minute: 0, second: 0, of: now)

        let result = try await run("I worked out for 30 minutes", script: script, service: makeService(makeTaskService()))

        #expect(script.prompts == ["What time did you start “Worked out”?"])
        #expect(script.confirmation == "I couldn't find a plan called “Worked out”. Add it today at \(clock(19)) for 30 min under Fitness & Health and mark it completed? I guessed the category.")
        #expect(result.kind == .createdAndRecorded)
        #expect(result.spokenText == "Added “Worked out” and marked it completed. 30 min recorded.")

        #expect(writes.map(\.path) == ["/tasks", "/executions"])
        let created = try #require(writes[0].body)
        #expect(created["title"] as? String == "Worked out")
        #expect(created["task_category"] as? String == "Fitness/Health")
        #expect(created["planned_date"] as? String == todayKey)
        #expect(created["planned_duration_min"] as? Int == 30)
        #expect(created["total_tasks_today"] as? Int == 3)
        let logged = try #require(writes[1].body)
        #expect(logged["task_id"] as? String == "1B2C3D4E-0000-4000-8000-00000000AAAA")
        #expect(logged["task_status"] as? String == "success")
        #expect(logged["active_minutes"] as? Int == 30)
        let start = try #require(logged["actual_start_time"] as? String)
        #expect(start == ISO8601DateFormatter().string(from: script.startTimeAnswer!))
        StubURLProtocol.reset()
    }

    @Test func unplannedActivityWithoutMinutesAsksForThem() async throws {
        stubBackend(tasks: [])
        let script = Script()
        script.minutesAnswer = 25
        script.startTimeAnswer = calendar.date(bySettingHour: 19, minute: 0, second: 0, of: now)

        _ = try await run("I finished my grocery run", script: script, service: makeService(makeTaskService()))

        #expect(script.prompts.first == "I couldn't find a plan called “Grocery run”. How many minutes did it take?")
        #expect(writes.first?.body?["planned_duration_min"] as? Int == 25)
        StubURLProtocol.reset()
    }

    @Test func outcomeWriteFailureAfterCreationIsReportedAsPartial() async {
        stubBackend(tasks: [], executionWriteFails: true)
        let script = Script()
        script.startTimeAnswer = calendar.date(bySettingHour: 19, minute: 0, second: 0, of: now)

        await #expect(throws: OutcomeIntentError.partialFailure(title: "Worked out", message: "database unavailable")) {
            try await run("I worked out for 30 minutes", script: script, service: makeService(makeTaskService()))
        }
        #expect(writes.map(\.path) == ["/tasks", "/executions"])
        StubURLProtocol.reset()
    }

    // 9. Duplicate prevention: the same outcome again writes nothing.
    @Test func repeatedOutcomeIsNotLoggedTwice() async throws {
        stubBackend(
            tasks: [OutcomeStubs.taskJSON(id: presentationID, title: "Capstone presentation", date: todayKey, status: "success")],
            finished: [OutcomeStubs.finishedExecutionJSON(id: executionID, taskID: presentationID, outcome: "completed")]
        )
        let script = Script()

        let result = try await run("I finished my capstone presentation", script: script, service: makeService(makeTaskService()))

        #expect(result.kind == .unchanged)
        #expect(result.spokenText == "“Capstone presentation” is already marked completed, so I left it as is.")
        #expect(script.confirmation == nil)
        #expect(writes.isEmpty)
        StubURLProtocol.reset()
    }

    @Test func differentOutcomeOnLoggedPlanIsAConfirmedCorrection() async throws {
        stubBackend(
            tasks: [OutcomeStubs.taskJSON(id: presentationID, title: "Capstone presentation", date: todayKey, status: "success")],
            finished: [OutcomeStubs.finishedExecutionJSON(id: executionID, taskID: presentationID, outcome: "completed")]
        )
        let script = Script()

        let result = try await run("I didn't finish my capstone presentation", script: script, service: makeService(makeTaskService()))

        #expect(script.confirmation == "“Capstone presentation” is already marked completed. Change it to not completed?")
        #expect(result.kind == .corrected)
        let write = try #require(writes.first)
        #expect(write.method == "PATCH" && write.path == "/executions/\(executionID)")
        #expect(write.body?["task_status"] as? String == "failed")
        #expect(write.body?["outcome_status"] as? String == "abandoned")
        StubURLProtocol.reset()
    }

    // 10. Cancelling the read-back writes nothing.
    @Test func cancelledConfirmationWritesNothing() async {
        stubBackend(tasks: defaultTasks)
        let script = Script()
        script.cancels = true

        await #expect(throws: CancellationError.self) {
            try await run("I finished my capstone presentation", script: script, service: makeService(makeTaskService()))
        }
        #expect(script.confirmation != nil)
        #expect(writes.isEmpty)
        StubURLProtocol.reset()
    }

    // 11. Signed out: no request at all.
    @Test func signedOutFailsBeforeAnyRequest() async {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        await #expect(throws: PlanIntentError.signedOut) {
            try await run("I finished my capstone presentation", script: script, service: makeService(makeTaskService(), token: nil))
        }
        #expect(StubURLProtocol.recordedRequests.isEmpty)
        StubURLProtocol.reset()
    }

    // 12. Backend rejection after confirmation is surfaced, not reported as success.
    @Test func backendFailureIsSurfaced() async {
        stubBackend(tasks: defaultTasks, writeStatus: 409)
        let script = Script()

        await #expect(throws: OutcomeIntentError.self) {
            try await run("I finished my capstone presentation", script: script, service: makeService(makeTaskService()))
        }
        #expect(script.confirmation != nil)
        StubURLProtocol.reset()
    }

    // 13. A stated day and times become instants in the device's time zone.
    @Test func yesterdayTimesAreSentInLocalTimeZone() async throws {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now))!
        stubBackend(tasks: [OutcomeStubs.taskJSON(id: readingAID, title: "Reading", date: TaskTimeFormatting.isoDate(from: yesterday))])
        let script = Script()

        _ = try await run("I finished my reading yesterday from 3 to 4 PM", script: script, service: makeService(makeTaskService()))

        #expect(script.confirmation == "I found “Reading” planned yesterday at \(clock(9)). Mark it completed, from \(clock(15)) to \(clock(16))? That was yesterday.")
        let body = try #require(writes.first?.body)
        let formatter = ISO8601DateFormatter()
        #expect(body["actual_start_time"] as? String == formatter.string(from: calendar.date(bySettingHour: 15, minute: 0, second: 0, of: yesterday)!))
        #expect(body["actual_end_time"] as? String == formatter.string(from: calendar.date(bySettingHour: 16, minute: 0, second: 0, of: yesterday)!))
        #expect(body["actual_end_unknown"] == nil)
        StubURLProtocol.reset()
    }

    // 15. Nothing is written before the confirmation returns.
    @Test func noWriteHappensBeforeConfirmation() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()
        script.onConfirm = {
            #expect(StubURLProtocol.recordedRequests.allSatisfy { $0.method == "GET" })
        }

        _ = try await run("I finished my capstone presentation", script: script, service: makeService(makeTaskService()))

        #expect(writes.count == 1)
        StubURLProtocol.reset()
    }

    // Follow-up questions when the sentence left things out.
    @Test func bareActivityIsAskedWhetherItWasFinished() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()
        script.resultAnswer = .notStarted

        _ = try await run("my capstone presentation", script: script, service: makeService(makeTaskService()))

        #expect(script.prompts == ["Did you finish “Capstone presentation”?"])
        #expect(script.confirmation == "I found “Capstone presentation” planned today at \(clock(9)). Mark it not started?")
        #expect(writes.first?.body?["outcome_status"] as? String == "not_started")
        StubURLProtocol.reset()
    }

    @Test func emptyReportAsksWhatWasDone() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()
        script.reportAnswer = "I finished my capstone presentation"

        let result = try await run("", script: script, service: makeService(makeTaskService()))

        #expect(script.prompts == ["What did you get done?"])
        #expect(result.kind == .recorded)
        StubURLProtocol.reset()
    }

    @Test func structuredPlanParameterSkipsMatching() async throws {
        stubBackend(tasks: defaultTasks)
        let script = Script()

        let result = try await run(
            "done",
            script: script,
            service: makeService(makeTaskService()),
            presets: OutcomeLogPresets(planID: algorithmsID, result: .completed, minutes: 40)
        )

        #expect(result.task.id == algorithmsID)
        #expect(writes.first?.body?["active_minutes"] as? Int == 40)
        StubURLProtocol.reset()
    }
}

}
