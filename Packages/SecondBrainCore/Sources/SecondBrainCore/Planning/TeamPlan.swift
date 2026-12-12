import Foundation

/// A team in the Planner, stored by its id ("stock1", "cap2", "produce", …) so saved plans keep
/// working when a team is renamed. A team's name, hours and area live in `PlannerTeam`.
public struct PlanTeam: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var id: String { rawValue }

    /// Stocking Day 1, and CAP 2 (afternoons, also called Stock 2).
    public static let stock1 = PlanTeam(rawValue: "stock1")
    public static let cap2 = PlanTeam(rawValue: "cap2")

    /// The built-in name, for when the team's details aren't at hand.
    public var title: String { PlannerTeam.builtIn(rawValue)?.name ?? rawValue }
    public var subtitle: String { PlannerTeam.builtIn(rawValue)?.note ?? "" }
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
    /// Their job, like "Stocking 2 TA". Picks which key tasks are offered for their assignment.
    public var job: String
    /// What they're on for the day, like "Throw truck / Breakdown / Pull".
    public var assignment: String
    /// Marked out for this day. No reason is kept.
    public var calledOff: Bool
    /// Pieces of the assignment marked done (at a check-in or the close-out).
    public var finished: [String]
    /// Pieces marked behind at a mid-shift check-in.
    public var behind: [String]
    /// When they left before the end of their shift (minutes, like `start`), if they did. Only "who's
    /// still here": no reason is kept, ever. A call-off wins over it.
    public var leftAt: Int?
    /// Pieces of theirs handed to someone still here after they left early (Cover the rest of their work).
    /// Only these leave their check-in and close-out: someone else's own "Pull" doesn't take theirs.
    public var handedOver: [String]

    public init(id: UUID = UUID(), name: String, start: Int, end: Int, lunchStart: Int? = nil, lunchEnd: Int? = nil,
                job: String = "", assignment: String = "", calledOff: Bool = false, finished: [String] = [], behind: [String] = [],
                leftAt: Int? = nil, handedOver: [String] = []) {
        self.id = id
        self.name = name
        self.start = start
        self.end = max(end, start + 1)
        self.lunchStart = lunchStart
        self.lunchEnd = lunchEnd
        self.job = job
        self.assignment = assignment
        self.calledOff = calledOff
        self.finished = finished
        self.behind = behind
        self.leftAt = leftAt
        self.handedOver = handedOver
    }

    /// When they left early, unless they're marked as called off (a call-off wins).
    public var leftEarlyAt: Int? { calledOff ? nil : leftAt }

    /// When they're off the floor: when they left early, otherwise the end of their shift.
    public var effectiveEnd: Int { leftEarlyAt.map { min(end, max(start, $0)) } ?? end }

    /// Gone early by this time (plan minutes). With no time, any early leave counts: the day is over.
    public func hasLeft(by minute: Int?) -> Bool {
        guard let left = leftEarlyAt else { return false }
        guard let minute else { return true }
        return minute >= left
    }

    /// "Left 7:30 PM", for someone who left early.
    public var leftText: String? { leftEarlyAt.map { "Left " + PlanTime.text($0) } }

    /// The job, or nil when there isn't one.
    public var jobText: String? {
        let trimmed = job.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Plans saved before jobs, assignments, call-offs and leaving early still open.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        start = try c.decode(Int.self, forKey: .start)
        end = try c.decode(Int.self, forKey: .end)
        lunchStart = try c.decodeIfPresent(Int.self, forKey: .lunchStart)
        lunchEnd = try c.decodeIfPresent(Int.self, forKey: .lunchEnd)
        job = try c.decodeIfPresent(String.self, forKey: .job) ?? ""
        assignment = try c.decodeIfPresent(String.self, forKey: .assignment) ?? ""
        calledOff = try c.decodeIfPresent(Bool.self, forKey: .calledOff) ?? false
        finished = try c.decodeIfPresent([String].self, forKey: .finished) ?? []
        behind = try c.decodeIfPresent([String].self, forKey: .behind) ?? []
        leftAt = try c.decodeIfPresent(Int.self, forKey: .leftAt)
        handedOver = try c.decodeIfPresent([String].self, forKey: .handedOver) ?? []
    }

    /// The assignment, or nil when there isn't one.
    public var assignmentText: String? {
        let parts = Self.parts(of: assignment)
        return parts.isEmpty ? nil : parts.joined(separator: " / ")
    }

    /// The pieces of an assignment: "THROW TRUCK/BREAKDOWN" → ["THROW TRUCK", "BREAKDOWN"].
    public static func parts(of assignment: String) -> [String] {
        assignment.split(whereSeparator: { $0 == "/" || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Adds a piece to an assignment, or takes it out if it's already there.
    public static func toggling(_ piece: String, in assignment: String) -> String {
        var parts = parts(of: assignment)
        let key = piece.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return assignment }
        if let index = parts.firstIndex(where: { $0.lowercased() == key }) {
            parts.remove(at: index)
        } else {
            parts.append(piece.trimmingCharacters(in: .whitespaces))
        }
        return parts.joined(separator: " / ")
    }

    public static func contains(_ piece: String, in assignment: String) -> Bool {
        parts(of: assignment).contains { $0.lowercased() == piece.trimmingCharacters(in: .whitespaces).lowercased() }
    }

    /// Adds a piece to an assignment if it isn't there already.
    public static func adding(_ piece: String, to assignment: String) -> String {
        contains(piece, in: assignment) ? assignment : toggling(piece, in: assignment)
    }

    /// Where a piece of the assignment stands.
    public func status(of piece: String) -> PieceStatus {
        let key = piece.lowercased()
        if finished.contains(where: { $0.lowercased() == key }) { return .done }
        if behind.contains(where: { $0.lowercased() == key }) { return .behind }
        return .open
    }

    /// Marks a piece done, behind or neither.
    public mutating func setStatus(_ status: PieceStatus, for piece: String) {
        let key = piece.lowercased()
        finished.removeAll { $0.lowercased() == key }
        behind.removeAll { $0.lowercased() == key }
        switch status {
        case .done: finished.append(piece)
        case .behind: behind.append(piece)
        case .open: break
        }
    }

    /// Pieces of the assignment marked behind.
    public var behindParts: [String] {
        Self.parts(of: assignment).filter { status(of: $0) == .behind }
    }

    /// "1 of 3 done · Pull behind", or nil before anything is marked.
    public var progressText: String? {
        let parts = Self.parts(of: assignment)
        let done = parts.filter { status(of: $0) == .done }.count
        let late = parts.filter { status(of: $0) == .behind }
        guard done > 0 || !late.isEmpty else { return nil }
        var text = done == parts.count ? "All done" : "\(done) of \(parts.count) done"
        if !late.isEmpty { text += " · " + late.joined(separator: ", ") + " behind" }
        return text
    }

    /// Pieces of the assignment marked done, and the ones that aren't.
    public var finishedParts: [String] {
        Self.parts(of: assignment).filter { part in finished.contains { $0.lowercased() == part.lowercased() } }
    }
    public var unfinishedParts: [String] {
        Self.parts(of: assignment).filter { part in !finished.contains { $0.lowercased() == part.lowercased() } }
    }

    public var shiftText: String { PlanTime.range(start, end) }
    public var lunchText: String? {
        guard let lunchStart, let lunchEnd else { return nil }
        return "Lunch " + PlanTime.range(lunchStart, lunchEnd)
    }

    /// On the floor for some of this time (up to when they left, if they left early).
    func overlaps(_ start: Int, _ end: Int) -> Bool { self.start < end && start < effectiveEnd }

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
    /// Work left unfinished on an earlier day, waiting to be handed to someone or dismissed.
    public var carryOver: [CarryOver]
    /// When the day was closed out, if it has been.
    public var closedOutAt: Date?
    /// When you last checked in on the team during the shift.
    public var checkedInAt: Date?

    public init(day: String, team: PlanTeam, people: [RosterEntry] = [], blocks: [TeamBlock] = [],
                carryOver: [CarryOver] = [], closedOutAt: Date? = nil) {
        self.day = day
        self.team = team
        self.people = people
        self.blocks = blocks
        self.carryOver = carryOver
        self.closedOutAt = closedOutAt
    }

    /// Plans saved before close-outs still open.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(String.self, forKey: .day)
        team = try c.decode(PlanTeam.self, forKey: .team)
        people = try c.decodeIfPresent([RosterEntry].self, forKey: .people) ?? []
        blocks = try c.decodeIfPresent([TeamBlock].self, forKey: .blocks) ?? []
        carryOver = try c.decodeIfPresent([CarryOver].self, forKey: .carryOver) ?? []
        closedOutAt = try c.decodeIfPresent(Date.self, forKey: .closedOutAt)
        checkedInAt = try c.decodeIfPresent(Date.self, forKey: .checkedInAt)
    }

    public var key: String { "\(day)|\(team.rawValue)" }
    public var isEmpty: Bool { people.isEmpty && blocks.isEmpty && carryOver.isEmpty }
    public var isClosedOut: Bool { closedOutAt != nil }

    /// The day after a day key.
    public static func nextDayKey(after key: String, calendar: Calendar) -> String? {
        guard let date = date(fromKey: key, calendar: calendar),
              let next = calendar.date(byAdding: .day, value: 1, to: date) else { return nil }
        return dayKey(next, calendar: calendar)
    }

    // MARK: Close-out

    /// People working with an assignment: the ones a close-out asks about.
    public var assigned: [RosterEntry] { working.filter { $0.assignmentText != nil } }

    /// Marks which pieces each person finished. Pieces not in their assignment are ignored;
    /// anyone not listed keeps what they had. What's done is no longer behind.
    public mutating func closeOut(finished: [UUID: [String]], at date: Date) {
        for index in people.indices {
            guard let done = finished[people[index].id] else { continue }
            let parts = RosterEntry.parts(of: people[index].assignment)
            people[index].finished = parts.filter { part in done.contains { $0.lowercased() == part.lowercased() } }
            let doneNow = Set(people[index].finished.map { $0.lowercased() })
            people[index].behind.removeAll { doneNow.contains($0.lowercased()) }
        }
        closedOutAt = date
    }

    /// A mid-shift check-in: where each piece stands for the people listed. Pieces not in their
    /// assignment are ignored; anyone not listed keeps what they had.
    public mutating func checkIn(_ statuses: [UUID: [String: PieceStatus]], at date: Date) {
        for index in people.indices {
            guard let marks = statuses[people[index].id] else { continue }
            for part in RosterEntry.parts(of: people[index].assignment) {
                let status = marks.first { $0.key.lowercased() == part.lowercased() }?.value ?? .open
                people[index].setStatus(status, for: part)
            }
        }
        checkedInAt = date
    }

    /// Everything marked behind, by person. A piece someone who left early handed off isn't theirs any more.
    public var behindNow: [(piece: String, person: String)] {
        working.flatMap { person in
            let tracked = trackedPieces(for: person)
            return person.behindParts.filter { part in tracked.contains { $0.lowercased() == part.lowercased() } }
                .map { (piece: $0, person: person.name) }
        }
    }

    /// Opens a closed-out day again. What was marked done stays marked.
    public mutating func reopen() { closedOutAt = nil }

    /// The pieces nobody finished, as carry-overs for another day. Called-off people are left out.
    /// Someone who left early keeps theirs, except pieces someone still here has taken over (those
    /// are counted once, with the person who has them now).
    public var unfinished: [CarryOver] {
        assigned.flatMap { person in
            let tracked = trackedPieces(for: person)
            return person.unfinishedParts.filter { part in tracked.contains { $0.lowercased() == part.lowercased() } }
                .map { CarryOver(text: $0, person: person.name, fromDay: day) }
        }
    }

    /// Adds carried-over work, leaving out what's already waiting (same piece and person).
    public mutating func carry(_ items: [CarryOver]) {
        for item in items where !carryOver.contains(where: {
            $0.text.lowercased() == item.text.lowercased() && $0.person.lowercased() == item.person.lowercased()
        }) {
            carryOver.append(item)
        }
    }

    /// Takes back carried-over work that's still waiting, when a close-out is changed to say it got done.
    public mutating func uncarry(_ items: [CarryOver]) {
        carryOver.removeAll { waiting in
            items.contains { $0.isSameWork(as: waiting) }
        }
    }

    /// Of `after`, the pieces that weren't already unfinished in `before`: what a changed close-out
    /// should carry, so work already handed out or taken off isn't carried again.
    public static func newlyUnfinished(_ after: [CarryOver], comparedTo before: [CarryOver]) -> [CarryOver] {
        after.filter { item in !before.contains { $0.isSameWork(as: item) } }
    }

    /// Hands carried-over work to someone: it's added to their assignment and leaves the list.
    public mutating func give(_ carryID: UUID, to personID: UUID) {
        guard let item = carryOver.first(where: { $0.id == carryID }),
              let index = people.firstIndex(where: { $0.id == personID }) else { return }
        people[index].assignment = RosterEntry.adding(item.text, to: people[index].assignment)
        carryOver.removeAll { $0.id == carryID }
    }

    /// Takes carried-over work off the list (you dismissed it).
    public mutating func dismiss(_ carryID: UUID) {
        carryOver.removeAll { $0.id == carryID }
    }

    public static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func date(fromKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// By start time, with anyone called off at the end.
    public var orderedPeople: [RosterEntry] {
        people.sorted {
            if $0.calledOff != $1.calledOff { return !$0.calledOff }
            return $0.start != $1.start ? $0.start < $1.start : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Everyone not called off.
    public var working: [RosterEntry] { orderedPeople.filter { !$0.calledOff } }
    public var calledOffPeople: [RosterEntry] { orderedPeople.filter(\.calledOff) }

    /// Pieces to offer when typing an assignment: the ones used most in these plans, then common ones.
    public static func assignmentSuggestions(from plans: [TeamDayPlan], limit: Int = 10) -> [String] {
        var counts: [String: (text: String, count: Int)] = [:]
        for plan in plans {
            for person in plan.people {
                for part in RosterEntry.parts(of: person.assignment) {
                    let key = part.lowercased()
                    let text = counts[key]?.text ?? Self.tidy(part)
                    counts[key] = (text, (counts[key]?.count ?? 0) + 1)
                }
            }
        }
        var result = counts.values.sorted { $0.count != $1.count ? $0.count > $1.count : $0.text < $1.text }.map(\.text)
        for common in commonAssignments where !result.contains(where: { $0.lowercased() == common.lowercased() }) {
            result.append(common)
        }
        return Array(result.prefix(limit))
    }

    public static let commonAssignments = ["Throw truck", "Breakdown", "Pull", "Process", "Zone", "Cleanup", "Backroom", "Bins"]

    /// "THROW TRUCK" → "Throw truck", so suggestions read the same however they were typed.
    static func tidy(_ part: String) -> String {
        guard part == part.uppercased(), part.count > 3 else { return part }
        let lower = part.lowercased()
        return lower.prefix(1).uppercased() + lower.dropFirst()
    }

    public var orderedBlocks: [TeamBlock] {
        blocks.sorted { $0.start != $1.start ? $0.start < $1.start : $0.end < $1.end }
    }

    public func person(_ id: UUID) -> RosterEntry? { people.first { $0.id == id } }

    /// People whose shift overlaps the block. For work and huddles, people whose lunch (from the
    /// schedule, or a lunch or break block they're in) covers the whole block are left out.
    public func onShift(during block: TeamBlock) -> [RosterEntry] {
        orderedPeople.filter { p in
            guard !p.calledOff, p.overlaps(block.start, block.end) else { return false }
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

    /// On shift during a work block or huddle with nothing to do: no area for the block and, in a
    /// work block, no assignment for the day.
    public func unassigned(in block: TeamBlock) -> [RosterEntry] {
        guard block.kind.takesAreas else { return [] }
        return onShift(during: block).filter { area(for: $0.id, in: block) == nil && dayAssignment(for: $0.id, in: block) == nil }
    }

    public func area(for personID: UUID, in block: TeamBlock) -> String? {
        let area = block.assignments.first { $0.personID == personID }?.area.trimmingCharacters(in: .whitespaces)
        return area?.isEmpty == false ? area : nil
    }

    /// In a work block where someone has no area of their own, their assignment for the day.
    public func dayAssignment(for personID: UUID, in block: TeamBlock) -> String? {
        guard block.kind == .work, area(for: personID, in: block) == nil else { return nil }
        return person(personID)?.assignmentText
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
    /// are added. Names match without regard to case, extra spaces, dots or a middle initial (the
    /// Roster screen's "Avery J Stone" is the Schedule screen's "Avery Stone"), like everywhere else.
    @discardableResult
    public mutating func merge(_ imported: [RosterEntry]) -> (added: Int, updated: Int) {
        var added = 0, updated = 0
        for incoming in imported where !AssociateMatch.key(incoming.name).isEmpty {
            let key = AssociateMatch.key(incoming.name)
            if let index = people.firstIndex(where: { AssociateMatch.key($0.name) == key }) {
                people[index].start = incoming.start
                people[index].end = incoming.end
                people[index].lunchStart = incoming.lunchStart
                people[index].lunchEnd = incoming.lunchEnd
                if people[index].jobText == nil, let job = incoming.jobText { people[index].job = job }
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
                      let today = people.first(where: { AssociateMatch.key($0.name) == AssociateMatch.key(name) }),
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
    public func shareText(dateTitle: String, teamName: String? = nil) -> String {
        var lines = ["\(teamName ?? team.title) · \(dateTitle)"]
        if !people.isEmpty {
            lines.append("")
            lines.append("Working")
            for p in working {
                lines.append("• \(p.name) \(p.shiftText)" + (p.lunchText.map { " (\($0.lowercased()))" } ?? "")
                    + (p.leftText.map { " (\($0.lowercased()))" } ?? "")
                    + (p.assignmentText.map { " — \($0)" } ?? ""))
            }
            if !calledOffPeople.isEmpty {
                lines.append("Called off: " + calledOffPeople.map(\.name).joined(separator: ", "))
            }
            if isClosedOut, !unfinished.isEmpty {
                lines.append("Not finished: " + unfinished.map { "\($0.text) (\($0.person))" }.joined(separator: ", "))
            }
        }
        if !carryOver.isEmpty {
            lines.append("")
            lines.append("Left from earlier: " + carryOver.map { "\($0.text) (\($0.person))" }.joined(separator: ", "))
        }
        for block in orderedBlocks {
            lines.append("")
            lines.append("\(block.timeText) · \(block.displayTitle)")
            if block.kind.takesAreas {
                for p in onShift(during: block) {
                    if let area = area(for: p.id, in: block) ?? dayAssignment(for: p.id, in: block) {
                        lines.append("  \(p.name): \(area)")
                    }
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

/// A piece of work left unfinished on an earlier day: "Pull", which Tasha Green had on Thursday.
public struct CarryOver: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var text: String
    /// Who had it.
    public var person: String
    /// The day it was left from, "yyyy-MM-dd".
    public var fromDay: String

    public init(id: UUID = UUID(), text: String, person: String, fromDay: String) {
        self.id = id
        self.text = text
        self.person = person
        self.fromDay = fromDay
    }

    /// The same piece, person and day, whatever the id.
    public func isSameWork(as other: CarryOver) -> Bool {
        text.lowercased() == other.text.lowercased() && person.lowercased() == other.person.lowercased() && fromDay == other.fromDay
    }
}

/// Where a piece of someone's assignment stands during the shift.
public enum PieceStatus: String, Codable, CaseIterable, Sendable {
    case open, done, behind

    /// Tapping a piece goes open → done → behind → open.
    public var next: PieceStatus {
        switch self {
        case .open: return .done
        case .done: return .behind
        case .behind: return .open
        }
    }
}
