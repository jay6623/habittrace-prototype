import Foundation

/// A fully resolved outcome, ready to be read back and then written. Built
/// by `OutcomeLogFlow` from the parsed report, the matched plan, and the
/// user's answers; turned into a backend request by
/// `OutcomeLogRequestBuilder`.
struct OutcomeLogDraft: Equatable {
    /// An activity that has no plan yet: created on its day with the
    /// reported start and length, then logged as completed.
    struct NewActivity: Equatable {
        var title: String
        var category: TaskCategory
        var categoryInferred: Bool
        /// Start of the day the activity happened.
        var day: Date
        /// Minutes since midnight when it started.
        var startMinutes: Int
        /// How long it took; also the plan's duration.
        var minutes: Int
    }

    enum Target: Equatable {
        case existing(HabitTraceTask)
        case new(NewActivity)
    }

    var target: Target
    var result: OutcomeReport.Result
    var didNotStart = false
    var minutes: Int?
    /// Start of the day the actual times belong to.
    var day: Date
    var startMinutes: Int?
    var endMinutes: Int?
    var reason: FailureReason?
    /// The plan's running timer, if any; its completion replaces a new log.
    var activeExecution: HabitTraceExecution?
    /// The plan's latest finished outcome, when it was logged before; the
    /// write becomes a revision.
    var existingExecution: HabitTraceExecution?

    var task: HabitTraceTask? {
        if case .existing(let task) = target { return task }
        return nil
    }

    var title: String {
        switch target {
        case .existing(let task): task.title
        case .new(let activity): activity.title
        }
    }

    var outcomeStatus: OutcomeStatus {
        if didNotStart { return .notStarted }
        switch result {
        case .completed: return .completed
        case .notCompleted: return .abandoned
        case .partial: return .partial
        }
    }

    var completionRatio: Double {
        switch result {
        case .completed: 1
        case .notCompleted: 0
        case .partial(let percent): Double(percent) / 100
        }
    }

    func actualStart(calendar: Calendar = .current) -> Date? {
        startMinutes.flatMap { calendar.date(byAdding: .minute, value: $0, to: day) }
    }

    func actualEnd(calendar: Calendar = .current) -> Date? {
        endMinutes.flatMap { calendar.date(byAdding: .minute, value: $0, to: day) }
    }

    /// True when the report adds nothing to what is already recorded, so
    /// writing again would only duplicate it.
    func repeatsExistingOutcome() -> Bool {
        guard let existing = existingExecution, existing.outcomeStatus == outcomeStatus else { return false }
        if case .partial = result, let ratio = existing.completionRatio, abs(ratio - completionRatio) > 0.001 {
            return false
        }
        if let minutes, minutes != existing.activeMinutes { return false }
        if startMinutes != nil || endMinutes != nil { return false }
        if let reason, reason != existing.failureReasonCode { return false }
        return true
    }

    // MARK: - Spoken text

    /// "I found “Operating systems reading” planned today at 9:00 AM. Mark
    /// it completed with 45 minutes of work?"
    func confirmationText(now: Date, calendar: Calendar = .current) -> String {
        switch target {
        case .existing(let task):
            var sentence: String
            if let existing = existingExecution, let previous = existing.outcomeStatus {
                sentence = "“\(task.title)” is already marked \(Self.describe(previous, ratio: existing.completionRatio)). Change it to \(outcomeClause(calendar: calendar))?"
            } else {
                sentence = "I found “\(task.title)”\(Self.plannedText(for: task, now: now, calendar: calendar)). Mark it \(outcomeClause(calendar: calendar))?"
            }
            if !calendar.isDate(day, inSameDayAs: now), startMinutes != nil || endMinutes != nil {
                sentence += " That was \(Self.dayText(day, now: now, calendar: calendar))."
            }
            return sentence

        case .new(let activity):
            let start = calendar.date(byAdding: .minute, value: activity.startMinutes, to: activity.day) ?? activity.day
            var sentence = "I couldn't find a plan called “\(activity.title)”. Add it \(Self.dayText(activity.day, now: now, calendar: calendar)) at \(TaskTimeFormatting.displayTime(start)) for \(TaskTimeFormatting.durationText(minutes: activity.minutes))"
            if activity.category != .other || !activity.categoryInferred {
                sentence += " under \(PlanRequest.displayName(for: activity.category))"
            }
            sentence += " and mark it completed?"
            if activity.categoryInferred, activity.category != .other {
                sentence += " I guessed the category."
            }
            return sentence
        }
    }

    /// "completed with 45 minutes of work, finished at 4:00 PM"
    func outcomeClause(calendar: Calendar = .current) -> String {
        var parts: [String]
        if didNotStart {
            parts = ["not started"]
        } else {
            switch result {
            case .completed: parts = ["completed"]
            case .notCompleted: parts = ["not completed"]
            case .partial(let percent): parts = ["\(percent) percent done"]
            }
            if let minutes {
                parts[0] += " with \(TaskTimeFormatting.durationText(minutes: minutes)) of work"
            }
            switch (actualStart(calendar: calendar), actualEnd(calendar: calendar)) {
            case let (start?, end?):
                parts.append("from \(TaskTimeFormatting.displayTime(start)) to \(TaskTimeFormatting.displayTime(end))")
            case let (start?, nil):
                parts.append("started at \(TaskTimeFormatting.displayTime(start))")
            case let (nil, end?):
                parts.append("finished at \(TaskTimeFormatting.displayTime(end))")
            case (nil, nil):
                break
            }
        }
        if let reason, result != .completed {
            parts.append("reason: \(reason.label.lowercased())")
        }
        return parts.joined(separator: ", ")
    }

    /// What Siri says after the server confirms the write.
    func successText(execution: HabitTraceExecution) -> String {
        let recorded = Self.describe(execution.outcomeStatus ?? outcomeStatus, ratio: execution.completionRatio)
        var sentence: String
        switch target {
        case .existing(let task):
            sentence = existingExecution == nil
                ? "Marked “\(task.title)” \(recorded)."
                : "Changed “\(task.title)” to \(recorded)."
        case .new(let activity):
            sentence = "Added “\(activity.title)” and marked it \(recorded)."
        }
        if let minutes = execution.activeMinutes, minutes > 0 {
            sentence += " \(TaskTimeFormatting.durationText(minutes: minutes)) recorded."
        }
        return sentence
    }

    func unchangedText() -> String {
        guard let existing = existingExecution, let previous = existing.outcomeStatus else {
            return "“\(title)” is already logged, so I left it as is."
        }
        return "“\(title)” is already marked \(Self.describe(previous, ratio: existing.completionRatio)), so I left it as is."
    }

    static func describe(_ status: OutcomeStatus, ratio: Double?) -> String {
        switch status {
        case .completed: "completed"
        case .abandoned: "not completed"
        case .notStarted: "not started"
        case .partial: ratio.map { "\(Int(($0 * 100).rounded())) percent done" } ?? "partially done"
        }
    }

    static func plannedText(for task: HabitTraceTask, now: Date, calendar: Calendar) -> String {
        var parts: [String] = []
        if let dateText = task.plannedDate, let day = TaskTimeFormatting.date(fromISODate: dateText) {
            parts.append(dayText(day, now: now, calendar: calendar))
        }
        if let time = task.plannedStartTime {
            parts.append("at \(TaskTimeFormatting.displayTime(time))")
        }
        return parts.isEmpty ? "" : " planned " + parts.joined(separator: " ")
    }

    static func dayText(_ day: Date, now: Date, calendar: Calendar) -> String {
        let today = calendar.startOfDay(for: now)
        if calendar.isDate(day, inSameDayAs: today) { return "today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), calendar.isDate(day, inSameDayAs: yesterday) {
            return "yesterday"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today), calendar.isDate(day, inSameDayAs: tomorrow) {
            return "tomorrow"
        }
        return "on " + day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}

/// Turns a draft into the backend body, applying the same rules as the
/// outcome sheet (`OutcomeRequestBuilder`) so invalid outcomes never reach
/// the network. Nothing is guessed: unknown times stay unknown.
enum OutcomeLogRequestBuilder {
    static func build(_ draft: OutcomeLogDraft, now: Date, calendar: Calendar = .current) throws -> ExecutionOutcomeRequest {
        if draft.didNotStart {
            if draft.activeExecution != nil {
                throw OutcomeValidationError.notStartedWhileActive
            }
            return ExecutionOutcomeRequest(
                taskStatus: OutcomeStatus.notStarted.taskStatus,
                outcomeStatus: .notStarted,
                completionRatio: 0,
                interruptionCount: 0,
                stoppedEarly: false,
                failureReason: draft.reason
            )
        }

        if let minutes = draft.minutes, !OutcomeRequestBuilder.minutesSpentRange.contains(minutes) {
            throw OutcomeValidationError.invalidMinutesSpent
        }
        if case .partial(let percent) = draft.result, !OutcomeRequestBuilder.progressRange.contains(percent) {
            throw OutcomeValidationError.invalidProgress
        }

        let start = draft.actualStart(calendar: calendar)
        let end = draft.actualEnd(calendar: calendar)
        for (value, label) in [(start, "start"), (end, "finish")] {
            if let value, value.timeIntervalSince(now) > OutcomeRequestBuilder.futureTolerance {
                throw OutcomeValidationError.timeInFuture(label)
            }
        }
        if let start, let end {
            if end < start { throw OutcomeValidationError.endBeforeStart }
            if let minutes = draft.minutes, Double(minutes) > end.timeIntervalSince(start) / 60 {
                throw OutcomeValidationError.minutesExceedElapsed
            }
        }
        if let activeStart = draft.activeExecution?.actualStartDate, let end, end < activeStart {
            throw OutcomeValidationError.finishBeforeStart
        }

        let status = draft.outcomeStatus
        let stoppedEarly: Bool
        switch status {
        case .completed, .notStarted: stoppedEarly = false
        case .partial: stoppedEarly = true
        case .abandoned: stoppedEarly = (draft.minutes ?? 0) > 0
        }

        return ExecutionOutcomeRequest(
            taskStatus: status.taskStatus,
            outcomeStatus: status,
            completionRatio: draft.completionRatio,
            interruptionCount: nil,
            stoppedEarly: stoppedEarly,
            failureReason: status == .completed ? nil : draft.reason,
            activeMinutes: draft.minutes,
            actualStartTime: start,
            actualEndTime: end,
            actualEndUnknown: end == nil
        )
    }
}
