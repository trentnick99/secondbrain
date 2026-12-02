import Foundation

/// The two teams a stocking coach plans: Stocking 1 (days, "Stocking Day 1") and CAP 2 (afternoons,
/// also called Stock 2).
public enum PlanTeam: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case stock1, cap2

    public var id: String { rawValue }
    public var title: String { self == .stock1 ? "Stock 1" : "CAP 2" }
    public var subtitle: String { self == .stock1 ? "Stocking Day 1" : "Also called Stock 2" }
}

/// Times in a plan are minutes from midnight of the plan's day. A shift or block that runs past
/// midnight keeps counting (2:00 AM the next morning is 1,560), so overnight work sorts correctly.
public enum PlanTime {
    public static func text(_ minutes: Int) -> String {
        let clock = ((minutes % 1440) + 1440) % 1440
        let hour = clock / 60, minute = clock % 60
        let suffix = hour < 12 ? "AM" : "PM"
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        return minute == 0 ? "\(h12):00 \(suffix)" : String(format: "%d:%02d %@", h12, minute, suffix)
    }

    /// "2:00–4:00 PM" when both are in the same half of the day, otherwise "10:00 PM–2:00 AM".
    public static func range(_ start: Int, _ end: Int) -> String {
        let a = text(start), b = text(end)
        let sameHalf = ((start % 1440) < 720) == ((end % 1440) < 720) && end - start < 720
        if sameHalf, let space = a.lastIndex(of: " ") { return String(a[..<space]) + "–" + b }
        return a + "–" + b
    }
}

public struct RosterEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var start: Int
    public var end: Int
    public var lunchStart: Int?
    public var lunchEnd: Int?

    public init(id: UUID = UUID(), name: String, start: Int, end: Int, lunchStart: Int? = nil, lunchEnd: Int? = nil) {
        self.id = id
        self.name = name
        self.start = start
        self.end = max(end, start + 1)
        self.lunchStart = lunchStart
        self.lunchEnd = lunchEnd
    }

    public var shiftText: String { PlanTime.range(start, end) }
    public var lunchText: String? {
        guard let lunchStart, let lunchEnd else { return nil }
        return "Lunch " + PlanTime.range(lunchStart, lunchEnd)
    }

    func overlaps(_ start: Int, _ end: Int) -> Bool { self.start < end && start < self.end }

    func atLunch(for start: Int, _ end: Int) -> Bool {
        guard let lunchStart, let lunchEnd else { return false }
        return lunchStart <= start && end <= lunchEnd
    }
}

public enum TeamBlockKind: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case work, huddle, breaks, lunch

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .work: return "Work"
        case .huddle: return "Huddle"
        case .breaks: return "Breaks"
        case .lunch: return "Lunches"
        }
    }
    public var systemImage: String {
        switch self {
        case .work: return "shippingbox"
        case .huddle: return "person.3"
        case .breaks: return "cup.and.saucer"
        case .lunch: return "fork.knife"
        }
    }
    /// Work and huddles assign people to areas; breaks and lunches pick who's off the floor.
    public var takesAreas: Bool { self == .work || self == .huddle }
}

public struct TeamAssignment: Codable, Hashable, Sendable {
    public var personID: UUID
    public var area: String

    public init(personID: UUID, area: String) {
        self.personID = personID
        self.area = area
    }
}

public struct TeamBlock: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var start: Int
    public var end: Int
    public var title: String
    public var kind: TeamBlockKind
    public var assignments: [TeamAssignment]

    public init(id: UUID = UUID(), start: Int, end: Int, title: String, kind: TeamBlockKind = .work, assignments: [TeamAssignment] = []) {
        self.id = id
        self.start = start
        self.end = max(end, start + 1)
        self.title = title
        self.kind = kind
        self.assignments = assignments
    }

    public var timeText: String { PlanTime.range(start, end) }
    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? kind.title : trimmed
    }
}

/// One team's plan for one day: who's working, and the day in time blocks with who's on what.
public struct TeamDayPlan: Codable, Hashable, Sendable {
    public var day: String
    public var team: PlanTeam
    public var people: [RosterEntry]
    public var blocks: [TeamBlock]

    public init(day: String, team: PlanTeam, people: [RosterEntry] = [], blocks: [TeamBlock] = []) {
        self.day = day
        self.team = team
        self.people = people
        self.blocks = blocks
    }

    public var key: String { "\(day)|\(team.rawValue)" }
    public var isEmpty: Bool { people.isEmpty && blocks.isEmpty }

    public static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func date(fromKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    public var orderedPeople: [RosterEntry] {
        people.sorted { $0.start != $1.start ? $0.start < $1.start : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public var orderedBlocks: [TeamBlock] {
        blocks.sorted { $0.start != $1.start ? $0.start < $1.start : $0.end < $1.end }
    }

    public func person(_ id: UUID) -> RosterEntry? { people.first { $0.id == id } }

    /// People whose shift overlaps the block. For work and huddles, people whose lunch (from the
    /// schedule, or a lunch or break block they're in) covers the whole block are left out.
    public func onShift(during block: TeamBlock) -> [RosterEntry] {
        orderedPeople.filter { p in
            guard p.overlaps(block.start, block.end) else { return false }
            guard block.kind.takesAreas else { return true }
            if p.atLunch(for: block.start, block.end) { return false }
            return !blocks.contains { other in
                !other.kind.takesAreas && other.start <= block.start && block.end <= other.end
                    && other.assignments.contains { $0.personID == p.id }
            }
        }
    }

    /// Who a block is for: on shift for work and huddles; for breaks and lunches, the people picked
    /// (everyone on shift when nobody is picked).
    public func people(in block: TeamBlock) -> [RosterEntry] {
        let working = onShift(during: block)
        guard !block.kind.takesAreas else { return working }
        let picked = Set(block.assignments.map(\.personID))
        return picked.isEmpty ? working : working.filter { picked.contains($0.id) }
    }

    /// On shift during a work block or huddle but not given an area.
    public func unassigned(in block: TeamBlock) -> [RosterEntry] {
        guard block.kind.takesAreas else { return [] }
        let assigned = Set(block.assignments.filter { !$0.area.trimmingCharacters(in: .whitespaces).isEmpty }.map(\.personID))
        return onShift(during: block).filter { !assigned.contains($0.id) }
    }

    public func area(for personID: UUID, in block: TeamBlock) -> String? {
        let area = block.assignments.first { $0.personID == personID }?.area.trimmingCharacters(in: .whitespaces)
        return area?.isEmpty == false ? area : nil
    }

    /// A clock time chosen in a picker, placed in the plan's day: for an overnight team, 3:00 AM
    /// belongs to the morning after the shift starts.
    public func placing(clockMinutes: Int) -> Int {
        guard let earliest = people.map(\.start).min() ?? blocks.map(\.start).min() else { return clockMinutes }
        let clock = ((clockMinutes % 1440) + 1440) % 1440
        return clock < earliest - 240 ? clock + 1440 : clock
    }

    /// Where a new block should start: after the last block, or when the first shift starts.
    public func nextBlockStart() -> Int {
        if let last = orderedBlocks.last { return last.end }
        return people.map(\.start).min() ?? 9 * 60
    }

    /// Adds people from an import. A name already in the plan gets the imported times; new names
    /// are added. Names match without regard to case or extra spaces.
    @discardableResult
    public mutating func merge(_ imported: [RosterEntry]) -> (added: Int, updated: Int) {
        var added = 0, updated = 0
        for incoming in imported where !Self.normalized(incoming.name).isEmpty {
            if let index = people.firstIndex(where: { Self.normalized($0.name) == Self.normalized(incoming.name) }) {
                people[index].start = incoming.start
                people[index].end = incoming.end
                people[index].lunchStart = incoming.lunchStart
                people[index].lunchEnd = incoming.lunchEnd
                updated += 1
            } else {
                people.append(incoming)
                added += 1
            }
        }
        return (added, updated)
    }

    /// Takes the blocks from another day. Areas come along for people with the same name who are
    /// working today; everyone else starts unassigned.
    public func withBlocks(from other: TeamDayPlan) -> TeamDayPlan {
        var copy = self
        copy.blocks = other.orderedBlocks.map { block in
            var fresh = TeamBlock(start: block.start, end: block.end, title: block.title, kind: block.kind)
            for assignment in block.assignments {
                guard let name = other.person(assignment.personID)?.name,
                      let today = people.first(where: { Self.normalized($0.name) == Self.normalized(name) }),
                      today.overlaps(block.start, block.end) else { continue }
                fresh.assignments.append(TeamAssignment(personID: today.id, area: assignment.area))
            }
            return fresh
        }
        return copy
    }

    /// Removes a person and their areas.
    public mutating func remove(personID: UUID) {
        people.removeAll { $0.id == personID }
        for index in blocks.indices { blocks[index].assignments.removeAll { $0.personID == personID } }
    }

    /// Plain text to send to team leads.
    public func shareText(dateTitle: String) -> String {
        var lines = ["\(team.title) · \(dateTitle)"]
        if !people.isEmpty {
            lines.append("")
            lines.append("Working")
            for p in orderedPeople {
                lines.append("• \(p.name) \(p.shiftText)" + (p.lunchText.map { " (\($0.lowercased()))" } ?? ""))
            }
        }
        for block in orderedBlocks {
            lines.append("")
            lines.append("\(block.timeText) · \(block.displayTitle)")
            if block.kind.takesAreas {
                for p in onShift(during: block) {
                    if let area = area(for: p.id, in: block) { lines.append("  \(p.name): \(area)") }
                }
                let open = unassigned(in: block)
                if !open.isEmpty { lines.append("  Not assigned: " + open.map(\.name).joined(separator: ", ")) }
            } else {
                let names = people(in: block).map(\.name)
                if !names.isEmpty { lines.append("  " + names.joined(separator: ", ")) }
            }
        }
        return lines.joined(separator: "\n")
    }

    static func normalized(_ name: String) -> String {
        name.lowercased().split(whereSeparator: { $0 == " " || $0 == "." }).joined(separator: " ")
    }
}
