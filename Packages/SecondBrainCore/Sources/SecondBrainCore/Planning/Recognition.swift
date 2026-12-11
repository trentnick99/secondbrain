import Foundation

/// One shout-out: who, a short why, and the day it was given. Positive recognition only; it is never
/// a place for coaching, attendance or anything personal.
public struct ShoutOut: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var why: String
    public var date: Date

    public init(id: UUID = UUID(), name: String, why: String = "", date: Date) {
        self.id = id
        self.name = name
        self.why = why
        self.date = date
    }
}

/// The recognition log: shout-outs saved from the huddle (or added by hand), who has had one
/// lately, and who on today's team hasn't. Built-in rules only; nothing is guessed.
public enum Recognition {
    /// "A while": two weeks without a shout-out.
    public static let lateDays = 14

    /// A typed shout-out line split into who and why, for the person to check before it's saved.
    /// `name` is empty when the line doesn't say who, so the person fills it in.
    public struct Draft: Hashable, Sendable {
        public var name: String
        public var why: String

        public init(name: String, why: String) {
            self.name = name
            self.why = why
        }
    }

    /// Someone on today's team who hasn't had a shout-out in a while. `lastDate` is nil when they've
    /// never had one.
    public struct Nudge: Hashable, Identifiable, Sendable {
        public let name: String
        public let lastDate: Date?
        public let daysSince: Int?
        public var id: String { name }

        public init(name: String, lastDate: Date?, daysSince: Int?) {
            self.name = name
            self.lastDate = lastDate
            self.daysSince = daysSince
        }
    }

    /// One person's tally in the log.
    public struct PersonSummary: Hashable, Identifiable, Sendable {
        public let name: String
        public let count: Int
        public let lastDate: Date
        public var id: String { name }
    }

    // MARK: Reading typed lines

    private static let leadIns = [
        "big shout-out to", "big shout out to", "big shoutout to", "shout-out to", "shout out to", "shoutout to",
        "big thanks to", "thanks to", "thank you to", "thank you", "thanks", "kudos to", "props to", "great job"
    ]
    private static let separators = [" - ", " – ", " — ", ": ", ", "]

    /// Every non-empty line of the huddle's shout-outs box, read as who and why.
    public static func drafts(from text: String, knownNames: [String] = []) -> [Draft] {
        text.components(separatedBy: .newlines).compactMap { draft(fromLine: $0, knownNames: knownNames) }
    }

    /// "Dana - crushed the frozen truck", "Dana: great zoning", "Shout-out to Dana for helping Luis",
    /// or "Dana crushed the truck" when Dana is on the team. A line that doesn't say who keeps all of
    /// its text as the why, with no name.
    public static func draft(fromLine raw: String, knownNames: [String] = []) -> Draft? {
        var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = line.first, "•-*–—·".contains(first) {
            line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        guard !line.isEmpty else { return nil }

        var body = line
        var leadText = ""
        let lower = line.lowercased()
        if let lead = leadIns.first(where: { lower.hasPrefix($0 + " ") || lower.hasPrefix($0 + ",") }) {
            leadText = String(line.prefix(lead.count))
            body = String(line.dropFirst(lead.count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
        }

        // A known name at the start wins: "Dana crushed the truck".
        if let known = knownName(atStartOf: body, knownNames: knownNames) {
            let why = cleanWhy(String(body.dropFirst(known.matched.count)))
            return Draft(name: known.name, why: why.contains(where: \.isLetter) ? why : cleanWhy(leadText))
        }
        // Just a name: "Dana", or "Great job Dana".
        let bare = body.trimmingCharacters(in: CharacterSet(charactersIn: "!.-–—:,").union(.whitespaces))
        if looksLikeName(bare) {
            return Draft(name: bare, why: cleanWhy(leadText))
        }
        // "Dana - why", "Dana: why", "Dana, why".
        for separator in separators {
            guard let range = body.range(of: separator) else { continue }
            let left = String(body[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if looksLikeName(left) {
                return Draft(name: left, why: cleanWhy(String(body[range.upperBound...])))
            }
        }
        // "Marcus for covering lunches".
        if let range = body.range(of: " for ") {
            let left = String(body[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if looksLikeName(left) {
                return Draft(name: left, why: cleanWhy(String(body[range.lowerBound...])))
            }
        }
        return Draft(name: "", why: line)
    }

    /// Words that start a shout-out line but aren't anyone's name.
    private static let notNames: Set<String> = [
        "team", "everyone", "everybody", "all", "crew", "thanks", "thank", "great", "nice", "awesome", "kudos",
        "props", "huge", "big", "shout", "today", "yesterday", "tonight"
    ]

    /// One to three words, each starting with a capital letter: "Dana", "Luis O.", "Keisha Brown".
    static func looksLikeName(_ text: String) -> Bool {
        let words = text.split(separator: " ")
        guard (1...3).contains(words.count), !notNames.contains(words[0].lowercased()) else { return false }
        return words.allSatisfy { word in
            guard let first = word.first, first.isLetter, first.isUppercase else { return false }
            return word.allSatisfy { $0.isLetter || $0 == "." || $0 == "'" || $0 == "-" }
        }
    }

    /// The known person named at the start of a line: their full name, or their first name when only
    /// one known person has it. Returns the name to keep and the text it matched.
    static func knownName(atStartOf text: String, knownNames: [String]) -> (name: String, matched: String)? {
        let lower = text.lowercased()
        let names = uniqueNames(knownNames)
        func starts(_ prefix: String) -> Bool {
            guard !prefix.isEmpty, lower.hasPrefix(prefix.lowercased()) else { return false }
            let after = lower.dropFirst(prefix.count)
            return after.first.map { !$0.isLetter } ?? true
        }
        if let full = names.filter({ starts($0) }).max(by: { $0.count < $1.count }) {
            return (full, String(text.prefix(full.count)))
        }
        let byFirst = Dictionary(grouping: names) { firstName($0).lowercased() }
        for (first, people) in byFirst where people.count == 1 && !first.isEmpty && starts(first) {
            return (people[0], String(text.prefix(first.count)))
        }
        return nil
    }

    /// "for helping Luis!" → "Helping Luis!"; leading dashes, colons and "for" are dropped.
    static func cleanWhy(_ text: String) -> String {
        var why = text.trimmingCharacters(in: CharacterSet(charactersIn: " -–—:,").union(.whitespaces))
        if why.lowercased().hasPrefix("for ") { why = String(why.dropFirst(4)) }
        guard let first = why.first else { return "" }
        return first.uppercased() + why.dropFirst()
    }

    // MARK: Names

    /// Same person: the same name ignoring case, dots and a middle initial, or a lone first name and a
    /// full name with that first name ("Dana" and "Dana Reyes").
    public static func sameName(_ a: String, _ b: String) -> Bool {
        let ka = AssociateMatch.key(a)
        let kb = AssociateMatch.key(b)
        guard !ka.isEmpty, !kb.isEmpty else { return false }
        if ka == kb { return true }
        let wa = ka.split(separator: " ")
        let wb = kb.split(separator: " ")
        if wa.count == 1 { return wb.first == wa.first }
        if wb.count == 1 { return wa.first == wb.first }
        return false
    }

    static func firstName(_ name: String) -> String {
        name.split(separator: " ").first.map(String.init) ?? name
    }

    /// Names without blanks or repeats, in their first-seen order.
    static func uniqueNames(_ names: [String]) -> [String] {
        var seen = Set<String>()
        return names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert(AssociateMatch.key($0)).inserted }
    }

    // MARK: Reading the log

    /// Newest first.
    public static func recent(_ log: [ShoutOut], limit: Int = .max) -> [ShoutOut] {
        Array(log.sorted { $0.date > $1.date }.prefix(limit))
    }

    /// One person's shout-outs, newest first.
    public static func entries(for name: String, in log: [ShoutOut]) -> [ShoutOut] {
        recent(log.filter { sameName($0.name, name) })
    }

    /// Everyone in the log with how many shout-outs and the latest one, most recent first.
    public static func people(in log: [ShoutOut]) -> [PersonSummary] {
        var groups: [(name: String, items: [ShoutOut])] = []
        for item in recent(log) {
            if let index = groups.firstIndex(where: { AssociateMatch.key($0.name) == AssociateMatch.key(item.name) }) {
                groups[index].items.append(item)
            } else {
                groups.append((item.name, [item]))
            }
        }
        return groups.map { PersonSummary(name: $0.name, count: $0.items.count, lastDate: $0.items[0].date) }
    }

    /// People on today's team who haven't had a shout-out in `days` days: those who never have first,
    /// then the longest ago. Empty while the log is empty, since there's nothing to go on yet.
    public static func notRecognizedLately(team: [String], log: [ShoutOut], now: Date, calendar: Calendar,
                                           days: Int = lateDays, limit: Int = 5) -> [Nudge] {
        guard !log.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)
        let nudges: [Nudge] = uniqueNames(team).compactMap { name in
            guard let last = entries(for: name, in: log).first else {
                return Nudge(name: name, lastDate: nil, daysSince: nil)
            }
            let since = calendar.dateComponents([.day], from: calendar.startOfDay(for: last.date), to: today).day ?? 0
            return since >= days ? Nudge(name: name, lastDate: last.date, daysSince: since) : nil
        }
        return Array(nudges.sorted { a, b in
            switch (a.daysSince, b.daysSince) {
            case (nil, nil): return false
            case (nil, _): return true
            case (_, nil): return false
            case let (x?, y?): return x > y
            }
        }.prefix(limit))
    }

    /// Shout-outs given from `start` up to (not including) `end`, newest first.
    public static func between(_ start: Date, _ end: Date, in log: [ShoutOut]) -> [ShoutOut] {
        recent(log.filter { $0.date >= start && $0.date < end })
    }

    /// "6 shout-outs to 4 people", "1 shout-out to Dana".
    public static func summary(_ items: [ShoutOut]) -> String {
        guard !items.isEmpty else { return "No shout-outs yet" }
        let people = Recognition.people(in: items)
        let count = "\(items.count) shout-out\(items.count == 1 ? "" : "s")"
        return people.count == 1 ? "\(count) to \(people[0].name)" : "\(count) to \(people.count) people"
    }

    /// Shout-outs as plain text to send the team or your team leads, oldest first so it reads like the week.
    public static func shareText(_ items: [ShoutOut], heading: String) -> String {
        let lines = items.sorted { $0.date < $1.date }.map { item -> String in
            let why = item.why.trimmingCharacters(in: .whitespacesAndNewlines)
            return "• " + item.name + (why.isEmpty ? "" : ": " + why)
        }
        return ([heading] + (lines.isEmpty ? ["No shout-outs yet."] : lines) + ["Thank you all!"]).joined(separator: "\n")
    }

    /// "No shout-out yet", "Last one 5 days ago", "Last one 3 weeks ago".
    public static func sinceText(_ nudge: Nudge) -> String {
        guard let days = nudge.daysSince else { return "No shout-out yet" }
        if days < 14 { return "Last one \(days) day\(days == 1 ? "" : "s") ago" }
        if days < 60 { return "Last one \(days / 7) weeks ago" }
        return "Last one \(days / 30) months ago"
    }

    // MARK: Changing the log

    /// Adds shout-outs with a name, skipping any already logged for the same person, why and day, so
    /// saving a huddle twice doesn't count anyone twice. Names and whys are trimmed; nothing else changes.
    public static func adding(_ new: [ShoutOut], to log: [ShoutOut], calendar: Calendar) -> [ShoutOut] {
        var result = log
        for item in new {
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let why = item.why.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let duplicate = result.contains { old in
                AssociateMatch.key(old.name) == AssociateMatch.key(name)
                    && old.why.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == why.lowercased()
                    && calendar.isDate(old.date, inSameDayAs: item.date)
            }
            guard !duplicate else { continue }
            result.append(ShoutOut(id: item.id, name: name, why: why, date: item.date))
        }
        return result
    }

    /// Restoring a backup: shout-outs the phone doesn't have (by id) are added; nothing is removed.
    public static func merged(_ mine: [ShoutOut], with theirs: [ShoutOut]) -> [ShoutOut] {
        let kept = Set(mine.map(\.id))
        return mine + theirs.filter { !kept.contains($0.id) && !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}
