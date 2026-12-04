import Foundation

/// A plan reduced to what discovery needs; built on the main actor from
/// `HabitTraceTask`.
nonisolated struct DiscoveryTaskRecord: Equatable, Sendable {
    let id: String
    let title: String
    let category: String?
    /// "yyyy-MM-dd"
    let dateKey: String
    let startMinutes: Int?
    /// "pending", "success", or "failed".
    let status: String?
}

/// An execution reduced to what discovery needs.
nonisolated struct DiscoveryExecutionRecord: Equatable, Sendable {
    let taskID: String
    let outcomeStatus: OutcomeStatus?
    let taskStatus: String?
    let actualStart: Date?
}

extension DiscoveryTaskRecord {
    @MainActor
    init(task: HabitTraceTask) {
        id = task.id
        title = task.title
        category = task.taskCategory
        dateKey = task.plannedDate ?? ""
        startMinutes = task.startMinutes
        status = task.taskStatus
    }
}

extension DiscoveryExecutionRecord {
    @MainActor
    init(execution: HabitTraceExecution) {
        taskID = execution.taskId
        outcomeStatus = execution.outcomeStatus
        taskStatus = execution.taskStatus
        actualStart = execution.actualStartDate
    }
}

/// A recurring pattern found in the user's history, ready to become a
/// learned routine. Nothing about departure, places, or other apps is
/// inferred: only the activity, its weekday, and its usual time.
nonisolated struct RoutineDiscovery: Equatable, Sendable {
    /// "Friday Pickleball Open Play"
    let name: String
    /// The most common plan title in the pattern.
    let activityTitle: String
    let category: String?
    let weekday: Int
    let typicalStartMinutes: Int
    /// Stable identity: weekday plus the normalized title key.
    let patternKey: String
    let evidence: RoutineEvidence
}

/// Thresholds for calling something a routine. Deliberately conservative:
/// several independent occurrences on the same weekday at a similar time.
nonisolated struct RoutineDiscoverySettings: Equatable, Sendable {
    var lookbackWeeks = 8
    var minObservations = 3
    var minDistinctDays = 3
    /// Occurrences this far from the typical time still count as the same slot.
    var timeToleranceMinutes = 60
    /// Title similarity at or above this merges two titles into one activity.
    var mergeThreshold = 0.9

    static let `default` = RoutineDiscoverySettings()
}

/// Deterministic, explainable routine discovery over the user's own plans
/// and outcomes. No model, no network, no guesses: every discovery lists
/// the plan ids and dates it was counted from.
///
/// Steps: keep plans inside the lookback window; group them by normalized
/// title (numbers dropped, so "Reading chapter 3" and "Reading chapter 4"
/// are one activity, while "Study algorithms" and "Study history" stay
/// apart); split each group by weekday; keep the largest cluster of start
/// times within the tolerance; require the minimum number of occurrences
/// on distinct days; label the pattern as recorded-completed or planned
/// from the outcomes attached to those plans.
nonisolated enum RoutineDiscoveryEngine {
    static func discover(
        tasks: [DiscoveryTaskRecord],
        executions: [DiscoveryExecutionRecord],
        now: Date,
        calendar: Calendar,
        settings: RoutineDiscoverySettings = .default
    ) -> [RoutineDiscovery] {
        let today = calendar.startOfDay(for: now)
        guard let windowStart = calendar.date(byAdding: .day, value: -7 * settings.lookbackWeeks, to: today) else { return [] }

        // Outcomes per plan: the newest finished execution wins, then task status.
        var outcomeByTask: [String: RoutineObservation.Outcome] = [:]
        var actualStartByTask: [String: Date] = [:]
        for execution in executions where execution.taskStatus != nil {
            if outcomeByTask[execution.taskID] == nil {
                outcomeByTask[execution.taskID] = execution.taskStatus == "success" ? .completed : .notCompleted
            }
            if actualStartByTask[execution.taskID] == nil, let start = execution.actualStart {
                actualStartByTask[execution.taskID] = start
            }
        }

        struct Item {
            let record: DiscoveryTaskRecord
            let day: Date
            let weekday: Int
            let key: String
            let time: Int?
            let actualTime: Int?
            let outcome: RoutineObservation.Outcome
        }

        var items: [Item] = []
        for record in tasks {
            guard let day = day(fromKey: record.dateKey, calendar: calendar), day >= windowStart, day <= today else { continue }
            let key = groupKey(for: record.title)
            guard !key.isEmpty else { continue }
            let actualTime = actualStartByTask[record.id].map { minutesSinceMidnight($0, calendar: calendar) }
            let outcome = outcomeByTask[record.id]
                ?? (record.status == "success" ? .completed : record.status == "failed" ? .notCompleted : .planned)
            items.append(Item(
                record: record,
                day: day,
                weekday: calendar.component(.weekday, from: day),
                key: key,
                time: actualTime ?? record.startMinutes,
                actualTime: actualTime,
                outcome: outcome
            ))
        }
        guard !items.isEmpty else { return [] }

        // Merge near-identical title keys (containment or equal words).
        let keys = Array(Set(items.map(\.key))).sorted()
        var root = Dictionary(uniqueKeysWithValues: keys.map { ($0, $0) })
        func find(_ key: String) -> String {
            var current = key
            while let parent = root[current], parent != current { current = parent }
            return current
        }
        for (index, a) in keys.enumerated() {
            for b in keys[(index + 1)...] where OutcomeTaskMatcher.score(activity: a, title: b) >= settings.mergeThreshold {
                let rootA = find(a), rootB = find(b)
                if rootA != rootB { root[max(rootA, rootB)] = min(rootA, rootB) }
            }
        }

        var groups: [String: [Item]] = [:]
        for item in items {
            groups[find(item.key), default: []].append(item)
        }

        var discoveries: [RoutineDiscovery] = []
        for (groupKey, groupItems) in groups {
            let byWeekday = Dictionary(grouping: groupItems, by: \.weekday)
            for (weekday, dayItems) in byWeekday {
                guard dayItems.count >= settings.minObservations else { continue }
                let timed = dayItems.filter { $0.time != nil }
                guard timed.count >= settings.minObservations else { continue }

                // Largest cluster of start times within the tolerance.
                var best: [Item] = []
                for center in timed {
                    let cluster = timed.filter { abs($0.time! - center.time!) <= settings.timeToleranceMinutes }
                    if cluster.count > best.count || (cluster.count == best.count && (center.time ?? 0) < (best.first?.time ?? Int.max)) {
                        best = cluster
                    }
                }
                let distinctDays = Set(best.map(\.record.dateKey))
                guard best.count >= settings.minObservations, distinctDays.count >= settings.minDistinctDays else { continue }

                let sorted = best.sorted { $0.record.dateKey < $1.record.dateKey }
                let typical = median(sorted.compactMap(\.time))
                let completed = sorted.filter { $0.outcome == .completed }.count
                let notCompleted = sorted.filter { $0.outcome == .notCompleted }.count
                let plannedOnly = sorted.filter { $0.outcome == .planned }.count
                let kind: RoutineEvidence.Kind = completed >= settings.minObservations ? .completed : .planned
                let title = canonicalTitle(sorted.map(\.record.title))
                let weekdayName = RoutineEvaluator.weekdaySymbols(calendar)[weekday - 1]
                let considered = occurrences(of: weekday, from: sorted.first!.day, through: today, calendar: calendar)
                let observations = sorted.map { item in
                    RoutineObservation(
                        taskID: item.record.id,
                        dateKey: item.record.dateKey,
                        title: item.record.title,
                        plannedStartMinutes: item.record.startMinutes,
                        actualStartMinutes: item.actualTime,
                        outcome: item.outcome
                    )
                }
                let timeText = RoutineEvaluator.timeText(calendar.date(byAdding: .minute, value: typical, to: today) ?? today, calendar: calendar)
                var summary = "Observed on \(distinctDays.count) of the last \(max(considered, distinctDays.count)) \(weekdayName)s around \(timeText)."
                switch kind {
                case .completed:
                    summary += " \(completed) recorded as completed."
                case .planned:
                    summary += completed == 0
                        ? " Planned each time; no completion recorded yet."
                        : " \(completed) recorded as completed, \(plannedOnly + notCompleted) not."
                }

                discoveries.append(RoutineDiscovery(
                    name: "\(weekdayName) \(title)",
                    activityTitle: title,
                    category: mostCommon(sorted.compactMap(\.record.category)),
                    weekday: weekday,
                    typicalStartMinutes: typical,
                    patternKey: "\(weekday)|\(groupKey)",
                    evidence: RoutineEvidence(
                        kind: kind,
                        observations: observations,
                        completedCount: completed,
                        notCompletedCount: notCompleted,
                        plannedOnlyCount: plannedOnly,
                        weeksObserved: distinctDays.count,
                        weeksConsidered: max(considered, distinctDays.count),
                        typicalStartMinutes: typical,
                        lookbackWeeks: settings.lookbackWeeks,
                        summary: summary
                    )
                ))
            }
        }

        return discoveries.sorted {
            if $0.evidence.observations.count != $1.evidence.observations.count {
                return $0.evidence.observations.count > $1.evidence.observations.count
            }
            return $0.name < $1.name
        }
    }

    // MARK: - Helpers

    /// Normalized title used to group plans: stemmed words without numbers.
    static func groupKey(for title: String) -> String {
        OutcomeTaskMatcher.tokens(title)
            .filter { !$0.allSatisfy(\.isNumber) }
            .joined(separator: " ")
    }

    static func day(fromKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])).map { calendar.startOfDay(for: $0) }
    }

    static func minutesSinceMidnight(_ date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    /// The most frequent title, ties broken alphabetically.
    static func canonicalTitle(_ titles: [String]) -> String {
        mostCommon(titles) ?? ""
    }

    static func mostCommon(_ values: [String]) -> String? {
        let counts = Dictionary(grouping: values, by: { $0 }).mapValues(\.count)
        return counts.sorted { lhs, rhs in
            lhs.value != rhs.value ? lhs.value > rhs.value : lhs.key < rhs.key
        }.first?.key
    }

    /// Number of `weekday`s from `start` through `end`, inclusive.
    static func occurrences(of weekday: Int, from start: Date, through end: Date, calendar: Calendar) -> Int {
        var count = 0
        var cursor = start
        while cursor <= end {
            if calendar.component(.weekday, from: cursor) == weekday { count += 1 }
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return count
    }
}
