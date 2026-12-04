import Foundation

/// One observed occurrence that supports a learned routine: which plan,
/// on which day, at what time, and what was recorded about it.
nonisolated struct RoutineObservation: Codable, Equatable, Sendable {
    enum Outcome: String, Codable, Sendable {
        /// An execution or task status says it was completed.
        case completed
        /// Logged as not completed.
        case notCompleted = "not_completed"
        /// Planned, with no outcome recorded.
        case planned
    }

    let taskID: String
    /// "yyyy-MM-dd" of the plan.
    let dateKey: String
    let title: String
    let plannedStartMinutes: Int?
    /// From the execution's actual start, when one was recorded.
    let actualStartMinutes: Int?
    let outcome: Outcome
}

/// Why HabitTrace believes a routine exists. Every number here is counted
/// from the user's own plans and outcomes; nothing is predicted.
nonisolated struct RoutineEvidence: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// Enough occurrences were recorded as completed.
        case completed
        /// The activity keeps being planned, but completions were not recorded.
        case planned
    }

    var kind: Kind
    var observations: [RoutineObservation]
    var completedCount: Int
    var notCompletedCount: Int
    var plannedOnlyCount: Int
    /// Distinct occurrences (days) observed.
    var weeksObserved: Int
    /// How many of this weekday fell between the first observation and now.
    var weeksConsidered: Int
    var typicalStartMinutes: Int
    var lookbackWeeks: Int
    /// "Observed on 3 of the last 4 Fridays around 10:00 AM."
    var summary: String

    var firstDateKey: String? { observations.map(\.dateKey).min() }
    var lastDateKey: String? { observations.map(\.dateKey).max() }
}

/// A weekly routine with a departure-time suggestion, such as "Friday
/// pickleball at 10, leave at 9, offer a Starbucks stop".
///
/// Routines are personal settings kept on this device (see
/// `SmartRoutineStore`); they are not backend tasks. A routine may name a
/// plan title so the evaluator can look for that plan on the routine's day,
/// but it never creates plans itself. Learned routines come from
/// `RoutineDiscoveryEngine` and carry their evidence.
nonisolated struct SmartRoutine: Codable, Identifiable, Equatable, Sendable {
    enum ActionKind: String, Codable, CaseIterable, Sendable {
        /// Suggest opening another app; the Shortcuts automation does the opening.
        case openApp = "open_app"
        /// Just the reminder to leave.
        case reminderOnly = "reminder_only"
    }

    enum Origin: String, Codable, Sendable {
        case manual
        case learned
    }

    /// Lifecycle of a routine. Manual routines are always `active`.
    enum State: String, Codable, Sendable {
        /// Learned and waiting for the user's decision; suggestions are off.
        case discovered
        /// Reviewed; suggestions follow `isEnabled`.
        case active
        /// Marked wrong or unwanted; kept so it is not rediscovered.
        case dismissed
    }

    var id: UUID
    var name: String
    /// 1 = Sunday … 7 = Saturday, as `Calendar` numbers weekdays.
    var weekday: Int
    /// Minutes since midnight.
    var activityMinutes: Int
    var departureMinutes: Int
    /// True when the user supplied `departureMinutes`. Learned routines have
    /// no departure evidence, so they stay false until the user sets one;
    /// until then the routine is an activity-time reminder, not a
    /// leave-home suggestion.
    var hasDepartureTime: Bool
    /// The suggestion window opens this many minutes before departure.
    var leadMinutes: Int
    var isEnabled: Bool
    /// Title of the HabitTrace plan this routine goes with; empty for none.
    var linkedPlanTitle: String
    var actionKind: ActionKind
    /// App to suggest when `actionKind` is `.openApp`.
    var appName: String
    /// "yyyy-MM-dd" of the last occurrence a suggestion was shown for.
    var lastSuggestedOccurrence: String?
    var origin: Origin
    var state: State
    /// Stable identity of a learned pattern (weekday + normalized title),
    /// used to update rather than duplicate and to honour dismissals.
    var patternKey: String?
    var evidence: RoutineEvidence?
    var discoveredAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        weekday: Int,
        activityMinutes: Int,
        departureMinutes: Int,
        hasDepartureTime: Bool = true,
        leadMinutes: Int = 30,
        isEnabled: Bool = true,
        linkedPlanTitle: String = "",
        actionKind: ActionKind = .openApp,
        appName: String = "Starbucks",
        lastSuggestedOccurrence: String? = nil,
        origin: Origin = .manual,
        state: State = .active,
        patternKey: String? = nil,
        evidence: RoutineEvidence? = nil,
        discoveredAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.weekday = weekday
        self.activityMinutes = activityMinutes
        self.departureMinutes = departureMinutes
        self.hasDepartureTime = hasDepartureTime
        self.leadMinutes = leadMinutes
        self.isEnabled = isEnabled
        self.linkedPlanTitle = linkedPlanTitle
        self.actionKind = actionKind
        self.appName = appName
        self.lastSuggestedOccurrence = lastSuggestedOccurrence
        self.origin = origin
        self.state = state
        self.patternKey = patternKey
        self.evidence = evidence
        self.discoveredAt = discoveredAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, weekday, activityMinutes, departureMinutes, hasDepartureTime, leadMinutes, isEnabled, linkedPlanTitle
        case actionKind, appName, lastSuggestedOccurrence, origin, state, patternKey, evidence, discoveredAt
    }

    /// Records saved before learned routines existed lack the newer keys.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        weekday = try container.decode(Int.self, forKey: .weekday)
        activityMinutes = try container.decode(Int.self, forKey: .activityMinutes)
        departureMinutes = try container.decode(Int.self, forKey: .departureMinutes)
        leadMinutes = try container.decodeIfPresent(Int.self, forKey: .leadMinutes) ?? 30
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        linkedPlanTitle = try container.decodeIfPresent(String.self, forKey: .linkedPlanTitle) ?? ""
        actionKind = try container.decodeIfPresent(ActionKind.self, forKey: .actionKind) ?? .reminderOnly
        appName = try container.decodeIfPresent(String.self, forKey: .appName) ?? ""
        lastSuggestedOccurrence = try container.decodeIfPresent(String.self, forKey: .lastSuggestedOccurrence)
        origin = try container.decodeIfPresent(Origin.self, forKey: .origin) ?? .manual
        // Older learned records never had departure evidence; manual ones did.
        hasDepartureTime = try container.decodeIfPresent(Bool.self, forKey: .hasDepartureTime) ?? (origin == .manual)
        state = try container.decodeIfPresent(State.self, forKey: .state) ?? .active
        patternKey = try container.decodeIfPresent(String.self, forKey: .patternKey)
        evidence = try container.decodeIfPresent(RoutineEvidence.self, forKey: .evidence)
        discoveredAt = try container.decodeIfPresent(Date.self, forKey: .discoveredAt)
    }

    /// The milestone example: pickleball Fridays at 10, leave at 9.
    static func fridayPickleball() -> SmartRoutine {
        SmartRoutine(
            name: "Friday Pickleball",
            weekday: 6,
            activityMinutes: 10 * 60,
            departureMinutes: 9 * 60,
            leadMinutes: 30,
            linkedPlanTitle: "Pickleball",
            actionKind: .openApp,
            appName: "Starbucks"
        )
    }

    static let leadMinutesRange = 5...120

    var isLearned: Bool { origin == .learned }

    var weekdayName: String {
        let formatter = DateFormatter()
        formatter.locale = .current
        let symbols = formatter.weekdaySymbols ?? []
        return (1...7).contains(weekday) && weekday <= symbols.count ? symbols[weekday - 1] : "Day \(weekday)"
    }

    /// End of the suggestion window: the activity start, or a little after
    /// departure when the activity is not later than departure.
    var windowEndMinutes: Int {
        activityMinutes > departureMinutes ? activityMinutes : departureMinutes + leadMinutes
    }

    var windowStartMinutes: Int {
        departureMinutes - leadMinutes
    }

    /// What the suggestion is about: leaving in time (departure known) or
    /// simply that the activity's usual start is near.
    var suggestionKind: RoutineSuggestion.Kind {
        hasDepartureTime ? .departure : .activityReminder
    }

    /// Plain-language label for the window, honest about what is known.
    var windowLabel: String {
        hasDepartureTime ? "departure window" : "reminder window around its usual start"
    }

    var actionSummary: String {
        switch actionKind {
        case .openApp: "Suggest opening \(appName)"
        case .reminderOnly: "Reminder only"
        }
    }

    var trimmedLinkedPlanTitle: String {
        linkedPlanTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Why the routine cannot be saved, or nil.
    var validationError: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Give the routine a name."
        }
        if !(1...7).contains(weekday) {
            return "Choose a day of the week."
        }
        if !Self.leadMinutesRange.contains(leadMinutes) {
            return "The window must open 5 to 120 minutes before departure."
        }
        if actionKind == .openApp, appName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Name the app to suggest."
        }
        return nil
    }
}
