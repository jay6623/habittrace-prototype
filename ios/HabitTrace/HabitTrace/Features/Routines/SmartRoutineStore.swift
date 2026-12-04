import Combine
import Foundation

/// On-device store for smart routines, scoped to the signed-in user.
///
/// There is no backend contract for routine settings, so they live in
/// `UserDefaults` on this iPhone only. Each Supabase user id gets its own
/// key, so one account's routines, learned patterns, dismissals, and
/// "already suggested" markers are never visible to another account on the
/// same device. With no user the store is empty and every write is
/// ignored. The App Intent and the Settings screen share `shared`; both
/// call `switchUser(_:)` before use.
///
/// The pre-isolation key (`smartRoutines.v1`, no user suffix) is neither
/// read nor written: legacy data stays on disk untouched and is not shown
/// under any account.
@MainActor
final class SmartRoutineStore: ObservableObject {
    static let shared = SmartRoutineStore()

    /// Shown wherever routines are listed so the scope is never in doubt.
    static let storageDescription = "Stored on this iPhone only. Routines are not synced to your account or other devices."

    nonisolated static let defaultKey = "smartRoutines.v1"

    /// Everything saved for one user.
    private struct UserRecord: Codable {
        var routines: [SmartRoutine] = []
        var ignoredPatternKeys: [String] = []
        var lastDiscoveryAt: Date?
    }

    @Published private(set) var routines: [SmartRoutine] = []
    /// Learned patterns the user deleted; never re-added by discovery.
    @Published private(set) var ignoredPatternKeys: Set<String> = []
    @Published private(set) var lastDiscoveryAt: Date?
    /// The user whose routines are loaded; nil when signed out.
    @Published private(set) var userID: String?

    private let defaults: UserDefaults
    private let baseKey: String

    init(defaults: UserDefaults = .standard, baseKey: String = SmartRoutineStore.defaultKey, userID: String? = nil) {
        self.defaults = defaults
        self.baseKey = baseKey
        switchUser(userID)
    }

    var isSignedIn: Bool {
        userID != nil
    }

    var learnedRoutines: [SmartRoutine] {
        routines.filter { $0.isLearned && $0.state != .dismissed }
    }

    var dismissedRoutines: [SmartRoutine] {
        routines.filter { $0.state == .dismissed }
    }

    var manualRoutines: [SmartRoutine] {
        routines.filter { !$0.isLearned }
    }

    /// Storage key for one user; nil when there is no user to store for.
    nonisolated static func storageKey(baseKey: String, userID: String?) -> String? {
        guard let userID, !userID.isEmpty else { return nil }
        return "\(baseKey).\(userID)"
    }

    private var storageKey: String? {
        Self.storageKey(baseKey: baseKey, userID: userID)
    }

    /// Drops the previous account's in-memory state and loads the new
    /// account's. Passing nil (signed out) leaves the store empty.
    func switchUser(_ newUserID: String?) {
        let normalized = (newUserID?.isEmpty == false) ? newUserID : nil
        userID = normalized
        routines = []
        ignoredPatternKeys = []
        lastDiscoveryAt = nil
        reload()
    }

    /// Re-reads the current user's saved state, dropping unsaved in-memory
    /// state. No user means nothing.
    func reload() {
        guard let storageKey, let data = defaults.data(forKey: storageKey) else {
            routines = []
            ignoredPatternKeys = []
            lastDiscoveryAt = nil
            return
        }
        let decoder = JSONDecoder()
        if let record = try? decoder.decode(UserRecord.self, from: data) {
            routines = record.routines
            ignoredPatternKeys = Set(record.ignoredPatternKeys)
            lastDiscoveryAt = record.lastDiscoveryAt
        } else if let legacyList = try? decoder.decode([SmartRoutine].self, from: data) {
            // First per-user format: a bare routine array.
            routines = legacyList
            ignoredPatternKeys = []
            lastDiscoveryAt = nil
        } else {
            routines = []
        }
    }

    func routine(id: UUID) -> SmartRoutine? {
        routines.first { $0.id == id }
    }

    // MARK: - Manual editing

    func add(_ routine: SmartRoutine) {
        guard isSignedIn else { return }
        routines.append(routine)
        persist()
    }

    /// Replaces the routine with the same id; adds it when new.
    func update(_ routine: SmartRoutine) {
        guard isSignedIn else { return }
        if let index = routines.firstIndex(where: { $0.id == routine.id }) {
            routines[index] = routine
        } else {
            routines.append(routine)
        }
        persist()
    }

    /// Deletes a routine. A learned pattern is also remembered as ignored so
    /// discovery does not bring it straight back.
    func remove(id: UUID) {
        guard isSignedIn, let index = routines.firstIndex(where: { $0.id == id }) else { return }
        let routine = routines[index]
        if routine.isLearned, let key = routine.patternKey {
            ignoredPatternKeys.insert(key)
        }
        routines.remove(at: index)
        persist()
    }

    /// Turns proactive suggestions on or off. A learned routine that gets
    /// enabled is thereby reviewed and becomes active.
    func setEnabled(_ isEnabled: Bool, id: UUID) {
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].isEnabled = isEnabled
        if isEnabled, routines[index].state != .active {
            routines[index].state = .active
        }
        persist()
    }

    // MARK: - Learned lifecycle

    /// Marks a learned pattern as wrong or unwanted. It stays on record,
    /// disabled, so discovery does not recreate it.
    func dismiss(id: UUID) {
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].state = .dismissed
        routines[index].isEnabled = false
        persist()
    }

    /// Brings a dismissed pattern back for review, still disabled.
    func restore(id: UUID) {
        guard let index = routines.firstIndex(where: { $0.id == id }), routines[index].state == .dismissed else { return }
        routines[index].state = .discovered
        routines[index].isEnabled = false
        persist()
    }

    /// Forgets deleted patterns so discovery may propose them again.
    func clearIgnoredPatterns() {
        guard isSignedIn else { return }
        ignoredPatternKeys = []
        persist()
    }

    /// Merges a discovery run into the user's routines. New patterns are
    /// added as `discovered` with suggestions off; known patterns get fresh
    /// evidence (and, while still unreviewed, a fresh time and name);
    /// dismissed, deleted, and manually created patterns are left alone.
    @discardableResult
    func applyDiscoveries(_ discoveries: [RoutineDiscovery], now: Date) -> (added: Int, updated: Int) {
        guard isSignedIn else { return (0, 0) }
        var added = 0
        var updated = 0
        for discovery in discoveries {
            if ignoredPatternKeys.contains(discovery.patternKey) { continue }
            if let index = routines.firstIndex(where: { $0.patternKey == discovery.patternKey }) {
                guard routines[index].isLearned else { continue }
                if routines[index].state == .dismissed { continue }
                if routines[index].evidence != discovery.evidence {
                    routines[index].evidence = discovery.evidence
                    if routines[index].state == .discovered {
                        routines[index].name = discovery.name
                        routines[index].activityMinutes = discovery.typicalStartMinutes
                        if !routines[index].hasDepartureTime {
                            routines[index].departureMinutes = discovery.typicalStartMinutes
                        }
                        routines[index].linkedPlanTitle = discovery.activityTitle
                    }
                    updated += 1
                }
                continue
            }
            routines.append(SmartRoutine(
                name: discovery.name,
                weekday: discovery.weekday,
                activityMinutes: discovery.typicalStartMinutes,
                // No departure time is inferred: the window simply surrounds
                // the activity's usual start until the user sets one.
                departureMinutes: discovery.typicalStartMinutes,
                hasDepartureTime: false,
                leadMinutes: 30,
                isEnabled: false,
                linkedPlanTitle: discovery.activityTitle,
                actionKind: .reminderOnly,
                appName: "",
                origin: .learned,
                state: .discovered,
                patternKey: discovery.patternKey,
                evidence: discovery.evidence,
                discoveredAt: now
            ))
            added += 1
        }
        lastDiscoveryAt = now
        persist()
        return (added, updated)
    }

    // MARK: - Suggestion markers

    /// Records that a suggestion was shown for one occurrence, so the same
    /// occurrence is not suggested again. Stored with the user's routines,
    /// so it is isolated per account like everything else here.
    func markSuggested(id: UUID, occurrenceKey: String) {
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].lastSuggestedOccurrence = occurrenceKey
        persist()
    }

    /// Forgets the last suggestion so the routine can be tested again today.
    func clearSuggestion(id: UUID) {
        guard let index = routines.firstIndex(where: { $0.id == id }) else { return }
        routines[index].lastSuggestedOccurrence = nil
        persist()
    }

    private func persist() {
        guard let storageKey else { return }
        let record = UserRecord(
            routines: routines,
            ignoredPatternKeys: ignoredPatternKeys.sorted(),
            lastDiscoveryAt: lastDiscoveryAt
        )
        if let data = try? JSONEncoder().encode(record) {
            defaults.set(data, forKey: storageKey)
        }
    }
}
