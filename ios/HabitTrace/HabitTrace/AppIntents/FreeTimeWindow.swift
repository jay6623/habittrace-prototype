import Foundation

/// The block of time a "what should I work on?" question refers to, read
/// from phrases such as "two hours free tonight", "45 minutes at 3 PM", or
/// nothing at all (the rest of today). Pure value; the recommender turns it
/// into a filter over the day's plans.
nonisolated struct FreeTimeWindow: Equatable, Sendable {
    enum Daypart: String, Equatable, Sendable {
        case morning, afternoon, evening

        /// Minutes since midnight bounding the daypart.
        var bounds: (start: Int, end: Int) {
            switch self {
            case .morning: (6 * 60, 12 * 60)
            case .afternoon: (12 * 60, 18 * 60)
            case .evening: (18 * 60, 23 * 60)
            }
        }

        /// "tonight" / "this morning" today, "tomorrow evening" otherwise.
        func label(dayText: String) -> String {
            switch (self, dayText) {
            case (.evening, "today"): "tonight"
            case (_, "today"): "this \(rawValue)"
            case (.evening, "tomorrow"): "tomorrow evening"
            case (_, "tomorrow"): "tomorrow \(rawValue)"
            default: "\(dayText) in the \(rawValue)"
            }
        }
    }

    enum Source: Equatable, Sendable {
        /// "at 3 PM", "from 7".
        case explicitTime
        /// "tonight", "tomorrow morning".
        case daypart(Daypart)
        /// Nothing said: from now (or the start of availability) to the end
        /// of the user's daily availability.
        case remainderOfDay
    }

    /// Start of the day the window is on.
    var day: Date
    var startMinutes: Int
    var endMinutes: Int
    /// How long the user said they have; the window length when unsaid.
    var freeMinutes: Int
    var source: Source
    /// True when the asked-for time is already over today.
    var isPast = false

    var isEmpty: Bool { isPast || endMinutes <= startMinutes || freeMinutes <= 0 }

    func dateKey(calendar: Calendar = .current) -> String {
        SchedulerLogic.dateKey(day, calendar: calendar)
    }

    /// True when a plan starting at `minutes` lies inside the window.
    func contains(startMinutes minutes: Int) -> Bool {
        minutes >= startMinutes && minutes < endMinutes
    }

    func isToday(now: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(day, inSameDayAs: now)
    }

    /// "today", "tomorrow", or "on Friday, Nov 13".
    func dayText(now: Date, calendar: Calendar = .current) -> String {
        if isToday(now: now, calendar: calendar) { return "today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           calendar.isDate(day, inSameDayAs: tomorrow) {
            return "tomorrow"
        }
        return "on " + day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    /// Spoken placement for the end of a clause: "tonight", "between
    /// 3:00 PM and 3:45 PM today", "for the rest of today", "tomorrow".
    func whenText(now: Date, calendar: Calendar = .current) -> String {
        let dayText = dayText(now: now, calendar: calendar)
        switch source {
        case .daypart(let daypart):
            return daypart.label(dayText: dayText)
        case .explicitTime:
            return "between \(clock(startMinutes, calendar: calendar)) and \(clock(endMinutes, calendar: calendar)) \(dayText)"
        case .remainderOfDay:
            return dayText == "today" ? "for the rest of today" : dayText
        }
    }

    /// "2 hr", the spoken length of the free block.
    var freeText: String { TaskTimeFormatting.durationText(minutes: freeMinutes) }

    private func clock(_ minutes: Int, calendar: Calendar) -> String {
        TaskTimeFormatting.displayTime(SchedulerLogic.referenceDate(minutes: minutes, on: day, calendar: calendar))
    }
}

/// Reads a free-time question with the same rule-based parser the planning
/// intents use, so "two hours", "tonight", "tomorrow morning", and "at 3 PM"
/// mean the same thing everywhere. Nothing is inferred from the words left
/// over; they are the question itself.
nonisolated enum FreeTimeRequestParser {
    static let step = SchedulerLogic.stepMinutes

    static func window(
        from text: String?,
        now: Date,
        preferences: PlanningPreferences,
        calendar: Calendar = .current
    ) -> FreeTimeWindow {
        let today = calendar.startOfDay(for: now)
        let nowMinutes = SchedulerLogic.minutesSinceMidnight(now, calendar: calendar)
        let parsed = text.map { NaturalLanguagePlanParser.parse($0, now: now, calendar: calendar) }
            ?? PlanUtteranceInterpretation()
        let day = parsed.day ?? today
        let isToday = calendar.isDate(day, inSameDayAs: now)
        let availabilityStart = PlanningPreferences.minutes(from: preferences.workStart)
        let availabilityEnd = PlanningPreferences.minutes(from: preferences.workEnd)
        let dayEnd = 24 * 60

        var start: Int
        var end: Int
        let source: FreeTimeWindow.Source
        var isPast = false

        if let spoken = parsed.startMinutes {
            // "45 minutes at 3 PM": the block starts there and runs for the
            // stated length, else to the end of availability (at least an hour).
            start = spoken
            end = min(dayEnd, parsed.durationMinutes.map { spoken + $0 } ?? max(availabilityEnd, spoken + 60))
            source = .explicitTime
            if isToday, end <= nowMinutes { isPast = true }
        } else if let daypart = daypart(from: parsed.vagueTime) {
            start = daypart.bounds.start
            end = daypart.bounds.end
            source = .daypart(daypart)
            if isToday {
                if nowMinutes >= end {
                    isPast = true
                } else if nowMinutes > start {
                    start = SchedulerLogic.roundUp(nowMinutes, to: step)
                }
            }
        } else {
            // Nothing said about when: the rest of today's availability, or
            // the whole availability window on another day.
            start = isToday ? SchedulerLogic.roundUp(nowMinutes, to: step) : availabilityStart
            end = availabilityEnd > start ? availabilityEnd : dayEnd
            source = .remainderOfDay
        }

        let length = max(0, end - start)
        let free = parsed.durationMinutes.map { min($0, length) } ?? length
        return FreeTimeWindow(
            day: day,
            startMinutes: start,
            endMinutes: end,
            freeMinutes: free,
            source: source,
            isPast: isPast
        )
    }

    /// The parser reports dayparts as the spoken phrase ("tonight", "in the
    /// morning", "this evening"); this maps them back to a kind.
    static func daypart(from vagueTime: String?) -> FreeTimeWindow.Daypart? {
        guard let phrase = vagueTime?.lowercased() else { return nil }
        if phrase.contains("morning") { return .morning }
        if phrase.contains("afternoon") { return .afternoon }
        if phrase.contains("evening") || phrase.contains("night") { return .evening }
        return nil
    }
}
