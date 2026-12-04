import Foundation
import Testing
@testable import HabitTrace

/// The deterministic routine check: weekday, departure window, enabled
/// flag, linked plan, suppression, and day boundaries, with no location
/// and no network.
struct RoutineEvaluatorTests {
    /// Mountain Time, where the example user lives.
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

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// Friday 4 Dec 2026 at the given local time in Denver.
    private func friday(_ hour: Int, _ minute: Int) -> Date {
        date(2026, 12, 4, hour, minute, in: denver)
    }

    private var routine: SmartRoutine { SmartRoutine.fridayPickleball() }

    private func plan(_ title: String, dateKey: String = "2026-12-04", start: Int? = 10 * 60, status: String = "pending") -> RoutinePlanSnapshot {
        RoutinePlanSnapshot(id: UUID().uuidString, title: title, dateKey: dateKey, startMinutes: start, status: status)
    }

    private func evaluate(
        _ routines: [SmartRoutine],
        at now: Date,
        plans: [RoutinePlanSnapshot]? = [],
        trigger: RoutineTrigger = .automation,
        calendar: Calendar? = nil
    ) -> RoutineEvaluation {
        RoutineEvaluator.evaluate(routines: routines, now: now, calendar: calendar ?? denver, plans: plans, trigger: trigger)
    }

    @Test func fridayInsideTheWindowSuggestsTheStop() throws {
        let result = evaluate([routine], at: friday(9, 15), plans: [plan("Pickleball")])
        let suggestion = try #require(result.suggestion)
        #expect(suggestion.routineName == "Friday Pickleball")
        #expect(suggestion.occurrenceKey == "2026-12-04")
        #expect(suggestion.actionKind == .openApp)
        #expect(suggestion.appName == "Starbucks")
        #expect(suggestion.message == "Heading to Friday Pickleball? Want to open Starbucks on the way?")
        #expect(suggestion.linkedPlan == .found(title: "Pickleball", startMinutes: 600))
        #expect(suggestion.reason.contains("Pickleball"))
        #expect(suggestion.alreadySuggested == false)
    }

    @Test func wrongWeekdayDoesNotMatch() {
        let thursday = date(2026, 12, 3, 9, 15, in: denver)
        let result = evaluate([routine], at: thursday)
        #expect(result == .noMatch(reason: "Friday Pickleball is on Friday, not Thursday."))
    }

    @Test func departureWindowEdges() {
        #expect(evaluate([routine], at: friday(8, 29)).suggestion == nil)
        #expect(evaluate([routine], at: friday(8, 30)).suggestion != nil)
        #expect(evaluate([routine], at: friday(10, 0)).suggestion != nil)
        #expect(evaluate([routine], at: friday(10, 1)).suggestion == nil)
        if case .noMatch(let reason) = evaluate([routine], at: friday(14, 0)) {
            #expect(reason.contains("departure window"))
        }
    }

    @Test func disabledRoutineIsSkipped() {
        var disabled = routine
        disabled.isEnabled = false
        #expect(evaluate([disabled], at: friday(9, 15)) == .noMatch(reason: "Friday Pickleball is turned off."))
    }

    @Test func automationDoesNotRepeatAnOccurrenceButManualChecksStillShowIt() throws {
        var shown = routine
        shown.lastSuggestedOccurrence = "2026-12-04"

        #expect(evaluate([shown], at: friday(9, 15), trigger: .automation)
            == .noMatch(reason: "Friday Pickleball was already suggested for 2026-12-04."))

        let manual = try #require(evaluate([shown], at: friday(9, 15), trigger: .manual).suggestion)
        #expect(manual.alreadySuggested)
        #expect(manual.reason.contains("already suggested"))

        // A different Friday is a new occurrence.
        var lastWeek = routine
        lastWeek.lastSuggestedOccurrence = "2026-11-27"
        #expect(evaluate([lastWeek], at: friday(9, 15)).suggestion != nil)
    }

    @Test func missingLinkedPlanStillSuggestsButSaysSo() throws {
        let suggestion = try #require(evaluate([routine], at: friday(9, 15), plans: [plan("Dentist")]).suggestion)
        #expect(suggestion.linkedPlan == .notFound)
        #expect(suggestion.reason.contains("routine schedule only"))
    }

    @Test func loggedLinkedPlanStopsTheSuggestion() {
        let result = evaluate([routine], at: friday(9, 15), plans: [plan("Pickleball", status: "success")])
        #expect(result == .noMatch(reason: "Friday Pickleball: “Pickleball” is already logged for 2026-12-04."))
    }

    @Test func unavailablePlansGiveASafeScheduleOnlySuggestion() throws {
        let suggestion = try #require(evaluate([routine], at: friday(9, 15), plans: nil).suggestion)
        #expect(suggestion.linkedPlan == .unavailable)
        #expect(suggestion.reason.contains("couldn't be checked"))
    }

    @Test func unlinkedRoutineIgnoresPlans() throws {
        var unlinked = routine
        unlinked.linkedPlanTitle = ""
        let suggestion = try #require(evaluate([unlinked], at: friday(9, 15), plans: nil).suggestion)
        #expect(suggestion.linkedPlan == .notLinked)
    }

    @Test func noRoutinesIsANoMatch() {
        #expect(evaluate([], at: friday(9, 15)) == .noMatch(reason: "No routines are set up yet."))
    }

    @Test func sameInstantIsADifferentWeekdayInAnotherTimeZone() {
        // 9:15 AM Friday in Denver is 1:15 AM Saturday in Tokyo.
        let instant = friday(9, 15)
        #expect(evaluate([routine], at: instant, calendar: denver).suggestion != nil)
        #expect(evaluate([routine], at: instant, calendar: tokyo).suggestion == nil)
    }

    @Test func windowCrossingMidnightBelongsToTheRoutineDay() throws {
        var lateNight = routine
        lateNight.departureMinutes = 23 * 60 + 50
        lateNight.activityMinutes = 30 // earlier than departure, so the window ends 30 min after departure
        lateNight.leadMinutes = 30
        lateNight.linkedPlanTitle = ""

        // Saturday 00:10 falls inside Friday's window (23:20–00:20).
        let saturdayEarly = date(2026, 12, 5, 0, 10, in: denver)
        let suggestion = try #require(evaluate([lateNight], at: saturdayEarly).suggestion)
        #expect(suggestion.occurrenceKey == "2026-12-04")

        let saturdayLater = date(2026, 12, 5, 0, 30, in: denver)
        #expect(evaluate([lateNight], at: saturdayLater).suggestion == nil)
    }

    @Test func firstMatchingRoutineWinsAndOthersExplainThemselves() throws {
        var saturday = routine
        saturday.name = "Saturday Hike"
        saturday.weekday = 7
        let suggestion = try #require(evaluate([saturday, routine], at: friday(9, 15)).suggestion)
        #expect(suggestion.routineName == "Friday Pickleball")
    }

    @Test func appDeclaresNoLocationUsage() {
        // The MVP's departure trigger is the user's Shortcuts automation;
        // the app itself must not request location.
        let keys = [
            "NSLocationWhenInUseUsageDescription",
            "NSLocationAlwaysAndWhenInUseUsageDescription",
            "NSLocationAlwaysUsageDescription",
        ]
        for key in keys {
            #expect(Bundle.main.object(forInfoDictionaryKey: key) == nil, "\(key) should not be declared")
        }
    }
}

/// Routines persist on this device only, through `UserDefaults`, scoped to
/// the signed-in user.
@MainActor
struct SmartRoutineStoreTests {
    private let userA = "user-a"
    private let userB = "user-b"
    private let baseKey = "routines.test"

    private func makeStore(userID: String? = "user-a") -> (SmartRoutineStore, UserDefaults, String) {
        let suite = "SmartRoutineStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (SmartRoutineStore(defaults: defaults, baseKey: baseKey, userID: userID), defaults, suite)
    }

    private func reopen(_ defaults: UserDefaults, as userID: String?) -> SmartRoutineStore {
        SmartRoutineStore(defaults: defaults, baseKey: baseKey, userID: userID)
    }

    // Existing CRUD keeps working for a signed-in user.
    @Test func routinesRoundTripThroughDefaults() {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        let routine = SmartRoutine.fridayPickleball()

        store.add(routine)
        #expect(store.routines == [routine])
        #expect(reopen(defaults, as: userA).routines == [routine])
    }

    @Test func updateEnableAndRemovePersist() {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        var routine = SmartRoutine.fridayPickleball()
        store.add(routine)

        routine.departureMinutes = 8 * 60 + 45
        store.update(routine)
        #expect(store.routine(id: routine.id)?.departureMinutes == 8 * 60 + 45)

        store.setEnabled(false, id: routine.id)
        #expect(reopen(defaults, as: userA).routine(id: routine.id)?.isEnabled == false)

        store.remove(id: routine.id)
        #expect(store.routines.isEmpty)
        #expect(reopen(defaults, as: userA).routines.isEmpty)
    }

    @Test func suggestionMarksSurviveReloadAndCanBeCleared() {
        let (store, defaults, suite) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        let routine = SmartRoutine.fridayPickleball()
        store.add(routine)

        store.markSuggested(id: routine.id, occurrenceKey: "2026-12-04")
        #expect(reopen(defaults, as: userA).routine(id: routine.id)?.lastSuggestedOccurrence == "2026-12-04")

        store.clearSuggestion(id: routine.id)
        #expect(store.routine(id: routine.id)?.lastSuggestedOccurrence == nil)
    }

    // MARK: - Per-user isolation

    @Test func userBCannotSeeUserARoutinesAndSwitchingBackRestoresThem() {
        let (store, defaults, suite) = makeStore(userID: userA)
        defer { defaults.removePersistentDomain(forName: suite) }
        let pickleball = SmartRoutine.fridayPickleball()
        store.add(pickleball)

        store.switchUser(userB)
        #expect(store.userID == userB)
        #expect(store.routines.isEmpty)

        var hike = SmartRoutine.fridayPickleball()
        hike.name = "Saturday Hike"
        hike.weekday = 7
        store.add(hike)
        #expect(store.routines == [hike])

        store.switchUser(userA)
        #expect(store.routines == [pickleball])

        // Fresh instances see only their own user's data.
        #expect(reopen(defaults, as: userA).routines == [pickleball])
        #expect(reopen(defaults, as: userB).routines == [hike])
    }

    @Test func signingOutClearsVisibleStateAndIgnoresWrites() {
        let (store, defaults, suite) = makeStore(userID: userA)
        defer { defaults.removePersistentDomain(forName: suite) }
        let pickleball = SmartRoutine.fridayPickleball()
        store.add(pickleball)

        store.switchUser(nil)
        #expect(store.isSignedIn == false)
        #expect(store.routines.isEmpty)

        store.add(SmartRoutine.fridayPickleball())
        #expect(store.routines.isEmpty)

        // User A's saved routines are untouched by the signed-out session.
        #expect(reopen(defaults, as: userA).routines == [pickleball])
        #expect(reopen(defaults, as: nil).routines.isEmpty)
    }

    @Test func suggestionSuppressionIsIsolatedPerUser() {
        let (store, defaults, suite) = makeStore(userID: userA)
        defer { defaults.removePersistentDomain(forName: suite) }
        let routineA = SmartRoutine.fridayPickleball()
        store.add(routineA)
        store.markSuggested(id: routineA.id, occurrenceKey: "2026-12-04")

        store.switchUser(userB)
        let routineB = SmartRoutine.fridayPickleball()
        store.add(routineB)
        #expect(store.routine(id: routineB.id)?.lastSuggestedOccurrence == nil)
        // Marking A's id while B is active touches nothing.
        store.markSuggested(id: routineA.id, occurrenceKey: "2026-12-04")
        #expect(store.routines == [routineB])

        store.switchUser(userA)
        #expect(store.routine(id: routineA.id)?.lastSuggestedOccurrence == "2026-12-04")
    }

    @Test func legacyGlobalKeyIsNeitherShownNorOverwritten() throws {
        let (store, defaults, suite) = makeStore(userID: userA)
        defer { defaults.removePersistentDomain(forName: suite) }

        // Data written by the pre-isolation build under the bare key.
        let legacy = try JSONEncoder().encode([SmartRoutine.fridayPickleball()])
        defaults.set(legacy, forKey: baseKey)

        store.switchUser(userA)
        #expect(store.routines.isEmpty)
        store.add(SmartRoutine.fridayPickleball())

        #expect(defaults.data(forKey: baseKey) == legacy)
        #expect(SmartRoutineStore.storageKey(baseKey: baseKey, userID: userA) == "routines.test.user-a")
        #expect(SmartRoutineStore.storageKey(baseKey: baseKey, userID: nil) == nil)
        #expect(SmartRoutineStore.storageKey(baseKey: baseKey, userID: "") == nil)
    }

    // MARK: - Siri entry point

    @Test func siriCheckWithoutASessionReturnsNoSuggestionAndClearsTheStore() {
        let (store, defaults, suite) = makeStore(userID: userA)
        defer { defaults.removePersistentDomain(forName: suite) }
        store.add(SmartRoutine.fridayPickleball())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Denver")!
        let friday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 9, minute: 15))!

        let signedOut = CheckSmartRoutineIntent.check(userID: nil, store: store, plans: nil, now: friday, calendar: calendar, isTestRun: false)
        #expect(signedOut == .noMatch(reason: CheckSmartRoutineIntent.signedOutReason))
        #expect(store.routines.isEmpty)
        #expect(store.isSignedIn == false)

        // The owner still gets the suggestion, and an automation run marks it.
        let ownerRun = CheckSmartRoutineIntent.check(userID: userA, store: store, plans: nil, now: friday, calendar: calendar, isTestRun: false)
        #expect(ownerRun.suggestion?.routineName == "Friday Pickleball")
        #expect(store.routines.first?.lastSuggestedOccurrence == "2026-12-04")

        // Another user on the same device has no routines to check.
        let otherUser = CheckSmartRoutineIntent.check(userID: userB, store: store, plans: nil, now: friday, calendar: calendar, isTestRun: false)
        #expect(otherUser == .noMatch(reason: "No routines are set up yet."))
    }

    @Test func storageIsDescribedAsLocalOnly() {
        #expect(SmartRoutineStore.storageDescription.contains("this iPhone only"))
    }

    @Test func validationCatchesEmptyNameAndMissingApp() {
        var routine = SmartRoutine.fridayPickleball()
        #expect(routine.validationError == nil)
        routine.name = "  "
        #expect(routine.validationError == "Give the routine a name.")
        routine.name = "Pickleball"
        routine.appName = ""
        #expect(routine.validationError == "Name the app to suggest.")
        routine.actionKind = .reminderOnly
        #expect(routine.validationError == nil)
    }
}
