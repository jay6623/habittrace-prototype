import Foundation
import Testing
@testable import HabitTrace

// Tuesday 10 Nov 2026, 1:07 PM local time, in every suite below.
private let fixedNow = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 13, minute: 7))!

private func spokenTime(_ minutes: Int, day: Date = Calendar.current.startOfDay(for: fixedNow)) -> String {
    TaskTimeFormatting.displayTime(SchedulerLogic.referenceDate(minutes: minutes, on: day))
}

private func spokenDay(_ dateKey: String) -> String {
    SchedulerLogic.date(fromDateKey: dateKey)!.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
}

// MARK: - Free-time window

/// A spoken free block must become a day, a start, an end, and a length
/// without guessing: dayparts clamp to now, explicit times stay put, and
/// nothing said means the rest of today's availability.
struct FreeTimeWindowTests {
    private let calendar = Calendar.current
    private let preferences = PlanningPreferences.default  // 09:00–22:00

    private func window(_ text: String?) -> FreeTimeWindow {
        FreeTimeRequestParser.window(from: text, now: fixedNow, preferences: preferences, calendar: calendar)
    }

    private func day(_ offset: Int) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: fixedNow))!
    }

    @Test func twoHoursFreeTonightIsThisEvening() {
        let result = window("I have two hours free tonight. What should I work on?")
        #expect(result.day == day(0))
        #expect(result.source == .daypart(.evening))
        #expect(result.startMinutes == 18 * 60)
        #expect(result.endMinutes == 23 * 60)
        #expect(result.freeMinutes == 120)
        #expect(result.isEmpty == false)
        #expect(result.whenText(now: fixedNow, calendar: calendar) == "tonight")
        #expect(result.freeText == "2 hr")
    }

    @Test func tomorrowMorningForAnHour() {
        let result = window("What should I do tomorrow morning for an hour?")
        #expect(result.day == day(1))
        #expect(result.source == .daypart(.morning))
        #expect(result.startMinutes == 6 * 60)
        #expect(result.endMinutes == 12 * 60)
        #expect(result.freeMinutes == 60)
        #expect(result.whenText(now: fixedNow, calendar: calendar) == "tomorrow morning")
    }

    @Test func explicitTimeAndLength() {
        let result = window("I have 45 minutes at 3 PM")
        #expect(result.source == .explicitTime)
        #expect(result.startMinutes == 15 * 60)
        #expect(result.endMinutes == 15 * 60 + 45)
        #expect(result.freeMinutes == 45)
        #expect(result.whenText(now: fixedNow, calendar: calendar) == "between \(spokenTime(15 * 60)) and \(spokenTime(15 * 60 + 45)) today")
    }

    @Test func nothingSaidMeansTheRestOfTodaysAvailability() {
        let result = window(nil)
        #expect(result.source == .remainderOfDay)
        #expect(result.startMinutes == 13 * 60 + 15, "now rounded up to the next quarter hour")
        #expect(result.endMinutes == 22 * 60, "the end of daily availability")
        #expect(result.freeMinutes == 22 * 60 - (13 * 60 + 15))
        #expect(result.whenText(now: fixedNow, calendar: calendar) == "for the rest of today")
        #expect(window("What should I work on?").source == .remainderOfDay)
    }

    @Test func anotherDayWithoutATimeUsesTheWholeAvailability() {
        let result = window("What should I work on tomorrow?")
        #expect(result.day == day(1))
        #expect(result.startMinutes == 9 * 60)
        #expect(result.endMinutes == 22 * 60)
        #expect(result.whenText(now: fixedNow, calendar: calendar) == "tomorrow")
    }

    @Test func daypartsAlreadyUnderwayStartNowAndFinishedOnesArePast() {
        let afternoon = window("What should I work on this afternoon?")
        #expect(afternoon.startMinutes == 13 * 60 + 15)
        #expect(afternoon.endMinutes == 18 * 60)
        #expect(afternoon.isPast == false)

        let morning = window("What should I work on this morning?")
        #expect(morning.isPast)
        #expect(morning.isEmpty)
    }

    @Test func statedLengthNeverExceedsTheWindow() {
        let result = window("I have five hours free tonight")
        #expect(result.freeMinutes == 5 * 60, "18:00 to 23:00 is exactly five hours")
        let longer = window("I have eight hours free tonight")
        #expect(longer.freeMinutes == 5 * 60)
    }
}

// MARK: - Recommender

/// The answer must recommend work, not describe the calendar: planned work
/// first, then the best-fitting catch-up or start-early plans, ranked by
/// priority, urgency, and real contiguous open time. AI guidance reorders
/// within that and is always labelled experimental.
struct WorkRecommenderTests {
    private let calendar = Calendar.current
    private let today = "2026-11-10"
    private let yesterday = "2026-11-09"
    private let friday = "2026-11-13"

    /// "Two hours free tonight": 6 PM to 11 PM with a stated 2 hr.
    private var tonight: FreeTimeWindow {
        FreeTimeWindow(day: calendar.startOfDay(for: fixedNow), startMinutes: 18 * 60, endMinutes: 23 * 60, freeMinutes: 120, source: .daypart(.evening))
    }

    private func candidate(_ id: String, _ title: String, date: String? = "2026-11-10", start: Int?, minutes: Int, importance: Int = 3, pending: Bool = true) -> WorkCandidate {
        WorkCandidate(id: id, title: title, dateKey: date, startMinutes: start, durationMinutes: minutes, importance: importance, isPending: pending)
    }

    // The fixture family used across cases.
    private var readChapter: WorkCandidate { candidate("A", "Read chapter 4", start: 20 * 60, minutes: 45) }
    private var payBills: WorkCandidate { candidate("B", "Pay bills", start: 14 * 60, minutes: 30, importance: 4) }
    private var gym: WorkCandidate { candidate("C", "Gym", start: 10 * 60, minutes: 60) }
    private var essay: WorkCandidate { candidate("D", "Essay", start: 15 * 60, minutes: 90, importance: 5) }
    private var done: WorkCandidate { candidate("E", "Done already", start: 9 * 60, minutes: 30, importance: 5, pending: false) }
    private var capstone: WorkCandidate { candidate("F", "Capstone slides", date: yesterday, start: 19 * 60, minutes: 60, importance: 5) }
    private var algorithms: WorkCandidate { candidate("G", "Algorithms assignment", date: friday, start: 10 * 60, minutes: 45, importance: 4) }
    private var farAway: WorkCandidate { candidate("H", "Far away", date: "2026-11-25", start: 10 * 60, minutes: 30, importance: 5) }
    private var lateCall: WorkCandidate { candidate("I", "Late call", start: 23 * 60 + 30, minutes: 20, importance: 2) }

    private func recommend(_ candidates: [WorkCandidate], window: FreeTimeWindow? = nil, outlook: PersonalizedOutlookResponse? = nil) -> WorkRecommendation {
        WorkRecommender.recommend(window: window ?? tonight, candidates: candidates, outlook: outlook, now: fixedNow, calendar: calendar)
    }

    // 1. Several pending plans with different priorities and durations.
    @Test func ranksByPriorityThenUrgencyAndPacksWhatFits() {
        let result = recommend([payBills, gym, essay, capstone, algorithms, lateCall])

        #expect(result.plannedWork.isEmpty)
        #expect(result.openMinutes == 300)
        #expect(result.suggestions.map(\.id) == ["F", "B", "I"], "Essay (90) and Algorithms (45) do not fit the remaining budget; Gym is outranked")
        #expect(result.suggestions.map(\.relation) == [.overdue, .earlierToday, .laterThatDay])
        #expect(result.remainingCapacity == 10)
        #expect(result.dialog == [
            "You have 2 hr available tonight.",
            "I recommend “Capstone slides” (1 hr) first because it's high priority, it's still pending from \(spokenDay(yesterday)), and it fits your available time.",
            "You could also work on “Pay bills” (30 min) and “Late call” (20 min), planned for later at \(spokenTime(23 * 60 + 30)) afterward.",
            "Starting a plan early means you may want to reschedule it; I can't move plans from here.",
            "The AI outlook isn't available right now, so this is ranked by priority and timing.",
            "I haven't changed any plans.",
        ].joined(separator: " "))
    }

    // 2. Existing scheduled plan plus available time.
    @Test func plannedWorkIsRecommendedFirstAndTheRestFillsTheGap() {
        let result = recommend([readChapter, payBills, gym, essay])

        #expect(result.plannedWork.map(\.id) == ["A"])
        #expect(result.openMinutes == 255)
        #expect(result.longestOpenBlock == 135)
        #expect(result.suggestions.map(\.id) == ["B"], "75 minutes remain of the stated 2 hr; only Pay bills fits")
        #expect(result.orderedPlanIDs == ["A", "B"])
        #expect(result.dialog.hasPrefix("Tonight you already have “Read chapter 4” at \(spokenTime(20 * 60)) for 45 min, which leaves about 1 hr 15 min open. Start with “Read chapter 4” as planned. I recommend “Pay bills” (30 min) with the time left because it's high priority, it was planned for \(spokenTime(14 * 60)) today and is still pending, and it fits your available time."))
    }

    // 3. Pending plans outside the requested window.
    @Test func plansOutsideTheWindowAreCatchUpOrStartEarlyNotIgnored() {
        let todayKey = "2026-11-10"
        func relation(_ c: WorkCandidate, window: FreeTimeWindow? = nil) -> WorkRelation? {
            let w = window ?? tonight
            return WorkRecommender.relation(of: c, window: w, todayKey: todayKey, windowKey: w.dateKey(calendar: calendar), horizonKey: "2026-11-17")
        }
        #expect(relation(readChapter) == .scheduled)
        #expect(relation(payBills) == .earlierToday)
        #expect(relation(lateCall) == .laterThatDay)
        #expect(relation(algorithms) == .upcoming)
        #expect(relation(capstone) == .overdue)
        #expect(relation(farAway) == nil, "beyond the one-week horizon")
        #expect(relation(candidate("U", "Untimed", start: nil, minutes: 30)) == .untimed)
        // A plan that starts before the window but runs into it occupies it.
        #expect(relation(candidate("O", "Overlap", start: 17 * 60 + 30, minutes: 60)) == .scheduled)

        // Asking about tomorrow: today's unfinished plans still have their own day.
        let tomorrow = FreeTimeWindow(day: calendar.date(byAdding: .day, value: 1, to: tonight.day)!, startMinutes: 9 * 60, endMinutes: 22 * 60, freeMinutes: 13 * 60, source: .remainderOfDay)
        #expect(relation(payBills, window: tomorrow) == nil)
        #expect(relation(capstone, window: tomorrow) == .overdue)
        #expect(relation(algorithms, window: tomorrow) == .upcoming)
    }

    // 4. Overdue plans lead when priority ties.
    @Test func overduePlansOutrankSameDayPlansOfEqualPriority() {
        let result = recommend([essay, capstone], window: FreeTimeWindow(day: tonight.day, startMinutes: 18 * 60, endMinutes: 23 * 60, freeMinutes: 300, source: .daypart(.evening)))
        #expect(result.suggestions.map(\.id) == ["F", "D"])
        #expect(result.suggestions[0].reasons == ["it's high priority", "it's still pending from \(spokenDay(yesterday))", "it fits your available time"])
    }

    // 5. Completed plans are never pending work.
    @Test func completedPlansAreExcludedEverywhere() {
        let result = recommend([done, candidate("S", "Finished tonight", start: 19 * 60, minutes: 60, pending: false), payBills])
        #expect(result.eligibleCount == 1)
        #expect(result.plannedWork.isEmpty, "a finished plan inside the window is not planned work")
        #expect(result.suggestions.map(\.id) == ["B"])
        #expect(result.openMinutes == 300)
    }

    // 6. No eligible plans.
    @Test func noEligiblePlansIsSaidPlainly() {
        let result = recommend([done, farAway])
        #expect(result.eligibleCount == 0)
        #expect(result.dialog == "You have no pending plans to work on tonight, so your 2 hr is open. Say “Plan with HabitTrace” to add one. I haven't changed any plans.")
    }

    // 7. Plans too long for the available window.
    @Test func plansLongerThanTheBudgetAreExplainedNotRecommended() {
        var short = tonight
        short.freeMinutes = 20
        let result = recommend([payBills, gym], window: short)
        #expect(result.suggestions.isEmpty)
        #expect(result.dialog.hasPrefix("You have 20 min available tonight. None of your 2 other pending plans fit: the longest open block is 20 min."))
    }

    // 8. Conflicting scheduled plans bound what fits by contiguous time.
    @Test func scheduledPlansLimitFitToTheLongestOpenBlock() {
        let open = FreeTimeWindow(day: tonight.day, startMinutes: 18 * 60, endMinutes: 23 * 60, freeMinutes: 300, source: .daypart(.evening))
        let first = candidate("P", "Project review", start: 18 * 60, minutes: 120)
        let second = candidate("Q", "Call with Sam", start: 20 * 60 + 30, minutes: 150)
        let fits = candidate("R", "Quick email", start: 9 * 60, minutes: 20, importance: 5)

        let result = recommend([first, second, gym, fits], window: open)
        #expect(result.plannedWork.map(\.id) == ["P", "Q"])
        #expect(WorkRecommender.openBlocks(in: open, around: [first, second]) == [30])
        #expect(result.suggestions.map(\.id) == ["R"], "Gym needs 60 contiguous minutes; only 30 exist")

        let full = recommend([candidate("W", "Whole evening", start: 18 * 60, minutes: 300), gym], window: open)
        #expect(full.suggestions.isEmpty)
        #expect(full.dialog.contains("Your scheduled plans leave no open block tonight, so stick with what's planned; 1 other pending plan will have to wait."))
    }

    // 9. AI outlook available.
    @Test func aiOutlookBoostsTheStrongestPlanAndFlagsTheOneAtRisk() {
        let outlook = PersonalizedOutlookResponse(
            available: true,
            date: today,
            taskCount: 3,
            highestPotential: OutlookTaskScore(id: "B", title: "Pay bills", successProbability: 0.78),
            needsAttention: OutlookTaskScore(id: "D", title: "Essay", successProbability: 0.31),
            recommendation: AIRecommendedAction(code: "split_task", title: "Split the task", detail: "Use two shorter blocks."),
            personalization: AIPersonalization(applied: true, sampleCount: 12, confidence: 0.4)
        )
        let result = recommend([payBills, gym, essay], outlook: outlook)

        #expect(result.usedAI)
        #expect(result.suggestions.map(\.id) == ["B", "D"], "Pay bills is boosted to priority 5 and sorts ahead of Essay by time")
        #expect(result.suggestions[0].aiSuccessPercent == 78)
        #expect(result.dialog.contains("The AI outlook also rates it your strongest plan today at 78%, an experimental estimate."))
        #expect(result.dialog.contains("“Essay” is the plan most at risk today, predicted 31%, an experimental estimate. The AI suggests: Split the task."))
        #expect(result.dialog.contains("isn't available") == false)
    }

    // 10. AI outlook unavailable.
    @Test func withoutTheOutlookTheFallbackIsNamedAndNoProbabilityIsSpoken() {
        let unavailable = PersonalizedOutlookResponse(available: false, reason: "model_unavailable", taskCount: 3)
        for outlook in [nil, unavailable] {
            let result = recommend([payBills, gym, essay], outlook: outlook)
            #expect(result.usedAI == false)
            #expect(result.suggestions.map(\.id) == ["D", "B"], "deterministic order: Essay (5) then Pay bills (4)")
            #expect(result.dialog.contains("The AI outlook isn't available right now, so this is ranked by priority and timing."))
            #expect(result.dialog.contains("%") == false)
        }
    }

    // 11. Planned work is distinguished from recommended and start-early work.
    @Test func plannedRecommendedAndStartEarlyWorkAreWordedDifferently() {
        let result = recommend([readChapter, algorithms])
        #expect(result.plannedWork.map(\.id) == ["A"])
        #expect(result.suggestions.map(\.id) == ["G"])
        #expect(result.suggestions[0].relation == .upcoming)
        #expect(result.dialog.contains("Start with “Read chapter 4” as planned."))
        #expect(result.dialog.contains("I recommend “Algorithms assignment” (45 min) with the time left because it's high priority, it's planned for \(spokenDay(friday)), so you'd be starting it early, and it fits your available time."))
        #expect(result.dialog.contains("Starting a plan early means you may want to reschedule it; I can't move plans from here."))
        #expect(result.dialog.hasSuffix("I haven't changed any plans."))

        let planOnly = recommend([readChapter])
        #expect(planOnly.suggestions.isEmpty)
        #expect(planOnly.dialog.contains("I recommend") == false)
        #expect(planOnly.dialog.contains("reschedule") == false)
    }

    @Test func pastWindowsRecommendNothing() {
        var past = tonight
        past.isPast = true
        let result = recommend([readChapter, payBills], window: past)
        #expect(result.plannedWork.isEmpty)
        #expect(result.suggestions.isEmpty)
        #expect(result.dialog == "That time has already passed today. Ask about later today or tomorrow.")
    }
}

// MARK: - Orchestration against the stubbed backend

extension StubbedNetworkSuites {

/// The read-only flow: one unfiltered task read, one optional outlook
/// read, no writes, no shared-state changes, and a useful answer whether
/// or not the AI responds.
@MainActor
@Suite
struct WorkRecommendationServiceTests {
    private func makeService(taskService: TaskService? = nil, token: String? = "token") -> WorkRecommendationService {
        let apiClient = APIClient(session: StubURLProtocol.makeSession())
        return WorkRecommendationService(
            taskService: taskService ?? TaskService(apiClient: apiClient),
            apiClient: apiClient,
            tokenProvider: {
                guard let token else { throw PlanIntentError.signedOut }
                return token
            },
            preferencesProvider: { .default },
            now: { fixedNow },
            timeZoneName: "Asia/Kuala_Lumpur"
        )
    }

    private func taskJSON(id: String, title: String, date: String, time: String, minutes: Int, importance: Int = 3, status: String = "pending") -> [String: Any] {
        [
            "id": id, "user_id": "u", "title": title, "task_category": "Work",
            "planned_date": date, "planned_start_time": time, "planned_duration_min": minutes,
            "importance": importance, "energy_level": 3, "focus_level": 3, "total_tasks_today": 2,
            "task_status": status, "created_at": "c", "ai_plan_input_id": "plan-\(id)", "ai_sync_status": "synced",
        ]
    }

    private var tasksBody: Data {
        StubURLProtocol.encode([
            taskJSON(id: "A", title: "Read chapter 4", date: "2026-11-10", time: "8:00 PM", minutes: 45),
            taskJSON(id: "F", title: "Capstone slides", date: "2026-11-09", time: "7:00 PM", minutes: 60, importance: 5),
            taskJSON(id: "G", title: "Algorithms assignment", date: "2026-11-13", time: "10:00 AM", minutes: 45, importance: 4),
            taskJSON(id: "E", title: "Done already", date: "2026-11-10", time: "9:00 AM", minutes: 30, importance: 5, status: "success"),
        ])
    }

    private var outlookBody: Data {
        StubURLProtocol.encode([
            "available": true, "reason": NSNull(), "date": "2026-11-10", "task_count": 1,
            "predicted_success_probability": 0.6,
            "highest_potential": ["id": "A", "title": "Read chapter 4", "success_probability": 0.78, "predicted_failure_reason": NSNull()],
            "needs_attention": ["id": "A", "title": "Read chapter 4", "success_probability": 0.78, "predicted_failure_reason": NSNull()],
            "recommendation": ["code": "protect_time", "title": "Protect the block", "detail": "Plan a distraction-free block."],
            "personalization": ["applied": true, "sample_count": 9, "confidence": 0.31, "history_success_rate": 0.6, "factors": []],
        ] as [String: Any])
    }

    @Test func readsAllTasksAndTheOutlookForTheWindowDayAndWritesNothing() async throws {
        let tasks = tasksBody
        let outlook = outlookBody
        StubURLProtocol.install { request in
            request.path.hasSuffix("/personalized-outlook") ? .json(200, outlook) : .json(200, tasks)
        }
        let taskService = TaskService(apiClient: APIClient(session: StubURLProtocol.makeSession()))

        let result = try await makeService(taskService: taskService).recommend(request: "I have two hours free tonight. What should I work on?")

        #expect(result.recommendation.plannedWork.map(\.id) == ["A"])
        #expect(result.recommendation.suggestions.map(\.id) == ["F"], "the overdue capstone fits the 75 minutes left; Algorithms does not")
        #expect(result.recommendation.suggestions[0].relation == .overdue)
        #expect(result.recommendation.usedAI)
        #expect(result.orderedTasks.map(\.id) == ["A", "F"])
        #expect(result.recommendation.dialog.contains("I recommend “Capstone slides” (1 hr) with the time left because it's high priority"))

        let requests = StubURLProtocol.recordedRequests
        #expect(requests.count == 2)
        #expect(requests.allSatisfy { $0.method == "GET" }, "the flow is read-only")
        let taskFetch = try #require(requests.first { $0.path.hasSuffix("/tasks") })
        #expect(taskFetch.queryParameters["date"] == nil, "overdue and upcoming plans need the unfiltered list")
        let outlookFetch = try #require(requests.first { $0.path.hasSuffix("/personalized-outlook") })
        #expect(outlookFetch.queryParameters["date"] == "2026-11-10")
        #expect(outlookFetch.queryParameters["timezone_name"] == "Asia/Kuala_Lumpur")
        #expect(taskService.tasks.isEmpty, "the app's shared task state is not touched by a background run")
        StubURLProtocol.reset()
    }

    @Test func outlookFailuresFallBackToTheDeterministicAnswer() async throws {
        let tasks = tasksBody
        StubURLProtocol.install { request in
            request.path.hasSuffix("/personalized-outlook") ? .detail(503, "AI V2 model artifacts are not loaded") : .json(200, tasks)
        }

        let result = try await makeService().recommend(request: "two hours tonight")

        #expect(result.recommendation.usedAI == false)
        #expect(result.recommendation.suggestions.map(\.id) == ["F"])
        #expect(result.recommendation.dialog.contains("The AI outlook isn't available right now, so this is ranked by priority and timing."))
        StubURLProtocol.reset()
    }

    @Test func taskFetchFailuresAreReportedAsBackendErrors() async {
        StubURLProtocol.install { _ in .detail(500, "Primary database is not configured.") }

        await #expect(throws: PlanIntentError.backend("Primary database is not configured.")) {
            try await makeService().recommend(request: nil)
        }
        StubURLProtocol.reset()
    }

    @Test func pastWindowsAndSignedOutUsersNeverReachTheNetwork() async throws {
        StubURLProtocol.install { _ in .detail(500, "should not be called") }

        let past = try await makeService().recommend(request: "What should I work on this morning?")
        #expect(past.recommendation.dialog.hasPrefix("That time has already passed today."))
        #expect(past.tasks.isEmpty)

        await #expect(throws: PlanIntentError.signedOut) {
            try await makeService(token: nil).recommend(request: "tonight")
        }
        #expect(StubURLProtocol.recordedRequests.isEmpty)
        StubURLProtocol.reset()
    }

    @Test func outlookDecodesTheBackendShapeLeniently() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        let full = try decoder.decode(PersonalizedOutlookResponse.self, from: outlookBody)
        #expect(full.available)
        #expect(full.highestPotential?.successPercent == 78)
        #expect(full.recommendation?.title == "Protect the block")
        #expect(full.personalization.sampleCount == 9)

        let empty = try decoder.decode(PersonalizedOutlookResponse.self, from: StubURLProtocol.encode([
            "available": false, "reason": "no_pending_plans", "date": NSNull(), "task_count": 0,
            "predicted_success_probability": NSNull(), "highest_potential": NSNull(), "needs_attention": NSNull(),
            "recommendation": NSNull(),
            "personalization": ["applied": false, "sample_count": 0, "confidence": 0.0, "history_success_rate": NSNull(), "factors": []],
        ] as [String: Any]))
        #expect(empty.available == false)
        #expect(empty.reason == "no_pending_plans")
        #expect(empty.highestPotential == nil)
    }
}

}
