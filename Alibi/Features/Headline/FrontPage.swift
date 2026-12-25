// Features/Headline/FrontPage.swift
// The morning paper: after the verdict, a newspaper front page about how the case ended.
// Pure Foundation. The facts come from the case file and the verdict; a writer (live or templated)
// turns them into copy, and `FrontPageGuard` rejects copy that strays from those facts.
import Foundation

/// Feature switch. On by default; `-AlibiFeatureheadline NO` turns it off.
enum HeadlineFeature {
    static let argument = "-AlibiFeatureheadline"
    /// Debug only: open the paper as soon as the verdict panel shows (for screenshots).
    static let openArgument = "-AlibiHeadlineOpen"

    static var isEnabled: Bool { isEnabled(ProcessInfo.processInfo.arguments) }

    static func isEnabled(_ arguments: [String]) -> Bool {
        flag(argument, in: arguments) ?? true
    }

    static func opensOnVerdict(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        #if DEBUG
        flag(openArgument, in: arguments) ?? false
        #else
        false
        #endif
    }

    /// `nil` when absent; true when the flag is last or followed by a truthy value.
    static func flag(_ name: String, in arguments: [String]) -> Bool? {
        guard let index = arguments.lastIndex(of: name) else { return nil }
        let next = arguments.index(after: index)
        guard next < arguments.endIndex else { return true }
        return ["yes", "true", "1"].contains(arguments[next].lowercased())
    }
}

/// One finished front page, ready to render.
struct FrontPage: Sendable, Hashable, Codable {
    enum Origin: String, Sendable, Hashable, Codable { case model, template }

    var masthead: String
    var dateline: String
    var headline: String
    var deck: String
    var byline: String
    /// Exactly two paragraphs.
    var paragraphs: [String]
    /// A line a suspect really said, taken from the case data (never written by the model).
    var pullQuote: PullQuote?
    var outcome: Outcome
    var origin: Origin
    /// The judge's grades, printed as a small box beside the story.
    var findings: [Finding]

    struct Finding: Sendable, Hashable, Codable {
        var kind: ProofGroup.Kind
        var support: Support
    }

    struct PullQuote: Sendable, Hashable, Codable {
        var text: String
        var speaker: String
    }
}

/// Raw copy from a writer, before the guard and the engine-owned parts are added.
struct FrontPageCopy: Sendable, Hashable {
    var headline: String
    var deck: String
    var byline: String
    var lead: String
    var follow: String
}

protocol FrontPageWriting: Sendable {
    func write(_ brief: HeadlineBrief) async -> FrontPage
}

/// Everything the paper is allowed to know: built only from engine values.
struct HeadlineBrief: Sendable, Hashable {
    struct BrokenLie: Sendable, Hashable {
        var suspect: SuspectID
        var speaker: String
        var told: String
        var truth: String
    }

    var caseID: String
    var caseTitle: String
    var outcome: Outcome
    var accusedName: String
    var accusedRole: String
    /// The true culprit's name; only printed when the paper may know it.
    var culpritName: String
    var event: String
    var motive: String
    var method: String
    var established: [ProofGroup.Kind]
    var missing: [ProofGroup.Kind]
    var brokenLies: [BrokenLie]
    var findings: [FrontPage.Finding]
    /// Names the paper may print (a suspect's name tokens appear only if allowed).
    var allowedNames: [String]
    /// Names the paper must not print (for a wrong accusation, the real culprit).
    var forbiddenNames: [String]
    var publishedOn: Date
    /// The paper's name and the dateline's place, from the case's `CaseMeta`.
    var masthead: String
    var location: String

    /// The masthead when a case has no location.
    static let defaultMasthead = "The Morning Ledger"
    /// One title per campaign case, by `meta.order`: the eight cases of the campaign each get their own.
    static let mastheadTitles = ["Ledger", "Courier", "Gazette", "Herald", "Chronicle", "Beacon", "Dispatch", "Examiner"]
    /// A generated case picks among the first five by its ID, as it always has, so no paper already printed
    /// for a cold case changes its name.
    static let generatedMastheadTitles = 5

    /// The local paper of the case's town: the first word of its location's place name, and a title that
    /// changes from case to case. "Pinecrest Observatory" -> "The Pinecrest Ledger";
    /// "The Aurora Limited, Halvard Pass" -> "The Halvard Courier".
    static func masthead(for meta: CaseMeta, caseID: String) -> String {
        let place = meta.location.split(separator: ",").last.map(String.init) ?? meta.location
        var words = place.split(separator: " ").map(String.init)
        if words.first?.lowercased() == "the" { words.removeFirst() }
        guard let town = words.first, town.count >= 3 else { return defaultMasthead }
        let index = meta.order > 0
            ? (meta.order - 1) % mastheadTitles.count
            : caseID.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % generatedMastheadTitles
        return "The \(town) \(mastheadTitles[index])"
    }

    init(caseFile: CaseFile, verdict: Verdict, accused: SuspectID, brokenLies: [BrokenLie], publishedOn: Date) {
        let suspects = Dictionary(caseFile.suspects.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let accusedSuspect = suspects[accused]
        let culprit = suspects[caseFile.solution.culprit]
        caseID = caseFile.id
        caseTitle = caseFile.title
        outcome = verdict.rules.outcome
        accusedName = accusedSuspect?.name ?? accused.rawValue
        accusedRole = accusedSuspect?.role ?? ""
        culpritName = culprit?.name ?? caseFile.solution.culprit.rawValue
        event = Self.eventSummary(from: caseFile.briefing)
        motive = caseFile.solution.motive
        method = caseFile.solution.method
        let order: [ProofGroup.Kind] = [.motive, .means, .opportunity]
        findings = [FrontPage.Finding(kind: .motive, support: verdict.motive),
                    FrontPage.Finding(kind: .means, support: verdict.means),
                    FrontPage.Finding(kind: .opportunity, support: verdict.opportunity)]
        established = order.filter { verdict.rules.satisfied.contains($0) }
        missing = order.filter { kind in
            !verdict.rules.satisfied.contains(kind) && caseFile.solution.requiredProof.contains { $0.id == kind }
        }
        // When the wrong person was accused, the paper does not know who did it: the culprit's name stays
        // out of print, and only the accused's own broken lies are reported (another suspect's admission
        // could point at the culprit).
        let hidden: Set<SuspectID> = outcome == .wrongCulprit ? [caseFile.solution.culprit] : []
        self.brokenLies = outcome == .wrongCulprit ? brokenLies.filter { $0.suspect == accused } : brokenLies
        allowedNames = caseFile.suspects.filter { !hidden.contains($0.id) }.map(\.name)
        forbiddenNames = caseFile.suspects.filter { hidden.contains($0.id) }.map(\.name)
        self.publishedOn = publishedOn
        masthead = Self.masthead(for: caseFile.meta, caseID: caseFile.id)
        location = caseFile.meta.location.trimmingCharacters(in: .whitespaces)
    }

    /// The facts handed to the live writer, one per line. Nothing else reaches the prompt.
    var factLines: [String] {
        var lines = ["The case: \(caseTitle).", "What happened: \(event)"]
        let accused = accusedRole.isEmpty ? accusedName : "\(accusedName), \(accusedRole)"
        lines.append("The detective accused \(accused).")
        switch outcome {
        case .solved:
            lines.append("The accusation held: \(accusedName) did it, and the detective proved it.")
            lines.append("Why: \(motive)")
            lines.append("How: \(method)")
        case .rightCulpritWeakCase:
            lines.append("\(accusedName) really did it, but the detective's proof fell short, so the case is not proven.")
            if !missing.isEmpty { lines.append("Left unproven: \(Self.list(missing)).") }
        case .wrongCulprit:
            lines.append("The accusation was wrong: \(accusedName) did not do it.")
            lines.append("The real culprit has not been named and is still free.")
        }
        if outcome != .wrongCulprit, !established.isEmpty {
            lines.append("The detective showed: \(Self.list(established)).")
        }
        for lie in brokenLies.prefix(3) {
            lines.append("\(lie.speaker) first said: \"\(lie.told)\" Under questioning, admitted: \"\(lie.truth)\"")
        }
        return lines
    }

    /// The briefing without its instructions to the player, in the past tense of a morning report.
    static func eventSummary(from briefing: String) -> String {
        let sentences = sentencesOf(briefing)
        let imperatives = ["question", "find", "show", "work out", "talk", "decide", "figure", "prove", "collect"]
        let kept = sentences.filter { sentence in
            let lower = sentence.lowercased()
            return !imperatives.contains { lower.hasPrefix($0) } && !lower.contains("had the chance")
        }
        var text = (kept.isEmpty ? sentences : kept).joined(separator: " ")
        if text.hasPrefix("Tonight ") { text = "Last night " + text.dropFirst("Tonight ".count) }
        return text
    }

    static func sentencesOf(_ text: String) -> [String] {
        var result: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sub, _, _, _ in
            if let s = sub?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { result.append(s) }
        }
        return result
    }

    static func list(_ kinds: [ProofGroup.Kind]) -> String {
        let words = kinds.map(\.rawValue)
        switch words.count {
        case 0: return ""
        case 1: return words[0]
        case 2: return "\(words[0]) and \(words[1])"
        default: return words.dropLast().joined(separator: ", ") + " and " + words.last!
        }
    }

    /// "Dr. Imogen Vance" -> "Vance".
    static func surname(_ name: String) -> String {
        nameTokens(name).last ?? name
    }

    /// Name words that identify a person: titles such as "Dr." and short words are dropped.
    static func nameTokens(_ name: String) -> [String] {
        name.split(separator: " ").map(String.init).filter { !$0.hasSuffix(".") && $0.count >= 3 }
    }

    var dateline: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEEE, MMMM d, yyyy"
        let date = formatter.string(from: publishedOn)
        return location.isEmpty ? date : "\(location) \u{00B7} \(date)"
    }

    /// A line a suspect really said: the first broken lie's admission.
    var pullQuote: FrontPage.PullQuote? {
        brokenLies.first.map { FrontPage.PullQuote(text: $0.truth, speaker: $0.speaker) }
    }

    func page(from copy: FrontPageCopy, origin: FrontPage.Origin) -> FrontPage {
        FrontPage(
            masthead: masthead,
            dateline: dateline,
            headline: copy.headline,
            deck: copy.deck,
            byline: copy.byline,
            paragraphs: [copy.lead, copy.follow],
            pullQuote: pullQuote,
            outcome: outcome,
            origin: origin,
            findings: findings
        )
    }
}

/// Checks a writer's copy against the brief. Anything it rejects is replaced by the template.
enum FrontPageGuard {
    enum Rejection: Error, Equatable {
        case empty(String)
        case tooLong(String)
        case forbiddenName(String)
        case unknownSuspect(String)
        case accusedMissing
        case unknownTime(String)
        case wrongOutcome
    }

    static let limits = (headline: 90, deck: 180, byline: 60, paragraph: 700)

    /// Tidies whitespace and stray quotes, then validates. Returns the cleaned copy.
    static func check(_ raw: FrontPageCopy, against brief: HeadlineBrief, allSuspectNames: [String]) throws -> FrontPageCopy {
        let copy = FrontPageCopy(
            headline: tidy(raw.headline), deck: tidy(raw.deck), byline: tidy(raw.byline),
            lead: tidy(raw.lead), follow: tidy(raw.follow))
        let fields = [("headline", copy.headline, limits.headline), ("deck", copy.deck, limits.deck),
                      ("byline", copy.byline, limits.byline), ("lead", copy.lead, limits.paragraph),
                      ("follow", copy.follow, limits.paragraph)]
        for (name, value, limit) in fields {
            if value.isEmpty { throw Rejection.empty(name) }
            if value.count > limit { throw Rejection.tooLong(name) }
        }
        let all = [copy.headline, copy.deck, copy.byline, copy.lead, copy.follow].joined(separator: "\n")

        for name in brief.forbiddenNames {
            for token in HeadlineBrief.nameTokens(name) where containsWord(token, in: all) {
                throw Rejection.forbiddenName(token)
            }
        }
        // The byline is invented; it must not borrow a suspect's name.
        for name in allSuspectNames {
            for token in HeadlineBrief.nameTokens(name) where containsWord(token, in: copy.byline) {
                throw Rejection.unknownSuspect(token)
            }
        }
        let surname = HeadlineBrief.surname(brief.accusedName)
        guard containsWord(surname, in: copy.headline + "\n" + copy.deck + "\n" + copy.lead) else {
            throw Rejection.accusedMissing
        }
        let facts = brief.factLines.joined(separator: "\n")
        for time in clockTimes(in: all) where !facts.contains(time) {
            throw Rejection.unknownTime(time)
        }
        if brief.outcome != .solved {
            let lower = all.lowercased()
            let claimsSolved = ["confessed", "convicted", "found guilty", "case closed", "brought to justice"]
            if claimsSolved.contains(where: lower.contains) { throw Rejection.wrongOutcome }
        }
        return copy
    }

    static func tidy(_ text: String) -> String {
        var s = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let quotes: Set<Character> = ["\"", "“", "”", "'"]
        while let first = s.first, let last = s.last, s.count >= 2, quotes.contains(first), quotes.contains(last) {
            s = String(s.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        return s
    }

    /// Case-sensitive whole-word match, also matching the all-caps form used in headlines.
    static func containsWord(_ word: String, in text: String) -> Bool {
        let escaped = NSRegularExpression.escapedPattern(for: word)
        let upper = NSRegularExpression.escapedPattern(for: word.uppercased())
        return text.range(of: "\\b(\(escaped)|\(upper))\\b", options: .regularExpression) != nil
    }

    static func clockTimes(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "\\b\\d{1,2}:\\d{2}\\b") else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }
}

/// The templated front page: used in scripted mode and whenever the live copy is rejected.
struct TemplateFrontPageWriter: FrontPageWriting {
    func write(_ brief: HeadlineBrief) async -> FrontPage {
        brief.page(from: Self.copy(for: brief), origin: .template)
    }

    static func copy(for brief: HeadlineBrief) -> FrontPageCopy {
        let surname = HeadlineBrief.surname(brief.accusedName)
        let subject = subjectOf(brief.caseTitle)
        let who = brief.accusedRole.isEmpty ? brief.accusedName : "\(brief.accusedName), \(lowerFirst(brief.accusedRole)),"
        let lies = brief.brokenLies.count
        let liesPhrase = lies == 1 ? "one false account" : "\(spelled(lies)) false accounts"
        let byline = "By Our Crime Correspondent"

        switch brief.outcome {
        case .solved:
            let deck = lies > 0
                ? "Detective's case holds on \(HeadlineBrief.list(brief.established)); \(liesPhrase) collapse under questioning."
                : "Detective's case holds on \(HeadlineBrief.list(brief.established))."
            let lead = "\(who) was named last night as the person behind the disappearance of \(subject). \(brief.motive)"
            var follow = brief.method
            if lies > 0 {
                follow += " Under questioning, \(liesPhrase) gave way."
            }
            return FrontPageCopy(headline: "\(surname) Named in \(titleCase(subject)) Affair", deck: deck,
                                 byline: byline, lead: lead, follow: follow)
        case .rightCulpritWeakCase:
            let missing = brief.missing.isEmpty ? "the key points" : HeadlineBrief.list(brief.missing)
            let deck = "The detective named a suspect, but could not show \(missing)."
            let lead = "\(who) was accused last night over the disappearance of \(subject), but walked out without charge when the detective's case came up short."
            let shown = brief.established.isEmpty
                ? "The proof laid out established nothing beyond suspicion."
                : "The proof laid out established \(HeadlineBrief.list(brief.established)), but no more."
            return FrontPageCopy(headline: "\(surname) Walks Free as \(titleCase(subject)) Case Falls Short", deck: deck,
                                 byline: byline, lead: lead, follow: "\(brief.event) \(shown)")
        case .wrongCulprit:
            let deck = "Accusation collapses; whoever took \(subject) is still at large."
            let lead = "\(who) was accused last night over the disappearance of \(subject), but the accusation did not hold."
            return FrontPageCopy(headline: "Wrong Suspect: \(surname) Cleared, Culprit Still Free", deck: deck,
                                 byline: byline, lead: lead, follow: "\(brief.event) The culprit has not been named.")
        }
    }

    /// "The Halley Lens" -> "the Halley Lens".
    static func subjectOf(_ title: String) -> String {
        title.hasPrefix("The ") ? "the " + title.dropFirst(4) : title
    }

    static func titleCase(_ subject: String) -> String {
        subject.hasPrefix("the ") ? String(subject.dropFirst(4)) : subject
    }

    static func lowerFirst(_ s: String) -> String {
        guard let first = s.first else { return s }
        return first.lowercased() + s.dropFirst()
    }

    static func spelled(_ n: Int) -> String {
        let words = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine"]
        return n < words.count ? words[n] : "\(n)"
    }
}
