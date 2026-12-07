import Foundation
import Testing
@testable import HabitTrace

/// Deterministic discovery over synthetic plans and outcomes: what counts
/// as a routine, what does not, and what the evidence says.
struct RoutineDiscoveryEngineTests {
    private let denver: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Denver")!
        return calendar
    }()

    private let tokyo: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    // Friday 4 Dec 2026, 8:00 PM Denver.
    private var now: Date {
        denver.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 20, minute: 0))!
    }

    /// The last four Fridays up to and including 4 Dec 2026.
    private let fridays = ["2026-11-13", "2026-11-20", "2026-11-27", "2026-12-04"]

    private func task(_ id: String, _ title: String, _ date: String, start: Int? = 10 * 60, status: String = "pending", category: String? = "Fitness/Health") -> DiscoveryTaskRecord {
        DiscoveryTaskRecord(id: id, title: title, category: category, dateKey: date, startMinutes: start, status: status)
    }

    private func completed(_ taskID: String, actualStart: Date? = nil) -> DiscoveryExecutionRecord {
        DiscoveryExecutionRecord(taskID: taskID, outcomeStatus: .completed, taskStatus: "success", actualStart: actualStart)
    }

    private func discover(_ tasks: [DiscoveryTaskRecord], executions: [DiscoveryExecutionRecord] = [], calendar: Calendar? = nil) -> [RoutineDiscovery] {
        RoutineDiscoveryEngine.discover(tasks: tasks, executions: executions, now: now, calendar: calendar ?? denver)
    }

    @Test func repeatedFridayPickleballIsDiscoveredWithEvidence() throws {
        let tasks = [
            task("t1", "Pickleball Open Play", fridays[0], start: 10 * 60, status: "success"),
            task("t2", "Pickleball Open Play", fridays[1], start: 10 * 60 + 15, status: "success"),
            task("t3", "Pickleball open play", fridays[3], start: 9 * 60 + 50, status: "success"),
        ]
        let found = discover(tasks, executions: [completed("t1"), completed("t2"), completed("t3")])
        let routine = try #require(found.first)
        #expect(found.count == 1)
        #expect(routine.weekday == 6)
        #expect(routine.name == "Friday Pickleball Open Play")
        #expect(routine.activityTitle == "Pickleball Open Play")
        #expect(routine.typicalStartMinutes == 10 * 60)
        #expect(routine.patternKey == "6|pickleball open play")
        #expect(routine.category == "Fitness/Health")
        #expect(routine.evidence.kind == .completed)
        #expect(routine.evidence.completedCount == 3)
        #expect(routine.evidence.weeksObserved == 3)
        #expect(routine.evidence.weeksConsidered == 4)
        // The time renders in the device's 12- or 24-hour style; compare with
        // the same formatter the engine uses.
        let tenAM = RoutineEvaluator.timeText(denver.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 10))!, calendar: denver)
        #expect(routine.evidence.summary == "Observed on 3 of the last 4 Fridays around \(tenAM). 3 recorded as completed.")
        #expect(routine.evidence.observations.map(\.taskID) == ["t1", "t2", "t3"])
        #expect(routine.evidence.observations.map(\.dateKey) == [fridays[0], fridays[1], fridays[3]])
    }

    @Test func twoOccurrencesAreNotEnough() {
        let tasks = [task("t1", "Pickleball", fridays[0]), task("t2", "Pickleball", fridays[1])]
        #expect(discover(tasks).isEmpty)
    }

    @Test func threeOccurrencesOnTheSameDayAreNotThreeWeeks() {
        let tasks = [task("a", "Pickleball", fridays[3]), task("b", "Pickleball", fridays[3]), task("c", "Pickleball", fridays[3])]
        #expect(discover(tasks).isEmpty)
    }

    @Test func similarTitlesMergeButUnrelatedOnesDoNot() {
        // Containment merges: "Pickleball" and "Pickleball Open Play".
        let merged = discover([
            task("a", "Pickleball", fridays[0]),
            task("b", "Pickleball Open Play", fridays[1]),
            task("c", "Pickleball", fridays[2]),
        ])
        #expect(merged.count == 1)
        #expect(merged.first?.activityTitle == "Pickleball")

        // Shared first word only: separate activities, neither frequent enough.
        let separate = discover([
            task("a", "Study algorithms", fridays[0], start: 17 * 60),
            task("b", "Study history", fridays[1], start: 17 * 60),
            task("c", "Study algorithms", fridays[2], start: 17 * 60),
            task("d", "Study history", fridays[3], start: 17 * 60),
        ])
        #expect(separate.isEmpty)

        // Numbers are ignored so chapters are one activity.
        let chapters = discover([
            task("a", "Reading chapter 3", fridays[0], start: 20 * 60),
            task("b", "Reading chapter 4", fridays[1], start: 20 * 60),
            task("c", "Reading chapter 5", fridays[2], start: 20 * 60),
        ])
        #expect(chapters.count == 1)
        #expect(chapters.first?.patternKey == "6|read chapter")
    }

    @Test func plannedOnlyPatternsAreLabelledPlanned() throws {
        let tasks = fridays.enumerated().map { index, date in task("p\(index)", "Pickleball", date) }
        let routine = try #require(discover(tasks).first)
        #expect(routine.evidence.kind == .planned)
        #expect(routine.evidence.completedCount == 0)
        #expect(routine.evidence.plannedOnlyCount == 4)
        #expect(routine.evidence.summary.hasSuffix("Planned each time; no completion recorded yet."))

        // Task status alone also counts when no execution is listed.
        let viaStatus = fridays.enumerated().map { index, date in task("s\(index)", "Pickleball", date, status: "success") }
        #expect(discover(viaStatus).first?.evidence.kind == .completed)
    }

    @Test func irregularTimesOrDaysAreNotARoutine() {
        let spreadTimes = [
            task("a", "Gym", fridays[0], start: 6 * 60),
            task("b", "Gym", fridays[1], start: 12 * 60),
            task("c", "Gym", fridays[2], start: 18 * 60),
            task("d", "Gym", fridays[3], start: 21 * 60),
        ]
        #expect(discover(spreadTimes).isEmpty)

        let spreadDays = [
            task("a", "Gym", "2026-11-30"), // Monday
            task("b", "Gym", "2026-12-01"), // Tuesday
            task("c", "Gym", "2026-12-02"), // Wednesday
            task("d", "Gym", "2026-12-03"), // Thursday
        ]
        #expect(discover(spreadDays).isEmpty)
    }

    @Test func largestTimeClusterWinsAndOutliersAreExcluded() throws {
        let tasks = [
            task("a", "Pickleball", fridays[0], start: 10 * 60),
            task("b", "Pickleball", fridays[1], start: 10 * 60 + 30),
            task("c", "Pickleball", fridays[2], start: 9 * 60 + 45),
            task("d", "Pickleball", fridays[3], start: 19 * 60), // evening one-off
        ]
        let routine = try #require(discover(tasks).first)
        #expect(routine.evidence.observations.count == 3)
        #expect(routine.evidence.observations.map(\.taskID).contains("d") == false)
    }

    @Test func plansOutsideTheLookbackAreIgnoredAndFutureOnesToo() {
        let old = ["2026-09-04", "2026-09-11", "2026-09-18"].enumerated().map { index, date in task("o\(index)", "Pickleball", date) }
        #expect(discover(old).isEmpty)
        let future = ["2026-12-11", "2026-12-18", "2026-12-25"].enumerated().map { index, date in task("f\(index)", "Pickleball", date) }
        #expect(discover(future).isEmpty)
    }

    @Test func actualStartTimesFollowTheCalendarTimeZone() throws {
        // 17:00 UTC is 10:00 in Denver and 02:00 the next day in Tokyo.
        let instants = fridays.prefix(3).map { date -> Date in
            let day = RoutineDiscoveryEngine.day(fromKey: date, calendar: denver)!
            return denver.date(byAdding: .hour, value: 10, to: day)!
        }
        let tasks = fridays.prefix(3).enumerated().map { index, date in task("t\(index)", "Pickleball", date, start: nil) }
        let executions = instants.enumerated().map { index, start in completed("t\(index)", actualStart: start) }

        let inDenver = try #require(discover(tasks, executions: executions, calendar: denver).first)
        #expect(inDenver.typicalStartMinutes == 10 * 60)
        #expect(inDenver.evidence.observations.first?.actualStartMinutes == 10 * 60)

        let inTokyo = try #require(discover(tasks, executions: executions, calendar: tokyo).first)
        #expect(inTokyo.typicalStartMinutes == 2 * 60)
        // The plan's own date still decides the weekday.
        #expect(inTokyo.weekday == 6)
    }

    @Test func discoveriesNeverContainPlacesOrDepartures() throws {
        let tasks = fridays.map { date in task(UUID().uuidString, "Pickleball", date) }
        let routine = try #require(discover(tasks).first)
        let text = (routine.name + routine.evidence.summary).lowercased()
        #expect(!text.contains("starbucks"))
        #expect(!text.contains("leave"))
        #expect(!text.contains("location"))
    }
}

/// Learned routines move through discovered → active or dismissed inside
/// the per-user store without duplicating or resurrecting patterns.
@MainActor
struct LearnedRoutineLifecycleTests {
    private let userA = "user-a"
    private let userB = "user-b"
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 20))!

    private func makeStore() -> (SmartRoutineStore, UserDefaults, String) {
        let suite = "LearnedRoutineLifecycleTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (SmartRoutineStore(defaults: defaults, baseKey: "routines.test", userID: userA), defaults, suite)
    }

    private func discovery(name: String = "Friday Pickleball", weekday: Int = 6, key: String = "6|pickleball", observations: Int = 3) -> RoutineDiscovery {
        let items = (0..<observations).map { index in
            RoutineObservation(taskID: "t\(index)", dateKey: "2026-11-\(13 + 7 * index)", title: "Pickleball", plannedStartMinutes: 600, actualStartMinutes: nil, outcome: .completed)
        }
        return RoutineDiscovery(
            name: name, activityTitle: "Pickleball", category: "Fitness/Health", weekday: weekday, typicalStartMinutes: 600, patternKey: key,
            evidence: RoutineEvidence(kind: .completed, observations: items, completedCount: observations, notCompletedCount: 0, plannedOnlyCount: 0,
                                      weeksObserved: observations, weeksConsidered: 4, typicalStartMinutes: 600, lookbackWeeks: 8, summary: "Observed on \(observations) of the last 4 Fridays around 10:00 AM.")
        )
    }

    @Test func discoveredPatternIsSavedOffWithoutInventedDetails() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }

        let result = store.applyDiscoveries([discovery()], now: now)
        #expect(result == (added: 1, updated: 0))
        let learned = try #require(store.learnedRoutines.first)
        #expect(learned.isLearned)
        #expect(learned.state == .discovered)
        #expect(learned.isEnabled == false)
        #expect(learned.actionKind == .reminderOnly)
        #expect(learned.appName.isEmpty)
        #expect(learned.departureMinutes == learned.activityMinutes)
        #expect(learned.linkedPlanTitle == "Pickleball")
        #expect(learned.evidence?.observations.count == 3)
        #expect(store.lastDiscoveryAt == now)
    }

    @Test func repeatedDiscoveryUpdatesInsteadOfDuplicating() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.applyDiscoveries([discovery()], now: now)
        let originalID = try #require(store.learnedRoutines.first?.id)

        #expect(store.applyDiscoveries([discovery()], now: now) == (added: 0, updated: 0))
        #expect(store.applyDiscoveries([discovery(observations: 4)], now: now) == (added: 0, updated: 1))
        #expect(store.learnedRoutines.count == 1)
        #expect(store.learnedRoutines.first?.id == originalID)
        #expect(store.learnedRoutines.first?.evidence?.observations.count == 4)
    }

    @Test func enablingReviewsThePatternAndKeepsUserChoicesOnUpdate() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.applyDiscoveries([discovery()], now: now)
        let id = try #require(store.learnedRoutines.first?.id)

        store.setEnabled(true, id: id)
        #expect(store.routine(id: id)?.state == .active)
        var edited = try #require(store.routine(id: id))
        edited.name = "Friday Pickleball (early)"
        edited.departureMinutes = 9 * 60
        store.update(edited)

        store.applyDiscoveries([discovery(name: "Friday Pickleball Open Play", observations: 4)], now: now)
        let after = try #require(store.routine(id: id))
        #expect(after.name == "Friday Pickleball (early)")
        #expect(after.departureMinutes == 9 * 60)
        #expect(after.isEnabled)
        #expect(after.evidence?.observations.count == 4)
    }

    @Test func dismissedAndDeletedPatternsDoNotReappear() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.applyDiscoveries([discovery()], now: now)
        let id = try #require(store.learnedRoutines.first?.id)

        store.dismiss(id: id)
        #expect(store.learnedRoutines.isEmpty)
        #expect(store.dismissedRoutines.count == 1)
        #expect(store.routine(id: id)?.isEnabled == false)
        store.applyDiscoveries([discovery(observations: 4)], now: now)
        #expect(store.routines.count == 1)
        #expect(store.routine(id: id)?.state == .dismissed)

        store.restore(id: id)
        #expect(store.routine(id: id)?.state == .discovered)

        store.remove(id: id)
        #expect(store.routines.isEmpty)
        #expect(store.ignoredPatternKeys == ["6|pickleball"])
        #expect(store.applyDiscoveries([discovery()], now: now) == (added: 0, updated: 0))
        #expect(store.routines.isEmpty)

        store.clearIgnoredPatterns()
        #expect(store.applyDiscoveries([discovery()], now: now).added == 1)
    }

    @Test func manualRoutineWithTheSamePatternIsNotOverwritten() {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        var manual = SmartRoutine.fridayPickleball()
        manual.patternKey = "6|pickleball"
        store.add(manual)

        store.applyDiscoveries([discovery()], now: now)
        #expect(store.routines.count == 1)
        #expect(store.routines.first == manual)
    }

    @Test func learnedRoutinesAreIsolatedPerUserAndSurviveReload() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.applyDiscoveries([discovery()], now: now)
        let id = try #require(store.learnedRoutines.first?.id)
        store.dismiss(id: id)

        store.switchUser(userB)
        #expect(store.routines.isEmpty)
        #expect(store.dismissedRoutines.isEmpty)
        #expect(store.lastDiscoveryAt == nil)
        store.applyDiscoveries([discovery()], now: now)
        #expect(store.learnedRoutines.first?.state == .discovered)

        store.switchUser(userA)
        #expect(store.dismissedRoutines.count == 1)
        #expect(store.lastDiscoveryAt == now)

        let reopened = SmartRoutineStore(defaults: defaults, baseKey: "routines.test", userID: userA)
        #expect(reopened.dismissedRoutines.first?.id == id)
        #expect(reopened.routine(id: id)?.evidence?.observations.count == 3)
    }

    @Test func learnedRoutineSuggestionNamesTheUsualStartNotADeparture() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.applyDiscoveries([discovery()], now: now)
        let id = try #require(store.learnedRoutines.first?.id)
        store.setEnabled(true, id: id)

        var denver = Calendar(identifier: .gregorian)
        denver.timeZone = TimeZone(identifier: "America/Denver")!
        let friday = denver.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 9, minute: 45))!
        let evaluation = RoutineEvaluator.evaluate(routines: store.routines, now: friday, calendar: denver, plans: nil, trigger: .manual)
        let suggestion = try #require(evaluation.suggestion)
        #expect(suggestion.isLearned)
        #expect(suggestion.kind == .activityReminder)
        #expect(suggestion.message.hasPrefix("Friday Pickleball usually starts around 10:00"))
        #expect(!suggestion.message.lowercased().contains("heading"))
        #expect(!suggestion.message.lowercased().contains("leave"))
        #expect(!suggestion.message.lowercased().contains("starbucks"))
        #expect(suggestion.reason.contains("reminder window around its usual start"))
        #expect(suggestion.reason.contains("No departure time is recorded"))
        #expect(!suggestion.reason.contains("departure window"))

        // Outside the window the explanation is honest about the kind of window too.
        let later = denver.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 14))!
        if case .noMatch(let reason) = RoutineEvaluator.evaluate(routines: store.routines, now: later, calendar: denver, plans: nil, trigger: .manual) {
            #expect(reason.contains("reminder window around its usual start"))
        } else {
            Issue.record("expected no suggestion in the afternoon")
        }
    }

    @Test func learnedRoutineBecomesADepartureSuggestionOnlyWhenTheUserSetsATime() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.applyDiscoveries([discovery()], now: now)
        var routine = try #require(store.learnedRoutines.first)
        #expect(routine.hasDepartureTime == false)
        #expect(routine.suggestionKind == .activityReminder)

        // The user opts in through Edit: a departure time of 9:00 for a 10:00 start.
        routine.hasDepartureTime = true
        routine.departureMinutes = 9 * 60
        routine.isEnabled = true
        routine.state = .active
        store.update(routine)

        var denver = Calendar(identifier: .gregorian)
        denver.timeZone = TimeZone(identifier: "America/Denver")!
        let friday = denver.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 8, minute: 45))!
        let suggestion = try #require(RoutineEvaluator.evaluate(routines: store.routines, now: friday, calendar: denver, plans: nil, trigger: .manual).suggestion)
        #expect(suggestion.kind == .departure)
        #expect(suggestion.message == "Heading to Friday Pickleball? This is your usual time to leave.")
        #expect(suggestion.reason.contains("departure window"))

        // A later discovery pass must not overwrite the user's departure time.
        store.applyDiscoveries([discovery(observations: 4)], now: now)
        #expect(store.routine(id: routine.id)?.departureMinutes == 9 * 60)
        #expect(store.routine(id: routine.id)?.hasDepartureTime == true)
    }

    @Test func manualRoutinesKeepTheirDepartureBehaviour() throws {
        let manual = SmartRoutine.fridayPickleball()
        #expect(manual.hasDepartureTime)
        #expect(manual.suggestionKind == .departure)

        // A record saved before the flag existed decodes as departure-based
        // when manual and reminder-based when learned.
        var withoutFlag = try JSONSerialization.jsonObject(with: JSONEncoder().encode(manual)) as! [String: Any]
        withoutFlag.removeValue(forKey: "hasDepartureTime")
        let decodedManual = try JSONDecoder().decode(SmartRoutine.self, from: JSONSerialization.data(withJSONObject: withoutFlag))
        #expect(decodedManual.hasDepartureTime)
        withoutFlag["origin"] = "learned"
        let decodedLearned = try JSONDecoder().decode(SmartRoutine.self, from: JSONSerialization.data(withJSONObject: withoutFlag))
        #expect(decodedLearned.hasDepartureTime == false)
    }

    @Test func olderPerUserFormatStillLoads() throws {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = try JSONEncoder().encode([SmartRoutine.fridayPickleball()])
        defaults.set(legacy, forKey: "routines.test.\(userA)")

        store.reload()
        #expect(store.manualRoutines.count == 1)
        #expect(store.manualRoutines.first?.origin == .manual)
        #expect(store.manualRoutines.first?.state == .active)
    }
}

extension StubbedNetworkSuites {

/// The discovery service only reads, and binds results to the resolved user.
@MainActor
@Suite
struct RoutineDiscoveryServiceTests {
    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 20))!

    private func taskJSON(id: String, date: String) -> [String: Any] {
        [
            "id": id, "user_id": "u", "title": "Pickleball Open Play", "task_category": "Fitness/Health",
            "planned_date": date, "planned_start_time": "10:00 AM", "planned_duration_min": 90,
            "importance": 3, "energy_level": 3, "focus_level": 3, "total_tasks_today": 1,
            "task_status": "success", "created_at": "c",
        ]
    }

    private func makeService(store: SmartRoutineStore, userID: String? = "user-a", token: String? = "token") -> RoutineDiscoveryService {
        RoutineDiscoveryService(
            apiClient: APIClient(session: StubURLProtocol.makeSession()),
            store: store,
            tokenProvider: {
                guard let token else { throw PlanIntentError.signedOut }
                return token
            },
            userIDProvider: { userID },
            now: { now }
        )
    }

    private func makeStore() -> SmartRoutineStore {
        let suite = "RoutineDiscoveryServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return SmartRoutineStore(defaults: defaults, baseKey: "routines.test", userID: nil)
    }

    @Test func discoveryOnlyReadsAndSavesUnderTheResolvedUser() async throws {
        let tasks = StubURLProtocol.encode(["2026-11-13", "2026-11-20", "2026-11-27", "2026-12-04"].enumerated().map { taskJSON(id: "t\($0.offset)", date: $0.element) })
        StubURLProtocol.install { request in
            switch (request.method, request.path) {
            case ("GET", "/tasks"): return .json(200, tasks)
            case ("GET", "/executions"): return .json(200, StubURLProtocol.encode([[String: Any]]()))
            default: return .detail(500, "unexpected \(request.method) \(request.path)")
            }
        }
        let store = makeStore()

        let result = try await makeService(store: store).run()

        #expect(result.added == 1)
        #expect(result.tasksScanned == 4)
        #expect(result.discoveries.first?.name == "Friday Pickleball Open Play")
        #expect(store.userID == "user-a")
        #expect(store.learnedRoutines.count == 1)
        #expect(store.learnedRoutines.first?.isEnabled == false)
        #expect(StubURLProtocol.recordedRequests.map(\.method) == ["GET", "GET"])
        #expect(StubURLProtocol.recordedRequests.map(\.path) == ["/tasks", "/executions"])
        #expect(store.lastDiscoveryAt == now)
        #expect(makeService(store: store).isDue() == false)
        StubURLProtocol.reset()
    }

    @Test func signedOutDiscoveryMakesNoRequestAndClearsTheStore() async {
        StubURLProtocol.install { _ in .detail(500, "must not be called") }
        let store = makeStore()
        store.switchUser("user-a")

        await #expect(throws: PlanIntentError.signedOut) {
            try await makeService(store: store, userID: nil).run()
        }
        #expect(StubURLProtocol.recordedRequests.isEmpty)
        #expect(store.isSignedIn == false)
        StubURLProtocol.reset()
    }

    @Test func backendFailureIsSurfacedWithoutChangingTheStore() async {
        StubURLProtocol.install { _ in .detail(503, "maintenance") }
        let store = makeStore()

        await #expect(throws: OutcomeIntentError.backend("maintenance")) {
            try await makeService(store: store).run()
        }
        #expect(store.routines.isEmpty)
        #expect(store.lastDiscoveryAt == nil)
        StubURLProtocol.reset()
    }
}

}
