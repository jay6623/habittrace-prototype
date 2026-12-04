import Foundation

/// The parts of a plan the recommender needs. Built from `HabitTraceTask`
/// on the main actor via `WorkCandidate(task:)`.
nonisolated struct WorkCandidate: Equatable, Sendable, Identifiable {
    var id: String
    var title: String
    /// `"yyyy-MM-dd"`, nil when the plan has no date.
    var dateKey: String?
    /// Minutes since midnight, nil when the stored time is unparseable.
    var startMinutes: Int?
    var durationMinutes: Int
    var importance: Int
    var isPending: Bool

    init(
        id: String,
        title: String,
        dateKey: String?,
        startMinutes: Int?,
        durationMinutes: Int,
        importance: Int = 3,
        isPending: Bool = true
    ) {
        self.id = id
        self.title = title
        self.dateKey = dateKey
        self.startMinutes = startMinutes
        self.durationMinutes = durationMinutes
        self.importance = importance
        self.isPending = isPending
    }

    var endMinutes: Int? { startMinutes.map { $0 + durationMinutes } }
}

/// How a pending plan relates to the asked-for window. Decides whether it
/// is planned work, something to catch up on, or something that would be
/// started early (which the user may want to reschedule).
nonisolated enum WorkRelation: Int, Equatable, Sendable, Comparable {
    /// Planned inside the window: do it as planned.
    case scheduled = 0
    /// Planned on an earlier day and still pending.
    case overdue
    /// Planned earlier today, its time has passed, still pending.
    case earlierToday
    /// Planned on the window's day with no readable time.
    case untimed
    /// Planned later the same day, after the window.
    case laterThatDay
    /// Planned within the next week, after the window's day.
    case upcoming

    static func < (lhs: WorkRelation, rhs: WorkRelation) -> Bool { lhs.rawValue < rhs.rawValue }

    /// True when working on it in the window means moving it earlier.
    var isStartingEarly: Bool { self == .laterThatDay || self == .upcoming }
}

/// One thing to work on, with the reasons Siri gives.
nonisolated struct WorkSuggestion: Equatable, Sendable, Identifiable {
    var candidate: WorkCandidate
    var relation: WorkRelation
    /// Short clauses such as "it's high priority"; joined in the dialog.
    var reasons: [String]
    /// Set when the AI outlook named this plan the day's strongest.
    var aiSuccessPercent: Int?

    var id: String { candidate.id }
}

/// What Siri says, and the plans behind it.
nonisolated struct WorkRecommendation: Equatable, Sendable {
    var window: FreeTimeWindow
    /// Pending plans scheduled inside the window, in start order. These are
    /// recommended as planned work, never as something to move.
    var plannedWork: [WorkCandidate]
    /// Additional work that fits, best first.
    var suggestions: [WorkSuggestion]
    /// Minutes of the window not covered by scheduled plans.
    var openMinutes: Int
    /// Longest stretch of open time, the real limit on what fits.
    var longestOpenBlock: Int
    /// Budget left for additional work after planned work.
    var remainingCapacity: Int
    /// Pending plans considered, including those that did not fit.
    var eligibleCount: Int
    /// True when the AI outlook contributed to the ranking or the text.
    var usedAI: Bool
    var dialog: String

    /// Plans to hand back to Shortcuts in the order they are recommended:
    /// planned work first, then additional suggestions.
    var orderedPlanIDs: [String] {
        plannedWork.map(\.id) + suggestions.map(\.id)
    }
}

/// Deterministic "what should I work on?" over the user's pending plans.
///
/// Availability and conflicts are decided here from the plans' own dates,
/// times, and durations: scheduled plans inside the window are planned
/// work, open blocks between them bound what else fits, and everything
/// else pending (overdue, earlier today, later today, or within a week) is
/// ranked by priority, then urgency, then date. The AI outlook adds one
/// priority step for the day's strongest plan and explicitly experimental
/// probabilities to the text; when it is missing the answer says so.
/// Nothing here changes a plan.
nonisolated enum WorkRecommender {
    static let maxSuggestions = 3
    /// How far ahead a plan may be to count as "start it early".
    static let upcomingHorizonDays = 7
    /// Open stretches shorter than this are not worth recommending into.
    static let minimumUsefulBlock = 15

    static func recommend(
        window: FreeTimeWindow,
        candidates: [WorkCandidate],
        outlook: PersonalizedOutlookResponse?,
        now: Date,
        calendar: Calendar = .current
    ) -> WorkRecommendation {
        let aiAvailable = outlook?.available == true
        let strongest = aiAvailable ? outlook?.highestPotential : nil
        let atRisk = aiAvailable ? outlook?.needsAttention : nil

        var result = WorkRecommendation(
            window: window,
            plannedWork: [],
            suggestions: [],
            openMinutes: 0,
            longestOpenBlock: 0,
            remainingCapacity: 0,
            eligibleCount: 0,
            usedAI: false,
            dialog: ""
        )

        // A past or unreadable window recommends nothing; the dialog explains.
        guard !window.isEmpty else {
            result.dialog = dialog(for: result, outlook: nil, atRisk: nil, now: now, calendar: calendar)
            return result
        }

        let todayKey = SchedulerLogic.dateKey(now, calendar: calendar)
        let windowKey = window.dateKey(calendar: calendar)
        let horizonKey = calendar.date(byAdding: .day, value: upcomingHorizonDays, to: window.day)
            .map { SchedulerLogic.dateKey($0, calendar: calendar) } ?? windowKey

        var related: [(WorkCandidate, WorkRelation)] = []
        for candidate in candidates where candidate.isPending && candidate.durationMinutes > 0 {
            if let relation = relation(of: candidate, window: window, todayKey: todayKey, windowKey: windowKey, horizonKey: horizonKey) {
                related.append((candidate, relation))
            }
        }
        result.eligibleCount = related.count

        // Planned work and the open time around it.
        let planned = related.filter { $0.1 == .scheduled }.map(\.0)
            .sorted { ($0.startMinutes ?? 0) < ($1.startMinutes ?? 0) }
        let blocks = openBlocks(in: window, around: planned)
        let open = blocks.reduce(0, +)
        let longest = blocks.max() ?? 0
        let plannedMinutes = window.endMinutes - window.startMinutes - open
        var capacity = max(0, min(window.freeMinutes - plannedMinutes, open))

        result.plannedWork = planned
        result.openMinutes = open
        result.longestOpenBlock = longest

        // Everything else, ranked, then packed greedily into the capacity.
        let ranked = related
            .filter { $0.1 != .scheduled }
            .sorted { lhs, rhs in
                rank(lhs.0, lhs.1, strongestID: strongest?.id) < rank(rhs.0, rhs.1, strongestID: strongest?.id)
            }

        var suggestions: [WorkSuggestion] = []
        for (candidate, relation) in ranked where suggestions.count < maxSuggestions {
            guard longest >= minimumUsefulBlock,
                  candidate.durationMinutes <= capacity,
                  candidate.durationMinutes <= longest
            else { continue }
            let percent = strongest?.id == candidate.id ? strongest?.successPercent : nil
            suggestions.append(WorkSuggestion(
                candidate: candidate,
                relation: relation,
                reasons: reasons(for: candidate, relation: relation, window: window, now: now, calendar: calendar),
                aiSuccessPercent: percent
            ))
            capacity -= candidate.durationMinutes
        }

        result.suggestions = suggestions
        result.remainingCapacity = capacity
        result.usedAI = aiAvailable && (strongest != nil || atRisk != nil)
        result.dialog = dialog(for: result, outlook: aiAvailable ? outlook : nil, atRisk: atRisk, now: now, calendar: calendar)
        return result
    }

    // MARK: - Classification

    /// Nil when the plan is not something to work on in this window: dated
    /// between today and a future window day (it still has its own day),
    /// or more than a week out.
    static func relation(
        of candidate: WorkCandidate,
        window: FreeTimeWindow,
        todayKey: String,
        windowKey: String,
        horizonKey: String
    ) -> WorkRelation? {
        guard let dateKey = candidate.dateKey else { return nil }
        if dateKey < todayKey { return .overdue }
        if dateKey == windowKey {
            guard let start = candidate.startMinutes else { return .untimed }
            let end = start + candidate.durationMinutes
            if start < window.endMinutes, end > window.startMinutes { return .scheduled }
            if start >= window.endMinutes { return .laterThatDay }
            // Before the window: a missed plan only once its day is today.
            return windowKey == todayKey ? .earlierToday : nil
        }
        if dateKey > windowKey, dateKey <= horizonKey { return .upcoming }
        return nil
    }

    /// Lower sorts first: priority (with one step added for the AI's
    /// strongest plan), then urgency, then the earlier date and time.
    private static func rank(_ candidate: WorkCandidate, _ relation: WorkRelation, strongestID: String?) -> (Int, Int, String, Int) {
        let boosted = min(5, candidate.importance + (candidate.id == strongestID ? 1 : 0))
        return (-boosted, relation.rawValue, candidate.dateKey ?? "", candidate.startMinutes ?? Int.max)
    }

    // MARK: - Availability

    /// Lengths of the stretches inside the window not covered by the given
    /// plans. Plans are clamped to the window; unreadable times are ignored.
    static func openBlocks(in window: FreeTimeWindow, around planned: [WorkCandidate]) -> [Int] {
        var blocks: [Int] = []
        var cursor = window.startMinutes
        let busy = planned
            .compactMap { candidate -> (Int, Int)? in
                guard let start = candidate.startMinutes else { return nil }
                return (max(start, window.startMinutes), min(start + candidate.durationMinutes, window.endMinutes))
            }
            .sorted { $0.0 < $1.0 }
        for (start, end) in busy {
            if start > cursor { blocks.append(start - cursor) }
            cursor = max(cursor, end)
        }
        if window.endMinutes > cursor { blocks.append(window.endMinutes - cursor) }
        return blocks
    }

    // MARK: - Reasons

    private static func reasons(for candidate: WorkCandidate, relation: WorkRelation, window: FreeTimeWindow, now: Date, calendar: Calendar) -> [String] {
        var reasons: [String] = []
        if candidate.importance >= 4 {
            reasons.append("it's high priority")
        }
        switch relation {
        case .overdue:
            reasons.append("it's still pending from \(dayName(candidate.dateKey, calendar: calendar))")
        case .earlierToday:
            reasons.append("it was planned for \(timeText(candidate.startMinutes, on: window.day, calendar: calendar)) today and is still pending")
        case .untimed:
            reasons.append("it's planned for \(window.dayText(now: now, calendar: calendar)) without a set time")
        case .laterThatDay:
            reasons.append("it's planned for later at \(timeText(candidate.startMinutes, on: window.day, calendar: calendar)), so you'd be starting it early")
        case .upcoming:
            reasons.append("it's planned for \(dayName(candidate.dateKey, calendar: calendar)), so you'd be starting it early")
        case .scheduled:
            break
        }
        reasons.append("it fits your available time")
        return reasons
    }

    // MARK: - Spoken text

    private static func dialog(
        for result: WorkRecommendation,
        outlook: PersonalizedOutlookResponse?,
        atRisk: OutlookTaskScore?,
        now: Date,
        calendar: Calendar
    ) -> String {
        let window = result.window
        let when = window.whenText(now: now, calendar: calendar)
        let dayText = window.dayText(now: now, calendar: calendar)

        if window.isPast {
            return "That time has already passed \(dayText). Ask about later today or tomorrow."
        }
        if window.isEmpty {
            return "I couldn't work out a free block from that. Try something like “two hours tonight”."
        }
        if result.eligibleCount == 0 {
            return "You have no pending plans to work on \(when), so your \(window.freeText) is open. Say “Plan with HabitTrace” to add one. I haven't changed any plans."
        }

        var sentences: [String] = []

        // 1. Availability, and planned work as the first recommendation.
        if result.plannedWork.isEmpty {
            sentences.append("You have \(window.freeText) available \(when).")
        } else {
            let listed = result.plannedWork.prefix(2).map { candidate in
                "“\(candidate.title)” at \(timeText(candidate.startMinutes, on: window.day, calendar: calendar)) for \(TaskTimeFormatting.durationText(minutes: candidate.durationMinutes))"
            }
            let more = result.plannedWork.count - listed.count
            var planned = "\(capitalized(when)) you already have \(joined(Array(listed)))"
            if more > 0 { planned += " and \(more) more" }
            // Capacity before packing: what the user can still fill.
            let available = result.remainingCapacity + result.suggestions.reduce(0) { $0 + $1.candidate.durationMinutes }
            if available >= minimumUsefulBlock {
                planned += ", which leaves about \(TaskTimeFormatting.durationText(minutes: available)) open"
            }
            sentences.append(planned + ".")
            let first = result.plannedWork[0]
            sentences.append("Start with “\(first.title)” as planned.")
        }

        // 2. Additional work, lead first with its reasons.
        if let lead = result.suggestions.first {
            let order = result.plannedWork.isEmpty ? "first" : "with the time left"
            sentences.append("I recommend “\(lead.candidate.title)” (\(TaskTimeFormatting.durationText(minutes: lead.candidate.durationMinutes))) \(order) because \(joined(lead.reasons)).")
            if let percent = lead.aiSuccessPercent {
                sentences.append("The AI outlook also rates it your strongest plan \(dayText) at \(percent)%, an experimental estimate.")
            }
            let others = result.suggestions.dropFirst()
            if !others.isEmpty {
                let names = others.map { suggestion -> String in
                    var name = "“\(suggestion.candidate.title)” (\(TaskTimeFormatting.durationText(minutes: suggestion.candidate.durationMinutes)))"
                    switch suggestion.relation {
                    case .laterThatDay:
                        name += ", planned for later at \(timeText(suggestion.candidate.startMinutes, on: window.day, calendar: calendar))"
                    case .upcoming:
                        name += ", planned for \(dayName(suggestion.candidate.dateKey, calendar: calendar, relativeTo: now))"
                    default:
                        break
                    }
                    return name
                }
                sentences.append("You could also work on \(joined(Array(names))) afterward.")
            }
            if result.suggestions.contains(where: { $0.relation.isStartingEarly }) {
                sentences.append("Starting a plan early means you may want to reschedule it; I can't move plans from here.")
            }
            if let atRisk, atRisk.id != lead.id, result.suggestions.contains(where: { $0.id == atRisk.id }) {
                var warning = "“\(atRisk.title)” is the plan most at risk \(dayText), predicted \(atRisk.successPercent)%, an experimental estimate."
                if let action = outlook?.recommendation, !action.title.isEmpty {
                    warning += " The AI suggests: \(action.title)."
                }
                sentences.append(warning)
            }
        } else if result.eligibleCount > result.plannedWork.count {
            // Pending work exists but nothing fits; say which limit applies.
            let waiting = result.eligibleCount - result.plannedWork.count
            let noun = waiting == 1 ? "plan" : "plans"
            if result.longestOpenBlock < minimumUsefulBlock {
                sentences.append("Your scheduled plans leave no open block \(when), so stick with what's planned; \(waiting) other pending \(noun) will have to wait.")
            } else if result.remainingCapacity < minimumUsefulBlock {
                sentences.append("That fills your \(window.freeText); \(waiting) other pending \(noun) will have to wait.")
            } else {
                sentences.append("None of your \(waiting) other pending \(noun) fit: the longest open block is \(TaskTimeFormatting.durationText(minutes: min(result.longestOpenBlock, result.remainingCapacity))).")
            }
        }

        if outlook == nil {
            sentences.append("The AI outlook isn't available right now, so this is ranked by priority and timing.")
        }
        sentences.append("I haven't changed any plans.")
        return sentences.joined(separator: " ")
    }

    // MARK: - Formatting helpers

    private static func timeText(_ minutes: Int?, on day: Date, calendar: Calendar) -> String {
        guard let minutes else { return "an unset time" }
        return TaskTimeFormatting.displayTime(SchedulerLogic.referenceDate(minutes: minutes, on: day, calendar: calendar))
    }

    /// "Tuesday, Nov 10", or "tomorrow" when `relativeTo` is given and the
    /// key is the next day.
    private static func dayName(_ dateKey: String?, calendar: Calendar, relativeTo now: Date? = nil) -> String {
        guard let dateKey, let day = SchedulerLogic.date(fromDateKey: dateKey, calendar: calendar) else { return "an earlier day" }
        if let now,
           let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           calendar.isDate(day, inSameDayAs: tomorrow) {
            return "tomorrow"
        }
        return day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    private static func capitalized(_ text: String) -> String {
        NaturalLanguagePlanParser.capitalizingFirstLetter(text)
    }

    private static func joined(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return "\(items[0]) and \(items[1])"
        default: return items.dropLast().joined(separator: ", ") + ", and \(items[items.count - 1])"
        }
    }
}

@MainActor
extension WorkCandidate {
    /// Projects a task onto the fields the recommender needs.
    init(task: HabitTraceTask) {
        self.init(
            id: task.id,
            title: task.title,
            dateKey: task.plannedDate,
            startMinutes: task.startMinutes,
            durationMinutes: task.plannedDurationMin ?? 0,
            importance: task.importance ?? 3,
            isPending: task.taskStatus == nil || task.taskStatus == "pending"
        )
    }
}
