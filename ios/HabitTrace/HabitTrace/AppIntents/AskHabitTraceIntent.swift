import AppIntents
import Foundation

/// "Ask HabitTrace": one open-ended question to the AI Coach, answered in
/// a sentence or two.
///
/// The whole question travels as a single string, from Siri's prompt or
/// from a Dictate Text action, so nothing about it is parsed on the device.
/// The reply is the Coach's own text, stripped of formatting and shortened
/// for speech; the full text is the intent's result. This milestone is
/// read-only: no task, outcome, or preference is changed from here.
struct AskHabitTraceIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Ask HabitTrace"
    nonisolated static let description = IntentDescription(
        "Asks the HabitTrace AI Coach an open-ended question about your plans, habits, or schedule, such as “I have two hours free tonight. What should I work on?”, and reads back its answer. It never changes your plans.",
        categoryName: "Coach",
        searchKeywords: ["coach", "ask", "question", "advice", "AI"]
    )
    nonisolated static let supportedModes: IntentModes = .background

    @Parameter(
        title: "Question",
        description: "Your question for the Coach, in your own words. Connect the output of Dictate Text here.",
        requestValueDialog: "What would you like to ask HabitTrace?"
    )
    var question: String

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Ask HabitTrace \(\.$question)")
    }

    @MainActor
    func perform() async throws -> some ReturnsValue<String> & ProvidesDialog {
        var asked = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if asked.isEmpty {
            // Shortcuts can pass an empty string; ask instead of failing.
            asked = try await $question.requestValue(IntentDialog("What would you like to ask HabitTrace?"))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let service = CoachQuestionService(apiClient: APIClient())
        let answer = try await service.ask(asked)
        return .result(
            value: answer.fullText,
            dialog: IntentDialog("\(answer.spokenText)")
        )
    }
}
