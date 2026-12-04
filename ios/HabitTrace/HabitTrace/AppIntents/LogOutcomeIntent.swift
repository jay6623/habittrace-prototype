import AppIntents
import Foundation

/// "Log an outcome": one spoken report of what actually happened becomes a
/// saved outcome on the matching plan.
///
/// The whole report arrives in `report`, from Siri's question or from a
/// Dictate Text action. It is parsed into the activity, whether it was
/// finished, time spent, day, actual times, and a reason; the matching plan
/// is found by title on the stated day; anything missing is asked for; the
/// interpretation is read back; and only then is the outcome written
/// through the same `TaskService` path the app's outcome sheet uses. A
/// completed activity with no plan can be added and logged after a
/// separate confirmation. Structured parameters from Shortcuts win over
/// the sentence.
struct LogOutcomeIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Log an Outcome"
    nonisolated static let description = IntentDescription(
        "Records what you actually did on a HabitTrace plan, such as “I finished my Capstone presentation” or “I studied algorithms for 20 minutes but didn't finish”. HabitTrace finds the plan, reads back the outcome, and saves it after you confirm.",
        categoryName: "Plans",
        searchKeywords: ["outcome", "log", "progress", "completed", "finished", "done"]
    )
    nonisolated static let supportedModes: IntentModes = .background

    @Parameter(
        title: "Report",
        description: "What you did, in one sentence. Include how long it took if you know, for example “I completed my operating systems reading in 45 minutes”.",
        requestValueDialog: "What did you get done? You can include how long it took."
    )
    var report: String

    @Parameter(
        title: "Plan",
        description: "Leave empty to find the plan from the report."
    )
    var plan: PlanEntity?

    @Parameter(title: "Result", requestDisambiguationDialog: "Did you finish it?")
    var result: OutcomeResultOption?

    @Parameter(title: "Minutes spent", requestValueDialog: "How many minutes did it take?")
    var minutes: Int?

    @Parameter(title: "Start time", kind: .dateTime, requestValueDialog: "What time did you start?")
    var startTime: Date?

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$report)") {
            \.$plan
            \.$result
            \.$minutes
        }
    }

    @Dependency
    private var taskService: TaskService

    @MainActor
    func perform() async throws -> some ReturnsValue<PlanEntity> & ProvidesDialog {
        let conversation = OutcomeConversation(
            askReport: { prompt in
                try await $report.requestValue(IntentDialog("\(prompt)"))
            },
            askResult: { prompt in
                try await $result.requestDisambiguation(
                    among: OutcomeResultOption.allCases,
                    dialog: IntentDialog("\(prompt)")
                )
            },
            askMinutes: { prompt in
                try await $minutes.requestValue(IntentDialog("\(prompt)"))
            },
            askStartTime: { prompt in
                try await $startTime.requestValue(IntentDialog("\(prompt)"))
            },
            choosePlan: { prompt, tasks in
                let entities = tasks.map(PlanEntity.init(task:))
                let chosen = try await $plan.requestDisambiguation(among: entities, dialog: IntentDialog("\(prompt)"))
                return tasks.first { $0.id == chosen.id }
            },
            confirm: { summary in
                // A cancel throws here and nothing is written.
                try await requestConfirmation(actionName: .log, dialog: IntentDialog("\(summary)"))
            }
        )

        let presets = OutcomeLogPresets(
            planID: plan?.id,
            result: result,
            minutes: minutes,
            startTime: startTime
        )
        let service = OutcomeLogService(taskService: taskService)
        let outcome = try await OutcomeLogFlow.run(
            report: report,
            presets: presets,
            now: Date(),
            conversation: conversation,
            service: service
        )

        // The returned plan carries the status the server just confirmed.
        let task = outcome.execution?.taskStatus.map(outcome.task.replacingStatus) ?? outcome.task
        return .result(
            value: PlanEntity(task: task),
            dialog: IntentDialog("\(outcome.spokenText)")
        )
    }
}
