import Foundation

/// A plan reduced to what routine matching needs.
nonisolated struct RoutinePlanSnapshot: Equatable, Sendable {
    let id: String
    let title: String
    /// "yyyy-MM-dd"
    let dateKey: String
    let startMinutes: Int?
    /// "pending", "success", or "failed".
    let status: String?
}

extension RoutinePlanSnapshot {
    @MainActor
    init(task: HabitTraceTask) {
        id = task.id
        title = task.title
        dateKey = task.plannedDate ?? ""
        startMinutes = task.startMinutes
        status = task.taskStatus
    }
}

/// Where a check came from. Manual checks are for testing and never count
/// as "already suggested"; automation runs do.
nonisolated enum RoutineTrigger: String, Sendable {
    case manual
    case automation
}

nonisolated enum RoutineLinkedPlanState: Equatable, Sendable {
    case notLinked
    case found(title: String, startMinutes: Int?)
    case notFound
    /// Plans could not be loaded (offline, signed out, server error).
    case unavailable
}

nonisolated struct RoutineSuggestion: Equatable, Sendable {
    /// Keeps leave-home suggestions apart from plain time reminders.
    enum Kind: String, Equatable, Sendable {
        /// The user gave a departure time; the message may talk about leaving.
        case departure
        /// Only the activity's usual start is known (learned routines); the
        /// message says so and never assumes the user is going anywhere.
        case activityReminder = "activity_reminder"
    }

    let routineID: UUID
    let routineName: String
    /// "yyyy-MM-dd" of the routine day this suggestion belongs to.
    let occurrenceKey: String
    /// Why the routine matched, in plain words.
    let reason: String
    let actionKind: SmartRoutine.ActionKind
    let appName: String
    let linkedPlan: RoutineLinkedPlanState
    /// True when this occurrence was suggested before (manual checks only).
    let alreadySuggested: Bool
    /// True for routines discovered from history.
    var isLearned = false
    /// "10:00 AM", the activity's usual start.
    var activityTimeText = ""
    var kind: Kind = .departure

    /// Departure suggestions are questions: leaving home is not proof of
    /// where you are going. Activity reminders only state the usual start.
    var message: String {
        switch (kind, actionKind) {
        case (.departure, .openApp):
            return "Heading to \(routineName)? Want to open \(appName) on the way?"
        case (.departure, .reminderOnly):
            return "Heading to \(routineName)? This is your usual time to leave."
        case (.activityReminder, .openApp):
            return "\(routineName) usually starts around \(activityTimeText). Want to open \(appName) first?"
        case (.activityReminder, .reminderOnly):
            return "\(routineName) usually starts around \(activityTimeText)."
        }
    }
}

nonisolated enum RoutineEvaluation: Equatable, Sendable {
    case suggestion(RoutineSuggestion)
    case noMatch(reason: String)

    var suggestion: RoutineSuggestion? {
        if case .suggestion(let value) = self { return value }
        return nil
    }
}

/// Deterministic, on-device routine check. No location, no model, no
/// network: the caller passes the time, the routines, and (when it could
/// load them) today's plans.
///
/// Rules, in order: the routine is enabled; the moment falls inside the
/// departure window of an occurrence on the routine's weekday (today, or
/// yesterday for windows that cross midnight); a linked plan, when plans
/// are available, has not already been logged; and an automation run has
/// not already suggested this occurrence.
nonisolated enum RoutineEvaluator {
    struct Occurrence: Equatable {
        let day: Date
        let windowStart: Date
        let windowEnd: Date
    }

    static func evaluate(
        routines: [SmartRoutine],
        now: Date,
        calendar: Calendar,
        plans: [RoutinePlanSnapshot]?,
        trigger: RoutineTrigger
    ) -> RoutineEvaluation {
        guard !routines.isEmpty else {
            return .noMatch(reason: "No routines are set up yet.")
        }

        var skipped: [String] = []
        for routine in routines {
            guard routine.isEnabled else {
                skipped.append("\(routine.name) is turned off.")
                continue
            }

            guard let occurrence = occurrence(of: routine, containing: now, calendar: calendar) else {
                skipped.append(outsideReason(for: routine, now: now, calendar: calendar))
                continue
            }
            let key = dateKey(occurrence.day, calendar: calendar)

            var linked: RoutineLinkedPlanState = .notLinked
            let linkedTitle = routine.trimmedLinkedPlanTitle
            if !linkedTitle.isEmpty {
                if let plans {
                    let match = plans.first { plan in
                        plan.dateKey == key
                            && OutcomeTaskMatcher.score(activity: linkedTitle, title: plan.title) >= OutcomeTaskMatcher.threshold
                    }
                    if let match {
                        if match.status == "success" || match.status == "failed" {
                            skipped.append("\(routine.name): “\(match.title)” is already logged for \(key).")
                            continue
                        }
                        linked = .found(title: match.title, startMinutes: match.startMinutes)
                    } else {
                        linked = .notFound
                    }
                } else {
                    linked = .unavailable
                }
            }

            let alreadySuggested = routine.lastSuggestedOccurrence == key
            if alreadySuggested, trigger == .automation {
                skipped.append("\(routine.name) was already suggested for \(key).")
                continue
            }

            let activityStart = calendar.date(byAdding: .minute, value: routine.activityMinutes, to: occurrence.day) ?? occurrence.day
            return .suggestion(RoutineSuggestion(
                routineID: routine.id,
                routineName: routine.name,
                occurrenceKey: key,
                reason: reason(for: routine, occurrence: occurrence, linked: linked, alreadySuggested: alreadySuggested, now: now, calendar: calendar),
                actionKind: routine.actionKind,
                appName: routine.appName,
                linkedPlan: linked,
                alreadySuggested: alreadySuggested,
                isLearned: routine.isLearned,
                activityTimeText: timeText(activityStart, calendar: calendar),
                kind: routine.suggestionKind
            ))
        }

        return .noMatch(reason: skipped.joined(separator: " "))
    }

    /// The routine occurrence whose departure window contains `now`, if
    /// any. Yesterday is checked too so a window that crosses midnight
    /// still belongs to the routine's own weekday.
    static func occurrence(of routine: SmartRoutine, containing now: Date, calendar: Calendar) -> Occurrence? {
        let today = calendar.startOfDay(for: now)
        for offset in [0, -1] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  calendar.component(.weekday, from: day) == routine.weekday,
                  let start = calendar.date(byAdding: .minute, value: routine.windowStartMinutes, to: day),
                  let end = calendar.date(byAdding: .minute, value: routine.windowEndMinutes, to: day)
            else { continue }
            if start <= now, now <= end {
                return Occurrence(day: day, windowStart: start, windowEnd: end)
            }
        }
        return nil
    }

    // MARK: - Text

    private static func reason(
        for routine: SmartRoutine,
        occurrence: Occurrence,
        linked: RoutineLinkedPlanState,
        alreadySuggested: Bool,
        now: Date,
        calendar: Calendar
    ) -> String {
        var parts = [
            "It's \(weekdayName(of: now, calendar: calendar)) \(timeText(now, calendar: calendar)), inside the \(routine.name) \(routine.windowLabel) (\(timeText(occurrence.windowStart, calendar: calendar))–\(timeText(occurrence.windowEnd, calendar: calendar)))."
        ]
        if !routine.hasDepartureTime {
            parts.append("No departure time is recorded for this routine; set one in Edit if you want a leave-home suggestion.")
        }
        switch linked {
        case .notLinked:
            break
        case .found(let title, let startMinutes):
            if let startMinutes, let start = calendar.date(byAdding: .minute, value: startMinutes, to: occurrence.day) {
                parts.append("“\(title)” is planned at \(timeText(start, calendar: calendar)).")
            } else {
                parts.append("“\(title)” is on your plans.")
            }
        case .notFound:
            parts.append("No plan named “\(routine.trimmedLinkedPlanTitle)” was found for that day, so this is based on your routine schedule only.")
        case .unavailable:
            parts.append("Your plans couldn't be checked right now, so this is based on your routine schedule only.")
        }
        if alreadySuggested {
            parts.append("This was already suggested earlier for this occurrence.")
        }
        return parts.joined(separator: " ")
    }

    private static func outsideReason(for routine: SmartRoutine, now: Date, calendar: Calendar) -> String {
        let todayWeekday = calendar.component(.weekday, from: now)
        if todayWeekday != routine.weekday {
            return "\(routine.name) is on \(weekdaySymbols(calendar)[routine.weekday - 1]), not \(weekdayName(of: now, calendar: calendar))."
        }
        let day = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .minute, value: routine.windowStartMinutes, to: day) ?? day
        let end = calendar.date(byAdding: .minute, value: routine.windowEndMinutes, to: day) ?? day
        return "\(routine.name)'s \(routine.windowLabel) is \(timeText(start, calendar: calendar))–\(timeText(end, calendar: calendar)); it's \(timeText(now, calendar: calendar))."
    }

    static func dateKey(_ day: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    static func weekdayName(of date: Date, calendar: Calendar) -> String {
        weekdaySymbols(calendar)[calendar.component(.weekday, from: date) - 1]
    }

    /// Full weekday names in the user's language, even for a calendar that
    /// was built without a locale.
    static func weekdaySymbols(_ calendar: Calendar) -> [String] {
        // A calendar built without a locale reports ICU's root locale, whose
        // "full" weekday names are the three-letter forms; prefer the user's.
        let formatter = DateFormatter()
        formatter.calendar = calendar
        if let locale = calendar.locale, !locale.identifier.isEmpty {
            formatter.locale = locale
        } else {
            formatter.locale = .current
        }
        return formatter.weekdaySymbols
    }

    /// Short clock time in the calendar's time zone.
    static func timeText(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = .current
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
