import Foundation

/// The outcome intent's only path to the backend. Reads go through
/// `APIClient` and `TaskService`; writes go through the same `TaskService`
/// methods the outcome sheet uses, so the shared task array and the active
/// execution map stay consistent with what the app shows.
@MainActor
final class OutcomeLogService {
    typealias TokenProvider = @Sendable () async throws -> String

    /// Everything the flow needs before it can match and decide.
    struct Context: Equatable {
        var tasks: [HabitTraceTask]
        var activeExecutions: [String: HabitTraceExecution]
    }

    private let taskService: TaskService
    private let tokenProvider: TokenProvider
    private let timeZoneName: String

    nonisolated init(
        taskService: TaskService,
        tokenProvider: @escaping TokenProvider = PlanIntentAuth.accessToken,
        timeZoneName: String = TimeZone.current.identifier
    ) {
        self.taskService = taskService
        self.tokenProvider = tokenProvider
        self.timeZoneName = timeZoneName
    }

    /// All of the user's plans plus their running timers. Throws
    /// `PlanIntentError.signedOut` before any request when there is no session.
    func loadContext() async throws -> Context {
        let token = try await tokenProvider()
        do {
            let tasks = try await taskService.apiClient.fetchTasks(accessToken: token)
            let active = try await taskService.fetchActiveExecutions(accessToken: token)
            let map = Dictionary(active.map { ($0.taskId, $0) }, uniquingKeysWith: { first, _ in first })
            return Context(tasks: tasks, activeExecutions: map)
        } catch {
            throw OutcomeIntentError.backend(ErrorPresentation.message(for: error))
        }
    }

    /// The newest finished outcome for a plan, if it was logged before.
    func latestFinishedExecution(taskID: String) async throws -> HabitTraceExecution? {
        let token = try await tokenProvider()
        do {
            return try await taskService.latestFinishedExecution(accessToken: token, taskID: taskID)
        } catch {
            throw OutcomeIntentError.backend(ErrorPresentation.message(for: error))
        }
    }

    /// Writes one outcome for an existing plan: completes its running
    /// timer, revises its previous outcome, or logs a new one keyed by the
    /// task id so a retried intent cannot create a second record.
    func record(_ request: ExecutionOutcomeRequest, for draft: OutcomeLogDraft) async throws -> HabitTraceExecution {
        guard let task = draft.task else {
            preconditionFailure("record(_:for:) needs an existing plan; use createAndLog for new activities")
        }
        let token = try await tokenProvider()
        do {
            if let active = draft.activeExecution {
                return try await taskService.completeExecution(accessToken: token, executionId: active.id, outcome: request)
            }
            if let existing = draft.existingExecution {
                return try await taskService.reviseExecution(accessToken: token, executionId: existing.id, outcome: request)
            }
            return try await taskService.logExecution(
                accessToken: token,
                taskId: task.id,
                outcome: request,
                idempotencyKey: OutcomeRequestBuilder.idempotencyKey(for: task.id)
            )
        } catch {
            throw OutcomeIntentError.backend(ErrorPresentation.message(for: error))
        }
    }

    /// Creates the plan for an unplanned activity, then logs its outcome.
    /// If the second write fails the first is reported, not hidden: the
    /// plan now exists and can be logged from the app or by asking again.
    func createAndLog(
        _ activity: OutcomeLogDraft.NewActivity,
        request: ExecutionOutcomeRequest,
        sameDayPlanCount: Int,
        calendar: Calendar = .current
    ) async throws -> (task: HabitTraceTask, execution: HabitTraceExecution) {
        let token = try await tokenProvider()
        let start = calendar.date(byAdding: .minute, value: activity.startMinutes, to: activity.day) ?? activity.day

        let task: HabitTraceTask
        do {
            task = try await taskService.addTask(
                accessToken: token,
                title: activity.title,
                notes: nil,
                taskCategory: activity.category.rawValue,
                plannedStartTime: TaskTimeFormatting.storedTime(from: start),
                plannedDate: TaskTimeFormatting.isoDate(from: activity.day),
                plannedDurationMin: activity.minutes,
                importance: 3,
                energyLevel: 3,
                focusLevel: 3,
                totalTasksToday: max(1, sameDayPlanCount + 1)
            )
        } catch {
            throw OutcomeIntentError.backend(ErrorPresentation.message(for: error))
        }

        do {
            let execution = try await taskService.logExecution(
                accessToken: token,
                taskId: task.id,
                outcome: request,
                idempotencyKey: OutcomeRequestBuilder.idempotencyKey(for: task.id)
            )
            return (task, execution)
        } catch {
            throw OutcomeIntentError.partialFailure(title: task.title, message: ErrorPresentation.message(for: error))
        }
    }
}
