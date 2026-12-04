import AppIntents
import Foundation

/// Errors the outcome intent reads aloud. Only
/// `CustomLocalizedStringResourceConvertible` errors surface a message.
nonisolated enum OutcomeIntentError: Error, CustomLocalizedStringResourceConvertible, Equatable {
    case missingActivity
    case missingResult
    case missingMinutes
    case missingStartTime
    case noPlanChosen
    case noMatchingPlan(String)
    case invalidDuration
    case invalid(String)
    case partialFailure(title: String, message: String)
    case backend(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .missingActivity:
            return "Tell me which plan or activity you want to log."
        case .missingResult:
            return "Tell me whether you finished it."
        case .missingMinutes:
            return "Tell me how many minutes it took."
        case .missingStartTime:
            return "Tell me what time you started."
        case .noPlanChosen:
            return "Tell me which plan you meant."
        case .noMatchingPlan(let activity):
            return "I couldn't find a plan called “\(activity)”. I can only mark an existing plan as not completed, so check its title in HabitTrace and try again."
        case .invalidDuration:
            return "Activities must be between 1 minute and 12 hours long."
        case .invalid(let message):
            return "\(message)"
        case .partialFailure(let title, let message):
            return "I added “\(title)” to your plans but couldn't record the outcome: \(message) Open it in HabitTrace to log the outcome, or ask me again and I'll find it."
        case .backend(let message):
            return "HabitTrace couldn't save the outcome. \(message)"
        }
    }
}

/// The answer to "Did you finish it?". Raw values are a stored contract for
/// Shortcuts; add cases, never rename them.
nonisolated enum OutcomeResultOption: String, AppEnum {
    case completed
    case notCompleted = "not_completed"
    case notStarted = "not_started"

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Result")

    static let caseDisplayRepresentations: [OutcomeResultOption: DisplayRepresentation] = [
        .completed: "Completed",
        .notCompleted: "Not completed",
        .notStarted: "Didn't start",
    ]
}

/// The questions an outcome run may need to ask, and the read-back it
/// always performs before writing. The intent answers them through Siri or
/// Shortcuts; tests answer them from a script. `confirm` throws to cancel.
@MainActor
struct OutcomeConversation {
    var askReport: @MainActor (String) async throws -> String
    var askResult: @MainActor (String) async throws -> OutcomeResultOption?
    var askMinutes: @MainActor (String) async throws -> Int?
    var askStartTime: @MainActor (String) async throws -> Date?
    var choosePlan: @MainActor (String, [HabitTraceTask]) async throws -> HabitTraceTask?
    var confirm: @MainActor (String) async throws -> Void
}

/// Values supplied as structured Shortcuts parameters. They win over the
/// sentence, as in Add a Plan.
nonisolated struct OutcomeLogPresets: Equatable, Sendable {
    var planID: String?
    var result: OutcomeResultOption?
    var minutes: Int?
    var startTime: Date?

    init(planID: String? = nil, result: OutcomeResultOption? = nil, minutes: Int? = nil, startTime: Date? = nil) {
        self.planID = planID
        self.result = result
        self.minutes = minutes
        self.startTime = startTime
    }
}

/// What a completed run did.
struct OutcomeLogResult: Equatable {
    enum Kind: Equatable {
        /// A new outcome for an existing plan.
        case recorded
        /// A previous outcome was revised.
        case corrected
        /// The plan already had this outcome; nothing was written.
        case unchanged
        /// A plan was created for an unplanned activity and logged.
        case createdAndRecorded
    }

    let task: HabitTraceTask
    let execution: HabitTraceExecution?
    let kind: Kind
    let spokenText: String
}

/// Turns one spoken report into a saved outcome.
///
/// Order: parse, ask for a missing activity, load the user's plans, match
/// (asking when several fit), ask whether it was finished when the sentence
/// did not say, read the interpretation back, and only then write. A
/// repeat of an outcome that is already recorded writes nothing.
@MainActor
enum OutcomeLogFlow {
    static func run(
        report text: String,
        presets: OutcomeLogPresets = OutcomeLogPresets(),
        now: Date,
        calendar: Calendar = .current,
        conversation: OutcomeConversation,
        service: OutcomeLogService
    ) async throws -> OutcomeLogResult {
        var report = OutcomeReportParser.parse(text, now: now, calendar: calendar)
        apply(presets, to: &report, now: now, calendar: calendar)

        if report.activityLooksUnreliable, presets.planID == nil {
            let prompt = report.recognizedAnyCue
                ? "I have the details. Which plan or activity was that?"
                : "What did you get done?"
            let answer = try await conversation.askReport(prompt)
            report = merge(report, with: OutcomeReportParser.parse(answer, now: now, calendar: calendar))
            apply(presets, to: &report, now: now, calendar: calendar)
            guard !report.activityLooksUnreliable else { throw OutcomeIntentError.missingActivity }
        }

        let context = try await service.loadContext()
        let today = calendar.startOfDay(for: now)

        // MARK: Match

        var matched: HabitTraceTask?
        if let planID = presets.planID {
            guard let task = context.tasks.first(where: { $0.id == planID }) else {
                throw OutcomeIntentError.noMatchingPlan(report.activity)
            }
            matched = task
        } else {
            switch OutcomeTaskMatcher.match(activity: report.activity, in: context.tasks, day: report.day, now: now, calendar: calendar) {
            case .single(let task):
                matched = task
            case .ambiguous(let tasks):
                let prompt = "Which plan do you mean by “\(report.activity)”?"
                guard let chosen = try await conversation.choosePlan(prompt, tasks) else {
                    throw OutcomeIntentError.noPlanChosen
                }
                matched = chosen
            case .none:
                matched = nil
            }
        }

        // MARK: Result

        let subject = matched?.title ?? report.activity
        if report.result == nil {
            guard let answer = try await conversation.askResult("Did you finish “\(subject)”?") else {
                throw OutcomeIntentError.missingResult
            }
            apply(answer, to: &report)
        }
        guard let result = report.result else { throw OutcomeIntentError.missingResult }
        // "Couldn't start" with time spent is a stopped attempt, not a skip.
        if report.didNotStart, (report.minutes ?? 0) > 0 {
            report.didNotStart = false
        }

        // MARK: Existing plan

        if let task = matched {
            var draft = OutcomeLogDraft(
                target: .existing(task),
                result: result,
                didNotStart: report.didNotStart,
                minutes: report.minutes,
                day: report.day ?? today,
                startMinutes: report.startMinutes,
                endMinutes: report.endMinutes,
                reason: report.reason,
                activeExecution: context.activeExecutions[task.id]
            )
            if task.taskStatus == "success" || task.taskStatus == "failed" {
                draft.existingExecution = try await service.latestFinishedExecution(taskID: task.id)
            }
            if draft.repeatsExistingOutcome(), let existing = draft.existingExecution {
                return OutcomeLogResult(task: task, execution: existing, kind: .unchanged, spokenText: draft.unchangedText())
            }

            let request = try buildRequest(draft, now: now, calendar: calendar)
            // A cancel throws here and nothing is written.
            try await conversation.confirm(draft.confirmationText(now: now, calendar: calendar))

            let execution = try await service.record(request, for: draft)
            return OutcomeLogResult(
                task: task,
                execution: execution,
                kind: draft.existingExecution == nil ? .recorded : .corrected,
                spokenText: draft.successText(execution: execution)
            )
        }

        // MARK: Unplanned activity

        guard result == .completed, !report.didNotStart else {
            throw OutcomeIntentError.noMatchingPlan(report.activity)
        }

        var minutes = report.minutes
        if minutes == nil {
            minutes = try await conversation.askMinutes("I couldn't find a plan called “\(report.activity)”. How many minutes did it take?")
            guard minutes != nil else { throw OutcomeIntentError.missingMinutes }
        }
        guard let minutes, (1...720).contains(minutes) else { throw OutcomeIntentError.invalidDuration }

        var day = report.day ?? today
        var startMinutes = report.startMinutes
        if startMinutes == nil, let end = report.endMinutes {
            startMinutes = end - minutes
            if startMinutes! < 0 {
                // Finished after midnight: the activity started the day before.
                startMinutes! += 24 * 60
                day = calendar.date(byAdding: .day, value: -1, to: day) ?? day
            }
        }
        if startMinutes == nil {
            guard let answer = try await conversation.askStartTime("What time did you start “\(report.activity)”?") else {
                throw OutcomeIntentError.missingStartTime
            }
            let components = calendar.dateComponents([.hour, .minute], from: answer)
            startMinutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            // The answer's day wins unless the sentence already named one.
            if report.day == nil {
                day = calendar.startOfDay(for: answer)
            }
        }
        guard let startMinutes else { throw OutcomeIntentError.missingStartTime }

        // Past-tense words ("worked out") are tried in stemmed form too.
        let inferred = NaturalLanguagePlanParser.inferCategory(from: report.activity)
            ?? NaturalLanguagePlanParser.inferCategory(from: OutcomeTaskMatcher.tokens(report.activity).joined(separator: " "))
        let activity = OutcomeLogDraft.NewActivity(
            title: report.activity,
            category: inferred ?? .other,
            categoryInferred: true,
            day: day,
            startMinutes: startMinutes,
            minutes: minutes
        )
        let draft = OutcomeLogDraft(
            target: .new(activity),
            result: .completed,
            minutes: minutes,
            day: day,
            startMinutes: startMinutes,
            endMinutes: startMinutes + minutes,
            reason: nil
        )
        let request = try buildRequest(draft, now: now, calendar: calendar)
        try await conversation.confirm(draft.confirmationText(now: now, calendar: calendar))

        let dayKey = TaskTimeFormatting.isoDate(from: day)
        let sameDay = context.tasks.filter { $0.plannedDate == dayKey }.count
        let created = try await service.createAndLog(activity, request: request, sameDayPlanCount: sameDay, calendar: calendar)
        return OutcomeLogResult(
            task: created.task,
            execution: created.execution,
            kind: .createdAndRecorded,
            spokenText: draft.successText(execution: created.execution)
        )
    }

    // MARK: - Helpers

    private static func buildRequest(_ draft: OutcomeLogDraft, now: Date, calendar: Calendar) throws -> ExecutionOutcomeRequest {
        do {
            return try OutcomeLogRequestBuilder.build(draft, now: now, calendar: calendar)
        } catch let error as OutcomeValidationError {
            throw OutcomeIntentError.invalid(ErrorPresentation.message(for: error))
        }
    }

    static func apply(_ answer: OutcomeResultOption, to report: inout OutcomeReport) {
        switch answer {
        case .completed:
            report.result = .completed
            report.didNotStart = false
        case .notCompleted:
            report.result = .notCompleted
            report.didNotStart = false
        case .notStarted:
            report.result = .notCompleted
            report.didNotStart = true
        }
        report.resultSource = .stated
    }

    private static func apply(_ presets: OutcomeLogPresets, to report: inout OutcomeReport, now: Date, calendar: Calendar) {
        if let result = presets.result {
            apply(result, to: &report)
        }
        if let minutes = presets.minutes {
            report.minutes = minutes
        }
        if let start = presets.startTime {
            let components = calendar.dateComponents([.hour, .minute], from: start)
            report.startMinutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            report.day = calendar.startOfDay(for: start)
        }
    }

    /// A follow-up answer names the activity; details already heard survive.
    private static func merge(_ first: OutcomeReport, with second: OutcomeReport) -> OutcomeReport {
        var merged = first
        merged.activity = second.activity
        if merged.result == nil, let result = second.result {
            merged.result = result
            merged.resultSource = second.resultSource
            merged.didNotStart = second.didNotStart
        }
        merged.minutes = merged.minutes ?? second.minutes
        merged.day = merged.day ?? second.day
        merged.startMinutes = merged.startMinutes ?? second.startMinutes
        merged.endMinutes = merged.endMinutes ?? second.endMinutes
        merged.reason = merged.reason ?? second.reason
        return merged
    }
}
