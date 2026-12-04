import AppIntents
import Foundation

/// "Check Smart Routine": the action a Shortcuts personal automation runs
/// when you leave home.
///
/// It resolves the signed-in user, loads that user's routines from this
/// device, loads today's plans when it can, and asks `RoutineEvaluator`
/// whether a routine's departure window is open. It returns a Boolean the
/// automation can branch on ("If Suggested is true → Open App Starbucks")
/// and a dialog with the suggestion. It never opens another app, never
/// writes a plan or outcome, never reads location, and with no session it
/// answers "no suggestion" without touching any saved routines.
struct CheckSmartRoutineIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Check Smart Routine"
    nonisolated static let description = IntentDescription(
        "Checks whether one of your HabitTrace smart routines is due right now, such as a Starbucks stop before Friday pickleball. Returns Suggested (true or false) and a short message. Use it in a Leave Home automation, then add your own Open App action.",
        categoryName: "Routines",
        searchKeywords: ["routine", "departure", "leave home", "automation", "pickleball", "starbucks"]
    )
    nonisolated static let supportedModes: IntentModes = .background

    /// Spoken when there is no signed-in user.
    nonisolated static let signedOutReason = "Sign in to HabitTrace to check your routines."

    @Parameter(
        title: "Test run",
        description: "When on, the check does not mark the routine as suggested, so you can run it again while testing.",
        default: false
    )
    var isTestRun: Bool

    nonisolated static var parameterSummary: some ParameterSummary {
        Summary("Check smart routine") {
            \.$isTestRun
        }
    }

    @Dependency
    private var taskService: TaskService

    @MainActor
    func perform() async throws -> some ReturnsValue<Bool> & ProvidesDialog {
        // Identity first: routines are stored per user, so no session means
        // no routines, not someone else's.
        let userID = await PlanIntentAuth.currentUserID()
        let plans = userID == nil ? nil : await loadTodaysPlans()

        let evaluation = Self.check(
            userID: userID,
            store: SmartRoutineStore.shared,
            plans: plans,
            now: Date(),
            calendar: .current,
            isTestRun: isTestRun
        )

        switch evaluation {
        case .suggestion(let suggestion):
            return .result(
                value: true,
                dialog: IntentDialog(
                    full: "\(suggestion.message) \(suggestion.reason)",
                    supporting: "\(suggestion.message)"
                )
            )
        case .noMatch(let reason):
            return .result(
                value: false,
                dialog: IntentDialog("No routine suggestion right now. \(reason)")
            )
        }
    }

    /// The whole decision, separated from Siri plumbing so it can be tested:
    /// switch the store to the resolved user (or to nobody), evaluate, and
    /// record the suggestion for automation runs.
    @MainActor
    static func check(
        userID: String?,
        store: SmartRoutineStore,
        plans: [RoutinePlanSnapshot]?,
        now: Date,
        calendar: Calendar,
        isTestRun: Bool
    ) -> RoutineEvaluation {
        guard let userID else {
            store.switchUser(nil)
            return .noMatch(reason: signedOutReason)
        }
        store.switchUser(userID)

        let evaluation = RoutineEvaluator.evaluate(
            routines: store.routines,
            now: now,
            calendar: calendar,
            plans: plans,
            trigger: isTestRun ? .manual : .automation
        )
        if case .suggestion(let suggestion) = evaluation, !isTestRun {
            store.markSuggested(id: suggestion.routineID, occurrenceKey: suggestion.occurrenceKey)
        }
        return evaluation
    }

    /// Best effort: plans add context; their absence must not block the check.
    @MainActor
    private func loadTodaysPlans() async -> [RoutinePlanSnapshot]? {
        let service = PlanIntentService(taskService: taskService)
        guard let tasks = try? await service.todaysPlans() else { return nil }
        return tasks.map(RoutinePlanSnapshot.init(task:))
    }
}
