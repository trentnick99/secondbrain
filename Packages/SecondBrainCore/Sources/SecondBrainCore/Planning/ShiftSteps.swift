import Foundation

public extension ShiftStart {
    /// Keeps the list short enough to glance at on Home, a widget and the Watch.
    static let maxSteps = 8
    /// Longer names are cut here, so a step fits on one line of a widget.
    static let maxTitleLength = 60

    /// One step on your start-of-shift list: a built-in step (which ticks itself when the app can
    /// tell) or one of your own (which you tick by hand).
    struct StepEntry: Codable, Hashable, Identifiable, Sendable {
        /// A built-in step's name ("huddle"), or a new id for one of your own.
        public var id: String
        /// The built-in step, or nil for one of your own.
        public var builtIn: Step?
        /// Your name for it. Empty means the built-in name.
        public var name: String
        /// Built-in steps you don't use stay on the list, hidden, so you can bring them back.
        public var hidden: Bool

        public init(id: String, builtIn: Step?, name: String = "", hidden: Bool = false) {
            self.id = id
            self.builtIn = builtIn
            self.name = name
            self.hidden = hidden
        }

        public static func builtIn(_ step: Step) -> StepEntry {
            StepEntry(id: step.rawValue, builtIn: step)
        }

        public static func custom(_ name: String, id: String = UUID().uuidString) -> StepEntry {
            StepEntry(id: id, builtIn: nil, name: ShiftStart.cleanTitle(name))
        }

        /// What it's called on Home: your name for it, or the built-in name.
        public var title: String {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? (builtIn?.defaultTitle ?? "") : trimmed
        }

        public var isCustom: Bool { builtIn == nil }

        /// A built-in step you gave your own name.
        public var isRenamed: Bool {
            guard let builtIn else { return false }
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && trimmed != builtIn.defaultTitle
        }

        enum CodingKeys: String, CodingKey { case id, builtIn, name, hidden }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            builtIn = try? c.decodeIfPresent(Step.self, forKey: .builtIn)
            name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
            hidden = (try? c.decodeIfPresent(Bool.self, forKey: .hidden)) ?? false
        }
    }

    /// Your start-of-shift steps, in your order. With no saved list it's the four built-in steps.
    /// Built-in steps are never removed (only hidden), so they can always come back; your own steps
    /// are removed only when you delete them.
    struct StepList: Codable, Equatable, Sendable {
        public var entries: [StepEntry]

        public init(entries: [StepEntry]) {
            self.entries = entries
        }

        enum CodingKeys: String, CodingKey { case entries }

        /// A step this version can't read is skipped, not the whole list.
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            entries = ((try? c.decode([LossyEntry].self, forKey: .entries)) ?? []).compactMap(\.entry)
        }

        private struct LossyEntry: Decodable {
            let entry: StepEntry?
            init(from decoder: Decoder) throws { entry = try? StepEntry(from: decoder) }
        }

        /// The four built-in steps, in the order they usually happen.
        public static let standard = StepList(entries: Step.allCases.map(StepEntry.builtIn))

        /// What shows on Home, the widget and the Watch.
        public var visible: [StepEntry] { entries.filter { !$0.hidden } }

        /// No room for another step until one is hidden or deleted.
        public var isFull: Bool { visible.count >= ShiftStart.maxSteps }

        /// Still the four built-in steps, as they come.
        public var isStandard: Bool { normalized() == .standard }

        public enum AddResult: Equatable, Sendable {
            case added, empty, duplicate, full
        }

        /// The list made whole: each built-in step once (a missing one is added at the end), no
        /// blank or repeated steps of your own, and no built-in name used as your own step's id.
        public func normalized() -> StepList {
            var seen = Set<String>()
            var result: [StepEntry] = []
            for var entry in entries {
                if let step = entry.builtIn {
                    entry.id = step.rawValue
                } else {
                    if entry.title.isEmpty { continue }
                    if Step(rawValue: entry.id) != nil { entry.id = "own-" + entry.id }
                    entry.hidden = false
                }
                guard seen.insert(entry.id).inserted else { continue }
                result.append(entry)
            }
            for step in Step.allCases where !seen.contains(step.rawValue) {
                result.append(.builtIn(step))
            }
            return StepList(entries: result)
        }

        /// True when a step with this name is already on the list (any capitals, hidden ones too).
        public func contains(name: String) -> Bool {
            let key = Self.key(name)
            return !key.isEmpty && entries.contains { Self.key($0.title) == key || ($0.builtIn.map { Self.key($0.defaultTitle) } == key) }
        }

        /// Adds one of your own steps at the end, ticked by hand.
        @discardableResult
        public mutating func add(_ name: String, id: String = UUID().uuidString) -> AddResult {
            let trimmed = ShiftStart.cleanTitle(name)
            guard !trimmed.isEmpty else { return .empty }
            guard !contains(name: trimmed) else { return .duplicate }
            guard !isFull else { return .full }
            entries.append(.custom(trimmed, id: id))
            return .added
        }

        /// Gives a step a new name. An empty name puts a built-in step's own name back; your own
        /// steps keep their name rather than go blank.
        public mutating func rename(_ id: String, to name: String) {
            guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
            let trimmed = ShiftStart.cleanTitle(name)
            if let step = entries[index].builtIn {
                entries[index].name = trimmed == step.defaultTitle ? "" : trimmed
            } else if !trimmed.isEmpty {
                entries[index].name = trimmed
            }
        }

        /// Hides or shows a built-in step. Showing one again needs room on the list; returns false
        /// when there isn't any (or the step is your own, which you delete instead).
        @discardableResult
        public mutating func setHidden(_ id: String, _ hidden: Bool) -> Bool {
            guard let index = entries.firstIndex(where: { $0.id == id }), entries[index].builtIn != nil else { return false }
            if entries[index].hidden == hidden { return true }
            if !hidden && isFull { return false }
            entries[index].hidden = hidden
            return true
        }

        /// Deletes one of your own steps. Built-in steps are hidden instead, never removed.
        public mutating func remove(_ id: String) {
            entries.removeAll { $0.id == id && $0.isCustom }
        }

        /// Moves steps, the way a list's drag handles do.
        public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
            let picked = source.filter { $0 >= 0 && $0 < entries.count }.sorted()
            guard !picked.isEmpty else { return }
            let moving = picked.map { entries[$0] }
            var rest = entries
            for index in picked.reversed() { rest.remove(at: index) }
            let before = picked.filter { $0 < destination }.count
            let target = max(0, min(rest.count, destination - before))
            rest.insert(contentsOf: moving, at: target)
            entries = rest
        }

        /// A saved list. Empty or unreadable means none was saved: the four built-in steps.
        public static func decode(_ json: String) -> StepList {
            guard !json.isEmpty, let data = json.data(using: .utf8),
                  let list = try? JSONDecoder().decode(StepList.self, from: data) else { return .standard }
            return list.normalized()
        }

        public func encoded() -> String {
            (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }

        /// A backup's list next to the phone's: with no list on the phone, the backup's is used.
        /// Otherwise the phone's list is kept, and the backup's own steps that it doesn't have are
        /// added at the end while there's room.
        public static func merged(_ mine: StepList?, with theirs: StepList) -> StepList {
            guard let mine else { return theirs.normalized() }
            var result = mine.normalized()
            for entry in theirs.normalized().entries where entry.isCustom {
                guard !result.entries.contains(where: { $0.id == entry.id }) else { continue }
                result.add(entry.title, id: entry.id)
            }
            return result
        }

        static func key(_ text: String) -> String {
            text.lowercased()
                .replacingOccurrences(of: "\u{2019}", with: "'")
                .split(whereSeparator: { $0.isWhitespace || $0 == "." })
                .joined(separator: " ")
        }
    }

    /// A step's name on one line: trimmed, inner spaces and line breaks squeezed, at most `maxTitleLength`.
    static func cleanTitle(_ name: String) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        return String(words.prefix(maxTitleLength)).trimmingCharacters(in: .whitespaces)
    }

    // MARK: Suggestions

    /// Steps to add with one tap, for the areas you run (primary area first), then a few that suit
    /// anyone. Steps already on your list are left out.
    static func suggestions(for role: UserRole?, excluding list: StepList = .standard, limit: Int = 6) -> [String] {
        var picks: [String] = []
        if role?.role == .storeManager { picks += storeManagerSuggestions }
        for area in role?.areas ?? [] {
            let top = StoreAreas.area(for: area) ?? area
            picks += areaSuggestions[top] ?? []
        }
        picks += generalSuggestions
        var seen = Set<String>()
        return Array(picks.filter { name in
            let key = StepList.key(name)
            return seen.insert(key).inserted && !list.contains(name: name)
        }.prefix(limit))
    }

    /// Short, generic steps by area.
    static let areaSuggestions: [String: [String]] = [
        "Stocking": ["Check what's on the truck", "Walk the backroom", "Check pallet jacks and ladders"],
        "Overnight": ["Check what's on the truck", "Plan the freight by aisle", "Check pallet jacks and ladders"],
        "Fresh": ["Check temp logs", "Check dates and rotate", "Walk the cases and displays"],
        "Food": ["Walk the aisles for empty spots", "Check price changes", "Check what's on the truck"],
        StoreAreas.generalMerchandise: ["Walk the aisles for empty spots", "Check price changes", "Check endcaps and displays"],
        "Fashion": ["Clear the fitting room", "Walk the floor for go-backs", "Check new items to set"],
        "Front End": ["Count the registers", "Plan breaks and lunches", "Check self-checkout is up"],
        "Digital (OPD)": ["Check today's pickup orders", "Check the pickup area", "Check devices are charged"],
        "Asset Protection": ["Walk the doors and exits", "Check the cameras are working", "Check high-theft areas"],
        "Auto Care Center (ACC)": ["Check today's appointments", "Walk the bays for safety", "Check tire stock"]
    ]

    static let storeManagerSuggestions = ["Meet with your coaches", "Walk the store"]

    static let generalSuggestions = ["Check exits and aisles are clear", "Plan breaks and lunches", "Read messages from your manager"]

    // MARK: At a glance

    /// How far along the steps are, for a widget or the Watch: "2 of 5 done · Next: Hold the huddle".
    struct Progress: Equatable, Sendable {
        public let done: Int
        public let total: Int
        /// The first step still to do, in your order.
        public let next: Item?

        public var allDone: Bool { total > 0 && done == total }

        /// "2 of 5 done", "All 5 done", or "No steps on your list".
        public var count: String {
            if total == 0 { return "No steps on your list" }
            return allDone ? "All \(total) done" : "\(done) of \(total) done"
        }

        /// "2 of 5 done · Next: Hold the huddle".
        public var line: String {
            guard let next, !allDone else { return count }
            return "\(count) · Next: \(next.title)"
        }
    }

    static func progress(_ items: [Item]) -> Progress {
        Progress(done: items.filter(\.done).count, total: items.count, next: items.first { !$0.done })
    }

    /// Up to `limit` steps for a small space, in your order: all of them if they fit; otherwise
    /// every step still to do first, then done ones while there's room. `more` is how many are left out.
    static func glance(_ items: [Item], limit: Int) -> (shown: [Item], more: Int) {
        guard limit > 0 else { return ([], items.count) }
        guard items.count > limit else { return (items, 0) }
        let open = items.filter { !$0.done }
        var room = max(0, limit - open.count)
        var keep = Set<String>(open.prefix(limit).map(\.id))
        for item in items where item.done && room > 0 {
            keep.insert(item.id)
            room -= 1
        }
        let shown = items.filter { keep.contains($0.id) }
        return (shown, items.count - shown.count)
    }
}
