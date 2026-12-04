import Foundation

/// Finds the plan a spoken activity refers to. Matching is by normalized
/// title words, never by title alone at write time: the chosen task's id is
/// what the flow records against. Anything short of one clear winner is
/// reported as ambiguous so the user is asked rather than guessed for.
@MainActor
enum OutcomeTaskMatcher {
    enum Outcome: Equatable {
        case none
        case single(HabitTraceTask)
        case ambiguous([HabitTraceTask])
    }

    struct Candidate: Equatable {
        let task: HabitTraceTask
        let score: Double
        /// Days between the plan's date and the requested day (or today).
        let dayDistance: Int
    }

    /// Minimum similarity for a title to count as a match at all.
    nonisolated static let threshold = 0.6
    /// Without a stated day, plans this many days either side of today
    /// are considered.
    static let searchRadiusDays = 7
    /// At most this many choices are offered when asking the user.
    static let maxChoices = 5

    static func match(
        activity: String,
        in tasks: [HabitTraceTask],
        day: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> Outcome {
        let candidates = rank(activity: activity, in: tasks, day: day, now: now, calendar: calendar)
        guard let best = candidates.first else { return .none }

        let nearest = candidates.filter { $0.dayDistance == best.dayDistance }
        var strong = nearest.filter { $0.score >= best.score - 0.15 }
        // A weak match on the nearest day does not beat a clearly better
        // title on another day; offer both instead of guessing.
        if best.score < 0.85 {
            let better = candidates.filter { $0.dayDistance != best.dayDistance && $0.score > best.score + 0.1 }
            strong.append(contentsOf: better)
        }
        if strong.count > 1 {
            return .ambiguous(Array(strong.prefix(maxChoices)).map(\.task))
        }
        return .single(best.task)
    }

    /// Matching plans, best first: nearest day, then highest score, then
    /// plans that still need an outcome.
    static func rank(
        activity: String,
        in tasks: [HabitTraceTask],
        day: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> [Candidate] {
        let target = calendar.startOfDay(for: day ?? now)
        var candidates: [Candidate] = []
        for task in tasks {
            guard let dateText = task.plannedDate, let planDay = TaskTimeFormatting.date(fromISODate: dateText) else {
                continue
            }
            let distance = abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: planDay), to: target).day ?? 0)
            if day != nil {
                guard distance == 0 else { continue }
            } else {
                guard distance <= searchRadiusDays else { continue }
            }
            let score = score(activity: activity, title: task.title)
            guard score >= threshold else { continue }
            candidates.append(Candidate(task: task, score: score, dayDistance: distance))
        }
        return candidates.sorted { lhs, rhs in
            if lhs.dayDistance != rhs.dayDistance { return lhs.dayDistance < rhs.dayDistance }
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            let lhsPending = lhs.task.taskStatus == nil || lhs.task.taskStatus == "pending"
            let rhsPending = rhs.task.taskStatus == nil || rhs.task.taskStatus == "pending"
            if lhsPending != rhsPending { return lhsPending }
            return lhs.task.title < rhs.task.title
        }
    }

    // MARK: - Similarity

    /// 1.0 for the same words, 0.9 when one title's words are all in the
    /// other, otherwise scaled by the share of shared words.
    nonisolated static func score(activity: String, title: String) -> Double {
        let a = tokens(activity)
        let t = tokens(title)
        guard !a.isEmpty, !t.isEmpty else { return 0 }

        let joinedA = a.joined()
        let joinedT = t.joined()
        if joinedA == joinedT { return 1 }
        if min(joinedA.count, joinedT.count) >= 4, joinedA.contains(joinedT) || joinedT.contains(joinedA) {
            return 0.9
        }

        let shared = Set(a).intersection(Set(t)).count
        guard shared > 0 else { return 0 }
        let ratio = max(Double(shared) / Double(a.count), Double(shared) / Double(t.count))
        return 0.4 + 0.5 * ratio
    }

    private nonisolated static let stopWords: Set<String> = [
        "my", "the", "a", "an", "our", "this", "that", "some", "on", "for", "of", "to", "in", "with", "and", "at",
        "up", "do", "did", "today", "tonight", "yesterday",
    ]

    /// Lowercased, stemmed words with filler removed.
    nonisolated static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { !stopWords.contains($0) }
            .map(stem)
            .filter { !$0.isEmpty }
    }

    /// Enough stemming to equate "studied" with "study" and "algorithms"
    /// with "algorithm"; deliberately crude and predictable.
    nonisolated static func stem(_ word: String) -> String {
        var stem = word
        if stem.hasSuffix("ies") || stem.hasSuffix("ied"), stem.count > 4 {
            stem = String(stem.dropLast(3)) + "y"
        } else if stem.hasSuffix("ing"), stem.count > 5 {
            stem = String(stem.dropLast(3))
        } else if stem.hasSuffix("ed"), stem.count > 4 {
            stem = String(stem.dropLast(2))
        } else if stem.hasSuffix("es"), stem.count > 4, !stem.hasSuffix("ses") {
            stem = String(stem.dropLast(2))
        } else if stem.hasSuffix("s"), stem.count > 3, !stem.hasSuffix("ss") {
            stem = String(stem.dropLast())
        }
        return stem
    }
}
