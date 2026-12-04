import AppIntents
import Foundation

/// "What should I work on?": a read-only recommendation over the user's
/// own pending plans.
///
/// The optional `request` carries the free block ("two hours tonight",
/// "45 minutes at 3 PM"); without it the answer covers the rest of today's
/// availability. Availability and conflicts are deterministic; the AI V2
/// outlook from the backend adds experimental probabilities when it is
/// available. The intent never modifies a plan, so no confirmation is
/// requested. To act on a suggestion the user uses Add a Plan, Plan with
/// HabitTrace, or the app.
struct WhatToWorkOnIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "What Should I Work On"
    nonisolated static let description = IntentDescription(
        "Suggests which of your pending HabitTrace plans to work on in a free block of time, such as “I have two hours free tonight”. Read-only: it never changes your plans.",
        categoryName: "Plans",
        searchKeywords: ["recommend", "suggest", "free time", "what next", "work on"]
    )
    nonisolated static let supportedModes: IntentModes = .background

    @Parameter(
        title: "Free time",
        description: "When you are free and for how long, for example “two hours tonight” or “45 minutes at 3 PM”. Leave empty for the rest of today.",
        requestValueDialog: "When are you free, and for how long?"
    )
    var request: String?

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Suggest what to work on \(\.$request)")
    }

    @Dependency
    private var taskService: TaskService

    @MainActor
    func perform() async throws -> some ReturnsValue<[PlanEntity]> & ProvidesDialog {
        let trimmed = request?.trimmingCharacters(in: .whitespacesAndNewlines)
        let service = WorkRecommendationService(taskService: taskService, apiClient: taskService.apiClient)
        let result = try await service.recommend(request: trimmed?.isEmpty == false ? trimmed : nil)
        return .result(
            value: result.orderedTasks.map(PlanEntity.init(task:)),
            dialog: IntentDialog("\(result.recommendation.dialog)")
        )
    }
}
