import Foundation

/// Errors spoken by Siri for the Ask HabitTrace flow.
nonisolated enum CoachIntentError: Error, CustomLocalizedStringResourceConvertible, Equatable {
    case emptyQuestion
    case timedOut
    case rateLimited
    case noAnswer
    /// The coach streamed an error frame (for example, the LLM provider is
    /// not configured or timed out on the server).
    case coach(String)
    /// The request never reached the coach.
    case unavailable(String)
    /// The backend did not confirm read-only enforcement, either before
    /// the question was sent or in the stream itself.
    case readOnlyUnavailable

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .emptyQuestion:
            return "Tell me what you'd like to ask HabitTrace."
        case .readOnlyUnavailable:
            return "HabitTrace's server can't yet guarantee a read-only answer from Siri, so I didn't ask the coach. Ask in the HabitTrace app instead, or update the server."
        case .timedOut:
            return "HabitTrace's coach took too long to answer. Try a shorter question, or open the Coach in the app."
        case .rateLimited:
            return "You've asked the coach a lot in the last minute. Try again shortly."
        case .noAnswer:
            return "HabitTrace's coach didn't return an answer. Try asking in another way."
        case .coach(let message):
            return "HabitTrace's coach couldn't answer. \(message)"
        case .unavailable(let message):
            return "HabitTrace couldn't reach the coach. \(message)"
        }
    }
}

/// Client-side guard for the read-only milestone. The coach backend can
/// still save preferences or draft schedules when the model picks those
/// tools, so clearly imperative requests for those actions are declined
/// before anything is sent. This is a mitigation, not the enforcement; the
/// enforcement belongs in the backend's tool registry.
nonisolated enum CoachQuestionPolicy {
    enum Verdict: Equatable, Sendable {
        case ask
        case decline(reason: String)
    }

    private static let politeLead = #"^(?:(?:hey|hi|ok|okay|please|so)[,\s]+)*(?:(?:can|could|would|will)\s+you\s+(?:please\s+)?)?(?:please\s+)?"#

    private static let rules: [(pattern: String, reason: String)] = [
        (
            politeLead + #"(?:set|change|update|save|remember|switch|make)\b[^.?!]{0,60}\b(?:preferences?|coaching\s+style|day\s+start|day\s+end|start\s+of\s+(?:my\s+)?day|end\s+of\s+(?:my\s+)?day|buffer|work(?:ing)?\s+hours|availability)\b"#,
            "From Siri I can only answer questions, so I didn't change any preferences. Open HabitTrace Settings or the Coach to change them."
        ),
        (
            politeLead + #"(?:plan|organi[sz]e|schedule|generate|build|create)\s+(?:out\s+)?(?:my|the|a|an)\s+(?:whole\s+|full\s+)?(?:day|daily\s+(?:plan|schedule)|schedule)\b"#,
            "From Siri I can only answer questions, so I didn't create a schedule draft. Open the HabitTrace Coach or Scheduler to plan your day."
        ),
        (
            politeLead + #"(?:add|create|schedule|book|set\s+up|put|log|record)\s+(?:a|an|the|my|another|new)?\s*[^.?!]{0,40}?\b(?:tasks?|plans?|sessions?|reminders?|blocks?|appointments?)\b|"# + politeLead + #"remind\s+me\s+to\b"#,
            "From Siri I can only answer questions, so I didn't add anything. To add a plan, say “Plan with HabitTrace”."
        ),
    ]

    static func verdict(for question: String) -> Verdict {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        for rule in rules {
            let regex = try! Regex(rule.pattern).ignoresCase()
            if trimmed.firstMatch(of: regex) != nil {
                return .decline(reason: rule.reason)
            }
        }
        return .ask
    }
}

/// Turns the coach's Markdown into text Siri can read aloud, and shortens
/// it to a spoken length while keeping the full text for the result.
nonisolated enum SpokenAnswerFormatter {
    /// About 25 seconds of speech.
    static let defaultSpokenLimit = 420

    /// Markdown and chat formatting removed; list items become sentences.
    static func plainText(fromMarkdown markdown: String) -> String {
        var text = markdown.replacingOccurrences(of: "\r\n", with: "\n")
        text = replace(#"```[\s\S]*?```"#, in: text, with: " ")
        text = replace(#"<[^>\n]+>"#, in: text, with: "")
        text = replace(#"!\[[^\]]*\]\([^)]*\)"#, in: text, with: "")
        text = replace(#"\[([^\]]+)\]\([^)]*\)"#, in: text, with: "$1")
        text = replace(#"`([^`\n]*)`"#, in: text, with: "$1")

        var lines: [String] = []
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(rawLine).trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            // Table rules and horizontal rules carry no speech.
            if line.wholeMatch(of: /[-:|=*_\s]+/) != nil { continue }
            line = replace(#"^#{1,6}\s*"#, in: line, with: "")
            line = replace(#"^>\s*"#, in: line, with: "")
            line = replace(#"^(?:[-*•+]|\d+[.)])\s+"#, in: line, with: "")
            line = replace(#"\s*\|\s*"#, in: line, with: ", ")
            line = replace(#"(\*\*|__)(.+?)\1"#, in: line, with: "$2")
            line = replace(#"(?<![\w*])(\*|_)(?!\s)(.+?)(?<!\s)\1(?![\w*])"#, in: line, with: "$2")
            line = replace(#"\s{2,}"#, in: line, with: " ").trimmingCharacters(in: .whitespaces)
            line = replace(#"^,\s*|\s*,$"#, in: line, with: "")
            if line.isEmpty { continue }
            if let last = line.last, !".!?:".contains(last) {
                line += "."
            }
            lines.append(line)
        }
        return lines.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The first whole sentences that fit `limit` characters. A single
    /// sentence longer than the limit is cut at a word boundary.
    static func spoken(from text: String, limit: Int = defaultSpokenLimit) -> (text: String, wasShortened: Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return (trimmed, false) }

        var kept = ""
        for sentence in sentences(in: trimmed) {
            let candidate = kept.isEmpty ? sentence : kept + " " + sentence
            if candidate.count > limit { break }
            kept = candidate
        }
        if kept.isEmpty {
            let cut = String(trimmed.prefix(limit))
            let atWord = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? cut
            kept = atWord.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) + "…"
        }
        return (kept, true)
    }

    /// Splits after ".", "!", or "?" followed by whitespace.
    static func sentences(in text: String) -> [String] {
        var result: [String] = []
        var current = ""
        var afterTerminator = false
        for character in text {
            if afterTerminator, character.isWhitespace {
                let sentence = current.trimmingCharacters(in: .whitespaces)
                if !sentence.isEmpty { result.append(sentence) }
                current = ""
                afterTerminator = false
                continue
            }
            current.append(character)
            afterTerminator = ".!?".contains(character)
        }
        let tail = current.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { result.append(tail) }
        return result
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        let regex = try! NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}

/// The coach's reply, prepared for Siri.
nonisolated struct CoachAnswer: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// The coach answered.
        case answered
        /// The question asked for a change, which this flow does not make.
        case declined
    }

    var kind: Kind
    var question: String
    /// Plain text of the whole reply, returned as the intent's value.
    var fullText: String
    /// What Siri says.
    var spokenText: String
    var wasShortened: Bool
    var timedOut: Bool
    /// The coach attached a proposal (task or daily draft). It is left
    /// pending for review in the app and never confirmed from here.
    var receivedProposal: Bool

    static func declined(question: String, reason: String) -> CoachAnswer {
        CoachAnswer(kind: .declined, question: question, fullText: reason, spokenText: reason, wasShortened: false, timedOut: false, receivedProposal: false)
    }

    /// Builds the spoken form from raw streamed Markdown.
    static func answered(
        question: String,
        markdown: String,
        timedOut: Bool,
        receivedProposal: Bool,
        spokenLimit: Int = SpokenAnswerFormatter.defaultSpokenLimit
    ) -> CoachAnswer {
        let full = SpokenAnswerFormatter.plainText(fromMarkdown: markdown)
        let (base, shortened) = SpokenAnswerFormatter.spoken(from: full, limit: spokenLimit)
        var spoken = base
        if timedOut {
            spoken += " That's as far as the coach got before time ran out."
        }
        if receivedProposal {
            spoken += " The coach also drafted a proposal. Review it in the HabitTrace Coach before anything is added."
        }
        return CoachAnswer(
            kind: .answered,
            question: question,
            fullText: full,
            spokenText: spoken,
            wasShortened: shortened,
            timedOut: timedOut,
            receivedProposal: receivedProposal
        )
    }
}
