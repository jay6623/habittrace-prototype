import Foundation

/// Runs one discovery pass for the signed-in user: two read-only requests
/// (`GET /tasks`, `GET /executions`), the deterministic engine, and a merge
/// into that user's on-device store. Nothing is written to the backend.
@MainActor
final class RoutineDiscoveryService {
    struct Result: Equatable {
        var discoveries: [RoutineDiscovery]
        var added: Int
        var updated: Int
        var tasksScanned: Int
        var executionsScanned: Int
    }

    typealias TokenProvider = @Sendable () async throws -> String
    typealias UserIDProvider = @Sendable () async -> String?

    /// Discovery on screen appearance is skipped when the last run is newer
    /// than this, so browsing Settings does not spam the backend.
    static let refreshInterval: TimeInterval = 6 * 60 * 60

    private let apiClient: APIClient
    private let store: SmartRoutineStore
    private let tokenProvider: TokenProvider
    private let userIDProvider: UserIDProvider
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    private let settings: RoutineDiscoverySettings

    nonisolated init(
        apiClient: APIClient,
        store: SmartRoutineStore,
        tokenProvider: @escaping TokenProvider = PlanIntentAuth.accessToken,
        userIDProvider: @escaping UserIDProvider = PlanIntentAuth.currentUserID,
        now: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .current,
        settings: RoutineDiscoverySettings = .default
    ) {
        self.apiClient = apiClient
        self.store = store
        self.tokenProvider = tokenProvider
        self.userIDProvider = userIDProvider
        self.now = now
        self.calendar = calendar
        self.settings = settings
    }

    /// True when a run on appearance is due.
    func isDue() -> Bool {
        guard let last = store.lastDiscoveryAt else { return true }
        return now().timeIntervalSince(last) > Self.refreshInterval
    }

    /// Throws `PlanIntentError.signedOut` with no request when there is no
    /// session, and `OutcomeIntentError.backend` when a read fails.
    func run() async throws -> Result {
        guard let userID = await userIDProvider() else {
            store.switchUser(nil)
            throw PlanIntentError.signedOut
        }
        if store.userID != userID {
            store.switchUser(userID)
        }
        let token = try await tokenProvider()

        let tasks: [HabitTraceTask]
        let executions: [HabitTraceExecution]
        do {
            tasks = try await apiClient.fetchTasks(accessToken: token)
            executions = try await apiClient.fetchExecutions(accessToken: token)
        } catch {
            throw OutcomeIntentError.backend(ErrorPresentation.message(for: error))
        }

        let discoveries = RoutineDiscoveryEngine.discover(
            tasks: tasks.map(DiscoveryTaskRecord.init(task:)),
            executions: executions.map(DiscoveryExecutionRecord.init(execution:)),
            now: now(),
            calendar: calendar,
            settings: settings
        )
        let merged = store.applyDiscoveries(discoveries, now: now())
        return Result(
            discoveries: discoveries,
            added: merged.added,
            updated: merged.updated,
            tasksScanned: tasks.count,
            executionsScanned: executions.count
        )
    }
}
