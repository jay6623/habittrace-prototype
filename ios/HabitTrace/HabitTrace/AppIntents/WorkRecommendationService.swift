import Foundation

/// Orchestrates one read-only "what should I work on?" answer from
/// existing backend capabilities:
///
/// 1. `GET /tasks` for all of the user's plans, so overdue work and plans
///    that could be started early are candidates alongside the window's
///    day. Availability and conflicts are decided from these on the device.
/// 2. `GET /analytics/personalized-outlook` for the AI V2 scores of the
///    window day's plans. It is optional: any failure or an unavailable
///    outlook falls back to the deterministic ranking and the answer says so.
///
/// No plan is created, moved, or logged, and no AI rows are written. The
/// shared task array is left untouched too, so the app's own screens are
/// not disturbed by a background run.
@MainActor
final class WorkRecommendationService {
    struct Result: Equatable {
        var recommendation: WorkRecommendation
        /// Every task that was considered, for building entities to return.
        var tasks: [HabitTraceTask]

        /// Tasks in the order the recommendation names them.
        var orderedTasks: [HabitTraceTask] {
            recommendation.orderedPlanIDs.compactMap { id in tasks.first { $0.id == id } }
        }
    }

    typealias TokenProvider = @Sendable () async throws -> String
    typealias PreferencesProvider = @Sendable () async -> PlanningPreferences

    private let taskService: TaskService
    private let apiClient: APIClient
    private let tokenProvider: TokenProvider
    private let preferencesProvider: PreferencesProvider
    private let now: @Sendable () -> Date
    private let timeZoneName: String
    private let calendar: Calendar

    nonisolated init(
        taskService: TaskService,
        apiClient: APIClient,
        tokenProvider: @escaping TokenProvider = PlanIntentAuth.accessToken,
        preferencesProvider: @escaping PreferencesProvider = PlanIntentAuth.planningPreferences,
        now: @escaping @Sendable () -> Date = { Date() },
        timeZoneName: String = TimeZone.current.identifier,
        calendar: Calendar = .current
    ) {
        self.taskService = taskService
        self.apiClient = apiClient
        self.tokenProvider = tokenProvider
        self.preferencesProvider = preferencesProvider
        self.now = now
        self.timeZoneName = timeZoneName
        self.calendar = calendar
    }

    /// `request` is the spoken question, or nil for "the rest of today".
    func recommend(request: String?) async throws -> Result {
        let now = now()
        let token = try await tokenProvider()
        let preferences = await preferencesProvider()
        let window = FreeTimeRequestParser.window(from: request, now: now, preferences: preferences, calendar: calendar)

        // A past or unreadable window needs no data; the dialog explains.
        if window.isEmpty {
            let recommendation = WorkRecommender.recommend(window: window, candidates: [], outlook: nil, now: now, calendar: calendar)
            return Result(recommendation: recommendation, tasks: [])
        }

        let dateKey = window.dateKey(calendar: calendar)
        let tasks: [HabitTraceTask]
        do {
            tasks = try await apiClient.fetchTasks(accessToken: token)
        } catch {
            throw PlanIntentError.backend(ErrorPresentation.message(for: error))
        }

        // Best effort: the outlook is guidance, never a dependency.
        let outlook = try? await apiClient.fetchPersonalizedOutlook(
            accessToken: token,
            date: dateKey,
            timezoneName: timeZoneName
        )

        let recommendation = WorkRecommender.recommend(
            window: window,
            candidates: tasks.map(WorkCandidate.init(task:)),
            outlook: outlook,
            now: now,
            calendar: calendar
        )
        return Result(recommendation: recommendation, tasks: tasks)
    }
}
