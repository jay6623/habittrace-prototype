import Foundation

/// What a spoken outcome report said. Every field is set only when the
/// sentence actually contained it, so the flow can ask for what is missing
/// and read back what was interpreted. Pure value; nothing here touches the
/// network or the task store.
nonisolated struct OutcomeReport: Equatable, Sendable {
    enum Result: Equatable, Sendable {
        case completed
        case notCompleted
        /// An explicit share of the work, 1...99, stated by the user.
        case partial(percent: Int)
    }

    enum ResultSource: Equatable, Sendable {
        /// "finished", "didn't complete", "50 percent".
        case stated
        /// A plain past-tense report such as "I worked out for 30 minutes".
        case inferred
    }

    /// Cleaned activity phrase, e.g. "Capstone presentation" or "worked out".
    var activity = ""
    var result: Result?
    var resultSource: ResultSource?
    /// "couldn't start", "skipped": a not-completed outcome with no activity.
    var didNotStart = false
    /// Minutes actually spent, when stated.
    var minutes: Int?
    /// Start of the day the report refers to, when stated.
    var day: Date?
    /// Minutes since midnight for stated actual times.
    var startMinutes: Int?
    var endMinutes: Int?
    var reason: FailureReason?

    /// True when the sentence carried more than a bare activity name.
    var recognizedAnyCue: Bool {
        result != nil || didNotStart || minutes != nil || day != nil
            || startMinutes != nil || endMinutes != nil || reason != nil
    }

    var activityLooksUnreliable: Bool {
        let trimmed = activity.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.split(separator: " ").count > 12
    }
}

/// Rule-based parser for outcome reports such as "I finished my Capstone
/// presentation", "I studied algorithms for 20 minutes but didn't finish",
/// or "I couldn't complete my workout today because I got interrupted".
///
/// Dates are read in the past direction ("on Monday" is the most recent
/// Monday), unlike the planning parser. Nothing is guessed: a time without
/// AM or PM is dropped rather than resolved, and a report with no
/// completion cue leaves `result` nil so the flow asks.
nonisolated enum OutcomeReportParser {
    static func parse(_ text: String, now: Date, calendar: Calendar = .current) -> OutcomeReport {
        var work = text.replacingOccurrences(of: "\u{2019}", with: "'")
        work = work.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        var report = OutcomeReport()
        let today = calendar.startOfDay(for: now)

        // "it took me 45 minutes" reads like the planner's "for 45 minutes".
        work = NaturalLanguagePlanParser.replace(
            #"\b(?:it\s+|that\s+|which\s+)?took\s+(?:me\s+)?(?=(?:about\s+|around\s+|roughly\s+|approximately\s+|nearly\s+|almost\s+|only\s+|just\s+)?(?:\d|an?\s|one\b|two\b|three\b|four\b|five\b|six\b|seven\b|eight\b|nine\b|ten\b|fifteen\b|twenty\b|thirty\b|forty\b|fifty\b|sixty\b|ninety\b|half\b))"#,
            in: work,
            with: " for "
        )
        work = NaturalLanguagePlanParser.replace(
            #"\b(?:about|around|roughly|approximately|nearly|almost|only|just)\s+(?=\d|an?\s+hour|one\b|two\b|three\b|four\b|five\b|six\b|seven\b|eight\b|nine\b|ten\b|fifteen\b|twenty\b|thirty\b|forty\b|fifty\b|sixty\b|ninety\b|half\b)"#,
            in: work,
            with: ""
        )

        report.reason = extractReason(from: &work)
        let percent = extractPercent(from: &work)
        report.day = extractDay(from: &work, today: today, calendar: calendar)
        report.minutes = extractTimeSpent(from: &work)
        extractTimes(from: &work, into: &report)
        extractResult(from: &work, into: &report)

        if let percent {
            switch percent {
            case 100:
                report.result = .completed
                report.resultSource = .stated
            case 1...99 where !report.didNotStart:
                report.result = .partial(percent: percent)
                report.resultSource = .stated
            default:
                break
            }
        }

        report.activity = cleanActivity(work)
        return report
    }

    // MARK: - Failure reason

    private static let reasonPatterns: [(FailureReason, String)] = [
        (.interruption, #"(?:i\s+)?(?:got|was|kept\s+getting|kept\s+being)\s+interrupted|(?:too\s+many\s+)?interruptions?"#),
        (.lowReadiness, #"(?:i\s+)?(?:was|felt|am|got|were)\s+(?:too\s+|really\s+|so\s+)?(?:tired|exhausted|drained|sick|unwell|burnt\s+out|burned\s+out)|low\s+energy|no\s+energy|not\s+feeling\s+well"#),
        (.underestimatedTime, #"(?:it\s+)?took\s+(?:way\s+|much\s+|too\s+|a\s+lot\s+)?longer(?:\s+than\s+(?:i\s+)?(?:expected|thought|planned))?|ran\s+out\s+of\s+time|not\s+enough\s+time|underestimated(?:\s+(?:the\s+)?time)?"#),
        (.scheduleOverload, #"too\s+(?:much|many)\s+(?:going\s+on|to\s+do|scheduled|things|other\s+things|on\s+my\s+plate)|too\s+busy|overloaded|overbooked|schedule\s+overload"#),
        (.unexpectedEvent, #"something\s+(?:else\s+)?came\s+up|(?:an\s+|a\s+family\s+)?emergency|something\s+unexpected(?:\s+(?:came\s+up|happened))?|unexpected\s+event|got\s+called\s+(?:away|in)"#),
        (.unclearPlan, #"(?:didn't|did\s+not|don't|do\s+not)\s+know\s+(?:how|where)\s+to\s+(?:start|begin)|(?:wasn't|was\s+not)\s+sure\s+(?:how|where)\s+to\s+(?:start|begin)|(?:the\s+)?plan\s+was\s+unclear|unclear\s+(?:plan|how\s+to\s+start)"#),
        (.taskTooDifficult, #"too\s+(?:hard|difficult|complicated)|harder\s+than\s+(?:i\s+)?(?:expected|thought)|(?:got|was|were)\s+stuck"#),
    ]

    private static func extractReason(from text: inout String) -> FailureReason? {
        for (reason, pattern) in reasonPatterns {
            let full = #"(?:\b(?:because|since|as|due\s+to)\s+|,\s*)?\b(?:"# + pattern + #")\b"#
            if NaturalLanguagePlanParser.extract(full, from: &text) != nil {
                return reason
            }
        }
        return nil
    }

    // MARK: - Percent

    private static func extractPercent(from text: inout String) -> Int? {
        if let captures = NaturalLanguagePlanParser.extract(
            #"\b(?:(?:about|around|roughly|maybe)\s+)?(\d{1,3})\s*(?:%|percent|per\s+cent)(?:\s+(?:done|finished|complete|completed|through|of\s+(?:it|the\s+way)))?\b"#,
            from: &text
        ), let value = Int((captures.first ?? nil) ?? "") {
            return value
        }
        if NaturalLanguagePlanParser.extract(
            #"\b(?:(?:about|around|roughly)\s+)?(?:half\s*way(?:\s+(?:through|done|there))?|half\s+(?:of\s+it|done|finished))\b"#,
            from: &text
        ) != nil {
            return 50
        }
        return nil
    }

    // MARK: - Day

    private static let monthNames = #"january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sept|sep|october|oct|november|nov|december|dec"#
    private static let weekdayNames = #"monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun"#

    private static func extractDay(from text: inout String, today: Date, calendar: Calendar) -> Date? {
        func offset(_ days: Int) -> Date? {
            calendar.date(byAdding: .day, value: days, to: today)
        }

        if NaturalLanguagePlanParser.extract(#"\b(?:on\s+)?(?:the\s+)?day\s+before\s+yesterday\b"#, from: &text) != nil {
            return offset(-2)
        }
        if NaturalLanguagePlanParser.extract(#"\b(?:on\s+)?yesterday(?:\s+(?:morning|afternoon|evening|night))?\b|\blast\s+night\b"#, from: &text) != nil {
            return offset(-1)
        }
        if NaturalLanguagePlanParser.extract(#"\btomorrow\b"#, from: &text) != nil {
            return offset(1)
        }
        if let captures = NaturalLanguagePlanParser.extract(#"\b(?:on\s+)?(20\d{2})-(\d{2})-(\d{2})\b"#, from: &text),
           let year = Int(captures[0] ?? ""), let month = Int(captures[1] ?? ""), let day = Int(captures[2] ?? ""),
           let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) {
            return calendar.startOfDay(for: date)
        }

        let monthFirst = #"\b(?:on\s+)?("# + monthNames + #")\.?\s+(\d{1,2})(?:st|nd|rd|th)?\b(?!\s*(?::|a\.?m|p\.?m|o'?clock))"#
        let dayFirst = #"\b(?:on\s+)?(?:the\s+)?(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?("# + monthNames + #")\b\.?"#
        if let captures = NaturalLanguagePlanParser.extract(monthFirst, from: &text),
           let month = monthIndex(captures[0]), let day = Int(captures[1] ?? "") {
            return mostRecent(month: month, day: day, onOrBefore: today, calendar: calendar)
        }
        if let captures = NaturalLanguagePlanParser.extract(dayFirst, from: &text),
           let day = Int(captures[0] ?? ""), let month = monthIndex(captures[1]) {
            return mostRecent(month: month, day: day, onOrBefore: today, calendar: calendar)
        }

        if let captures = NaturalLanguagePlanParser.extract(#"\b(last|on|this)?\s*("# + weekdayNames + #")\b\.?"#, from: &text),
           let weekday = weekdayIndex(captures[1]) {
            let modifier = (captures[0] ?? "").lowercased()
            let todayWeekday = calendar.component(.weekday, from: today)
            var back = (todayWeekday - weekday + 7) % 7
            if modifier == "last" && back == 0 {
                back = 7
            }
            return offset(-back)
        }

        if NaturalLanguagePlanParser.extract(
            #"\b(?:earlier\s+today|today|tonight|this\s+(?:morning|afternoon|evening)|just\s+now|earlier)\b"#,
            from: &text
        ) != nil {
            return today
        }
        return nil
    }

    private static func monthIndex(_ name: String?) -> Int? {
        guard let name = name?.lowercased() else { return nil }
        let prefixes = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        return prefixes.firstIndex { name.hasPrefix($0) }.map { $0 + 1 }
    }

    private static func weekdayIndex(_ name: String?) -> Int? {
        guard let name = name?.lowercased() else { return nil }
        let prefixes = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        return prefixes.firstIndex { name.hasPrefix($0) }.map { $0 + 1 }
    }

    /// The latest occurrence of month/day on or before `today`.
    private static func mostRecent(month: Int, day: Int, onOrBefore today: Date, calendar: Calendar) -> Date? {
        let year = calendar.component(.year, from: today)
        if let thisYear = calendar.date(from: DateComponents(year: year, month: month, day: day)),
           calendar.startOfDay(for: thisYear) <= today {
            return calendar.startOfDay(for: thisYear)
        }
        return calendar.date(from: DateComponents(year: year - 1, month: month, day: day)).map { calendar.startOfDay(for: $0) }
    }

    // MARK: - Time spent

    /// Words that may follow a duration without making it a description of
    /// the plan: "20 minutes but…", "30 minutes this morning".
    private static let durationFollowers: Set<String> = [
        "of", "ago", "later", "early", "late", "and", "but", "because", "since", "before", "after", "on", "at", "in",
        "for", "yesterday", "today", "tonight", "this", "last", "from", "until", "till", "to", "then", "so", "though",
        "or", "with", "while", "when", "by", "than", "total", "each", "straight", "more", "altogether", "overall",
        "already", "yet", "only", "just", "earlier",
    ]

    /// Words before a duration that say it is time spent, not a plan length.
    private static let durationLeads: Set<String> = [
        "for", "in", "within", "after", "spent", "took", "of", "about", "around", "roughly", "approximately",
        "nearly", "almost", "only", "just", "lasting", "taking", "over",
    ]

    /// A duration counts as actual minutes only when it describes the work
    /// ("for 20 minutes", "in 45 minutes", "took an hour"). A length that
    /// describes the plan ("my 30 minute workout", "a 2 hour lab") is removed
    /// from the activity but never recorded: planned length is not time spent.
    private static func extractTimeSpent(from text: inout String) -> Int? {
        var recorded: Int?
        for _ in 0..<2 {
            let before = text
            guard let minutes = NaturalLanguagePlanParser.extractDuration(from: &text) else { break }
            guard let range = removedRange(before: before, after: text) else { continue }

            let removed = before[range].lowercased()
            let preceding = String(before[before.startIndex..<range.lowerBound])
                .lowercased().split(whereSeparator: { !$0.isLetter }).last.map(String.init)
            let following = String(before[range.upperBound...])
                .lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).first.map(String.init)
            let followingIsImmediate = before[range.upperBound...].first { !$0.isWhitespace }?.isLetter ?? false

            let describesWork = durationLeads.contains { removed.hasPrefix($0 + " ") }
                || durationLeads.contains(preceding ?? "")
            let describesPlan = followingIsImmediate && following.map { !durationFollowers.contains($0) } == true

            if describesWork || !describesPlan, recorded == nil {
                recorded = minutes
            }
        }
        return recorded
    }

    /// The part of `before` that an extraction replaced with a single space.
    private static func removedRange(before: String, after: String) -> Range<String.Index>? {
        let b = Array(before)
        let a = Array(after)
        var prefix = 0
        while prefix < b.count, prefix < a.count, b[prefix] == a[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < b.count - prefix, suffix < a.count - prefix, b[b.count - 1 - suffix] == a[a.count - 1 - suffix] {
            suffix += 1
        }
        guard prefix + suffix <= b.count else { return nil }
        let start = before.index(before.startIndex, offsetBy: prefix)
        let end = before.index(before.endIndex, offsetBy: -suffix)
        return start < end ? start..<end : nil
    }

    // MARK: - Actual times

    private static let clockPattern = #"(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)?"#

    private static func extractTimes(from text: inout String, into report: inout OutcomeReport) {
        // "from 3 to 4 PM", "between 3:15 and 4 PM".
        let range = #"\b(?:from|between)\s+"# + clockPattern + #"\s+(?:to|until|till|and|through|-|–)\s+"# + clockPattern + #"(?![a-z\d:])"#
        if let captures = NaturalLanguagePlanParser.extract(range, from: &text) {
            let startMeridiem = captures[2] ?? captures[5]
            let endMeridiem = captures[5] ?? captures[2]
            let start = minutes(hour: captures[0], minute: captures[1], meridiem: startMeridiem)
            let end = minutes(hour: captures[3], minute: captures[4], meridiem: endMeridiem)
            if let start, let end {
                report.startMinutes = start
                report.endMinutes = end
            }
        }

        // Single clock values: the words before decide whether it is a start
        // or a finish. A value without AM or PM below 13 is dropped, not guessed.
        let single = #"\b(?:(?:at|around|by|until|till)\s+)?"# + clockPattern + #"(?![a-z\d:])"#
        let regex = try! Regex(single).ignoresCase()
        let endCue = try! Regex(#"(?:finish|finished|ended|end|done|complete|completed|wrapped\s+up|until|till|by)\W*$|(?:finish|finished|ended|done|complet\w*|wrapped\s+up)\s+(?:\S+\s+){0,3}$"#)
        let startCue = try! Regex(#"(?:start|started|starting|began|begin|beginning|from)\s+(?:\S+\s+){0,3}$"#)

        struct Found {
            let range: Range<String.Index>
            /// nil for a clock value without AM or PM: removed, never guessed.
            let value: Int?
            let isEnd: Bool
            let isStart: Bool
        }
        var found: [Found] = []
        for match in text.matches(of: regex) {
            let hour = match.output[1].substring.map(String.init)
            let minute = match.output[2].substring.map(String.init)
            let meridiem = match.output[3].substring.map(String.init)
            let matchedText = String(text[match.range]).lowercased()
            let hasLead = ["at ", "around ", "by ", "until ", "till "].contains { matchedText.hasPrefix($0) }
            // A bare number with no AM/PM and no lead-in is not a time.
            guard meridiem != nil || hasLead else { continue }

            let context = String(text[text.startIndex..<match.range.lowerBound]).lowercased().suffix(40)
            let isEnd = matchedText.hasPrefix("until ") || matchedText.hasPrefix("till ") || matchedText.hasPrefix("by ")
                || context.firstMatch(of: endCue) != nil
            let isStart = context.firstMatch(of: startCue) != nil
            found.append(Found(
                range: match.range,
                value: minutes(hour: hour, minute: minute, meridiem: meridiem),
                isEnd: isEnd,
                isStart: isStart
            ))
        }

        for item in found.prefix(2) {
            guard let value = item.value else { continue }
            if item.isEnd && !item.isStart {
                if report.endMinutes == nil { report.endMinutes = value }
            } else if report.startMinutes == nil {
                report.startMinutes = value
            } else if report.endMinutes == nil {
                report.endMinutes = value
            }
        }
        for item in found.reversed() {
            text.replaceSubrange(item.range, with: " ")
        }
        text = NaturalLanguagePlanParser.replace(#"\b(?:at|around|by|until|till)\s*$"#, in: text, with: "")
    }

    private static func minutes(hour: String?, minute: String?, meridiem: String?) -> Int? {
        guard let hour = Int(hour ?? ""), (0...23).contains(hour) else { return nil }
        let minuteValue = Int(minute ?? "0") ?? 0
        guard (0...59).contains(minuteValue) else { return nil }
        if let meridiem {
            guard (1...12).contains(hour) else { return nil }
            let isPM = meridiem.lowercased().hasPrefix("p")
            return ((hour % 12) + (isPM ? 12 : 0)) * 60 + minuteValue
        }
        // 24-hour values are unambiguous; "at 4" and "4:30" are not.
        guard hour == 0 || hour >= 13 else { return nil }
        return hour * 60 + minuteValue
    }

    // MARK: - Result

    private static let notStartedPattern =
        #"\b(?:(?:i\s+)?(?:didn't|did\s+not|couldn't|could\s+not|wasn't\s+able\s+to|was\s+unable\s+to|never|haven't|have\s+not)\s+(?:even\s+)?(?:get\s+to\s+|get\s+around\s+to\s+|manage\s+to\s+)?(?:start|begin|started|begun)(?:\s+(?:on|with))?|(?:i\s+)?skipped|(?:i\s+)?missed|not\s+started|no\s+progress(?:\s+on)?)\b"#

    private static let notCompletedPattern =
        #"\b(?:(?:but\s+)?(?:i\s+)?(?:didn't|did\s+not|couldn't|could\s+not|wasn't\s+able\s+to|was\s+unable\s+to|failed\s+to|never|haven't|have\s+not|unable\s+to)\s+(?:quite\s+|fully\s+|completely\s+|really\s+|manage\s+to\s+)?(?:finish|complete|get\s+(?:it\s+|them\s+|that\s+|everything\s+)?done|get\s+through|make\s+it|wrap\s+(?:it\s+)?up|do\s+(?:it|all\s+of\s+it|everything)|do)(?:\s+(?:it|them|that|all\s+of\s+it|everything|all))?|(?:is|was|still|it's)\s+(?:not\s+|un)(?:finished|done|complete|completed)|not\s+(?:finished|done|complete|completed)|incomplete|gave\s+up(?:\s+on)?|stopped\s+early|bailed(?:\s+on)?|abandoned|quit)\b"#

    private static let completedPattern =
        #"\b(?:(?:i\s+)?(?:just\s+|finally\s+|also\s+)?(?:finished(?:\s+up)?|completed|wrapped\s+up|knocked\s+out|checked\s+off|accomplished|got\s+(?:through|done\s+with)|(?:am|'m|i'm)\s+(?:all\s+)?done\s+with|done\s+with|crushed|nailed|managed\s+to\s+finish|was\s+able\s+to\s+finish)|(?:is|was)\s+(?:all\s+)?(?:done|finished|complete|completed)|all\s+done|^done\b|^finished\b)\b"#

    private static let pastTensePattern =
        #"^(?:i\s+)(?:just\s+|also\s+|finally\s+)?(?=(?:\w+ed|did|went|ran|read|wrote|made|took|swam|ate|slept|sat|met|built|taught|learnt|dealt|held|sang|drove|woke|got|had)\b)"#

    private static func extractResult(from text: inout String, into report: inout OutcomeReport) {
        if NaturalLanguagePlanParser.extract(notStartedPattern, from: &text) != nil {
            report.result = .notCompleted
            report.resultSource = .stated
            report.didNotStart = true
            _ = NaturalLanguagePlanParser.extract(completedPattern, from: &text)
            return
        }
        if NaturalLanguagePlanParser.extract(notCompletedPattern, from: &text) != nil {
            report.result = .notCompleted
            report.resultSource = .stated
            // "I studied for 20 minutes but didn't finish": drop a leading "I".
            text = NaturalLanguagePlanParser.replace(#"^i\s+(?:just\s+|also\s+)?"#, in: text, with: "")
            return
        }
        if NaturalLanguagePlanParser.extract(completedPattern, from: &text) != nil {
            report.result = .completed
            report.resultSource = .stated
            text = NaturalLanguagePlanParser.replace(#"^i\s+(?:just\s+|also\s+)?"#, in: text, with: "")
            return
        }
        // "I spent 20 minutes on algorithms" says how long, not whether it was finished.
        if text.firstMatch(of: try! Regex(#"^i\s+(?:just\s+|also\s+)?(?:spent|worked\s+on|put\s+in|kept\s+working)\b"#).ignoresCase()) != nil {
            text = NaturalLanguagePlanParser.replace(#"^i\s+(?:just\s+|also\s+)?(?:spent|put\s+in|kept\s+working(?:\s+on)?|worked\s+on)\s+"#, in: text, with: "")
            return
        }
        if text.firstMatch(of: try! Regex(pastTensePattern).ignoresCase()) != nil {
            report.result = .completed
            report.resultSource = .inferred
            text = NaturalLanguagePlanParser.replace(#"^i\s+(?:just\s+|also\s+|finally\s+)?"#, in: text, with: "")
        }
    }

    // MARK: - Activity

    /// Strips reporting words, app mentions, and connector words so what is
    /// left can be matched against plan titles.
    static func cleanActivity(_ remainder: String) -> String {
        var activity = NaturalLanguagePlanParser.cleanTitle(remainder)
        let patterns = [
            #"^(?:i\s+)?(?:just\s+|also\s+|finally\s+)?(?:did|got|have\s+done|got\s+done|went\s+through|made\s+it\s+through|finished|completed)\s+"#,
            #"^(?:working|work)\s+on\s+"#,
            #"^(?:on|with|of|doing|the\s+rest\s+of)\s+"#,
            #"^(?:my|the|a|an|our|this|that|some|all\s+of\s+my|all\s+of\s+the|all\s+my)\s+"#,
            // A determiner with nothing after it ("my task" once "task" is
            // stripped) is not an activity name.
            #"^(?:my|the|a|an|our|this|that|some|it)$"#,
            #"\b(?:of\s+)?(?:work|working)\s*$"#,
            #"\b(?:it|them|that|everything|though|already|yet|so\s+far|but)\s*$"#,
            #"\s+(?:and|but|because|since|in|on|at|for|with|of|the|a|an|is|it|that|which|then|from|to|until|till|by)\s*$"#,
        ]
        var changed = true
        var rounds = 0
        while changed, rounds < 6 {
            changed = false
            rounds += 1
            for pattern in patterns {
                let stripped = NaturalLanguagePlanParser.replace(pattern, in: activity, with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if stripped != activity {
                    activity = stripped
                    changed = true
                }
            }
        }
        activity = activity.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return NaturalLanguagePlanParser.capitalizingFirstLetter(activity)
    }
}
