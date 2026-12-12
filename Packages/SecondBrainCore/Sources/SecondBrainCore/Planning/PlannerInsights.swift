import Foundation

// MARK: Suggested assignments and repeating a day

extension TeamDayPlan {
    /// The pieces someone has had most often on earlier days (ties go to the most recent), from
    /// these plans. Names match without regard to case, dots or a middle initial.
    public static func usualPieces(for name: String, in plans: [TeamDayPlan], before day: String, limit: Int = 4) -> [String] {
        let key = AssociateMatch.key(name)
        guard !key.isEmpty else { return [] }
        var counts: [String: (text: String, count: Int, last: String)] = [:]
        for plan in plans where plan.day < day {
            for person in plan.people where !person.calledOff && AssociateMatch.key(person.name) == key {
                for part in RosterEntry.parts(of: person.assignment) {
                    let k = part.lowercased()
                    let current = counts[k]
                    counts[k] = (current?.text ?? part, (current?.count ?? 0) + 1, max(current?.last ?? "", plan.day))
                }
            }
        }
        return counts.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : ($0.last != $1.last ? $0.last > $1.last : $0.text < $1.text) }
            .prefix(limit)
            .map(\.text)
    }

    /// The last whole assignment someone had before this day, and that day.
    public static func lastAssignment(for name: String, in plans: [TeamDayPlan], before day: String) -> (text: String, day: String)? {
        let key = AssociateMatch.key(name)
        guard !key.isEmpty else { return nil }
        return plans.filter { $0.day < day }
            .sorted { $0.day > $1.day }
            .lazy
            .compactMap { plan -> (String, String)? in
                guard let person = plan.people.first(where: { !$0.calledOff && AssociateMatch.key($0.name) == key }),
                      let text = person.assignmentText else { return nil }
                return (text, plan.day)
            }
            .first
    }

    /// For each person working without an assignment, the one they had last time (from these plans).
    public func usualAssignments(from plans: [TeamDayPlan]) -> [UUID: String] {
        var result: [UUID: String] = [:]
        for person in working where person.assignmentText == nil {
            if let last = Self.lastAssignment(for: person.name, in: plans.filter { $0.team == team }, before: day) {
                result[person.id] = last.text
            }
        }
        return result
    }

    /// Copies from another day: people and their shift times (anyone not here yet), assignments for
    /// people here without one, and the time blocks with areas for people working both days.
    /// Nothing already set here is changed, except the time blocks when you copy them.
    @discardableResult
    public mutating func copy(from other: TeamDayPlan, people copyPeople: Bool, assignments: Bool, blocks copyBlocks: Bool)
        -> (people: Int, assignments: Int, blocks: Int) {
        var addedPeople = 0, filled = 0
        if copyPeople {
            for person in other.people where !person.calledOff {
                let key = AssociateMatch.key(person.name)
                guard !key.isEmpty, !people.contains(where: { AssociateMatch.key($0.name) == key }) else { continue }
                people.append(RosterEntry(name: person.name, start: person.start, end: person.end,
                                          lunchStart: person.lunchStart, lunchEnd: person.lunchEnd, job: person.job))
                addedPeople += 1
            }
        }
        if assignments {
            for index in people.indices where people[index].assignmentText == nil && !people[index].calledOff {
                let key = AssociateMatch.key(people[index].name)
                if let match = other.people.first(where: { AssociateMatch.key($0.name) == key }), let text = match.assignmentText {
                    people[index].assignment = text
                    filled += 1
                }
            }
        }
        if copyBlocks, !other.blocks.isEmpty {
            self = withBlocks(from: other)
        }
        return (addedPeople, filled, copyBlocks ? other.blocks.count : 0)
    }
}

// MARK: Coverage

/// Something to look at in a day's plan before the shift gets going.
public struct CoverageWarning: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable {
        case noOne, behind, uncovered, idle, lunches, carryOver
        /// From Who can run what: no one working can run a job someone on the day has, who could
        /// step in for a called-off job, and people on a job they aren't marked for.
        case noOneCanRun, canCover, notMarked
        /// From Coverage goals: a job with fewer people working than the team's goal for the day.
        case belowGoal
    }

    public let kind: Kind
    public let text: String
    public var id: String { kind.rawValue + ":" + text }
}

extension TeamDayPlan {
    /// What might be missed: no one working, a job below the team's coverage goal, an every-day key
    /// task nobody has, what Who can run what says (only once it has something marked), people with
    /// nothing to do in a work block, more than half the floor at lunch at once, and carried work waiting.
    /// `minute` is now, in plan minutes: someone who left early stops counting once it's past their
    /// time. With no time, everyone who left early has gone (the day is over).
    public func coverageWarnings(keyTasks: [JobKeyTasks], skills: CrossTraining = CrossTraining(),
                                 goals: [CoverageGoal] = [], at minute: Int? = nil,
                                 calendar: Calendar = Calendar(identifier: .gregorian)) -> [CoverageWarning] {
        var warnings: [CoverageWarning] = []
        let working = self.working
        let here = stillHere(at: minute)

        if working.isEmpty {
            if !people.isEmpty {
                warnings.append(.init(kind: .noOne, text: "Everyone on this day has called off"))
            } else if !blocks.isEmpty || !carryOver.isEmpty {
                warnings.append(.init(kind: .noOne, text: "No one is working yet"))
            }
        }

        // Pieces marked behind at a check-in, until the day is closed out.
        let late = behindNow
        if !isClosedOut, !late.isEmpty {
            warnings.append(.init(kind: .behind, text: "Behind: " + late.map { "\($0.piece) (\($0.person))" }.joined(separator: ", ")))
        }

        // Jobs below the team's coverage goal for the day, until it's closed out. Goals only warn.
        if !isClosedOut {
            for gap in goalShortfalls(goals, at: minute, calendar: calendar) {
                warnings.append(.init(kind: .belowGoal, text: gap.text))
            }
        }

        // Every-day key tasks for the jobs of people still here, that no assignment or area of theirs covers.
        var needed: [String] = []
        for person in here {
            guard let list = JobKeyTasks.list(for: person.job, in: keyTasks) else { continue }
            for task in list.everyDay where !needed.contains(where: { $0.lowercased() == task.lowercased() }) {
                needed.append(task)
            }
        }
        if !needed.isEmpty {
            var covered = Set<String>()
            for person in here { RosterEntry.parts(of: person.assignment).forEach { covered.insert($0.lowercased()) } }
            let hereIDs = Set(here.map(\.id))
            for block in blocks {
                for assignment in block.assignments where hereIDs.contains(assignment.personID) {
                    RosterEntry.parts(of: assignment.area).forEach { covered.insert($0.lowercased()) }
                }
            }
            let missing = needed.filter { !covered.contains($0.lowercased()) }
            if !missing.isEmpty {
                warnings.append(.init(kind: .uncovered, text: "No one on " + missing.joined(separator: ", ")))
            }
        }

        warnings += crossTrainingWarnings(skills: skills, at: minute)

        // People on shift in a work block with no area and no assignment.
        for block in orderedBlocks where block.kind == .work {
            let idle = unassigned(in: block)
            guard !idle.isEmpty else { continue }
            let who = idle.count <= 2 ? idle.map(\.name).joined(separator: " and ") : "\(idle.count) people"
            warnings.append(.init(kind: .idle,
                                  text: "\(block.displayTitle) \(PlanTime.range(block.start, block.end)): \(who) with nothing to do"))
        }

        // More than half the people on shift at lunch at the same time.
        var lunchStarts = Set<Int>()
        for person in working { if let start = person.lunchStart { lunchStarts.insert(start) } }
        for minute in lunchStarts.sorted() {
            let onShift = working.filter { $0.start <= minute && minute < $0.effectiveEnd }
            let atLunch = onShift.filter { ($0.lunchStart ?? .max) <= minute && minute < ($0.lunchEnd ?? .min) }
            guard onShift.count >= 3, atLunch.count * 2 > onShift.count else { continue }
            let end = atLunch.compactMap(\.lunchEnd).min() ?? minute + 60
            warnings.append(.init(kind: .lunches,
                                  text: "\(PlanTime.range(minute, end)): \(atLunch.count) of \(onShift.count) at lunch at once"))
        }

        if !carryOver.isEmpty {
            let count = carryOver.count
            warnings.append(.init(kind: .carryOver, text: "\(count) left from earlier to hand out"))
        }
        return warnings
    }
}

// MARK: Summaries

/// A team's day at a glance, for All teams today and the week view.
public struct TeamDaySummary: Hashable, Sendable {
    public let working: Int
    public let calledOff: Int
    public let carried: Int
    public let warnings: [CoverageWarning]
    public let closedOut: Bool
    public let planned: Bool
    /// Pieces done and behind so far, from check-ins.
    public let progress: DayProgress
}

extension TeamDayPlan {
    public func summary(keyTasks: [JobKeyTasks], skills: CrossTraining = CrossTraining(),
                        goals: [CoverageGoal] = [], at minute: Int? = nil) -> TeamDaySummary {
        TeamDaySummary(working: working.count, calledOff: calledOffPeople.count, carried: carryOver.count,
                       warnings: coverageWarnings(keyTasks: keyTasks, skills: skills, goals: goals, at: minute), closedOut: isClosedOut,
                       planned: !people.isEmpty, progress: progress)
    }
}

// MARK: Progress

/// How the day's assignments stand: pieces marked done and behind, out of all the pieces people
/// working have.
public struct DayProgress: Hashable, Sendable {
    public let done: Int
    public let behind: Int
    public let total: Int

    public init(done: Int, behind: Int, total: Int) {
        self.done = done
        self.behind = behind
        self.total = total
    }

    /// "4 of 11 done · 2 behind", "All 11 done", or nil before anything is marked.
    public var text: String? {
        guard total > 0, done > 0 || behind > 0 else { return nil }
        var text = done == total ? "All \(total) done" : "\(done) of \(total) done"
        if behind > 0 { text += " · \(behind) behind" }
        return text
    }
}

extension TeamDayPlan {
    /// Pieces done and behind so far, for everyone working with an assignment. A piece someone took
    /// over after a person left early is counted once, with whoever has it now.
    public var progress: DayProgress {
        var done = 0, behind = 0, total = 0
        for person in assigned {
            for part in trackedPieces(for: person) {
                total += 1
                switch person.status(of: part) {
                case .done: done += 1
                case .behind: behind += 1
                case .open: break
                }
            }
        }
        return DayProgress(done: done, behind: behind, total: total)
    }

    /// Gives a task to several people at once: each piece ("Zone", or "Zone / Cleanup") is added to
    /// their assignment if they don't have it. Called-off people and unknown ids are left out.
    /// Returns how many people got something new.
    @discardableResult
    public mutating func give(piece text: String, to personIDs: [UUID]) -> Int {
        let pieces = RosterEntry.parts(of: text)
        guard !pieces.isEmpty else { return 0 }
        var changed = 0
        for index in people.indices where personIDs.contains(people[index].id) && !people[index].calledOff {
            let before = people[index].assignment
            for piece in pieces {
                people[index].assignment = RosterEntry.adding(piece, to: people[index].assignment)
            }
            if people[index].assignment != before { changed += 1 }
        }
        return changed
    }
}

/// A week of days for each team: how many are working, and the days that look short next to the
/// team's usual headcount.
public enum WeekOverview {
    public struct Cell: Hashable, Sendable, Identifiable {
        public let teamID: String
        public let name: String
        public let working: Int
        public let calledOff: Int
        public let planned: Bool
        /// Fewer than about 80% of the team's usual headcount.
        public let isShort: Bool
        /// Jobs below the team's coverage goals that day, from the people planned (call-offs left out).
        public var goalGaps: [GoalShortfall] = []
        public var id: String { teamID }
    }

    public struct Day: Hashable, Sendable, Identifiable {
        public let key: String
        public let date: Date
        public let cells: [Cell]
        public var id: String { key }
    }

    /// With `goals`, each planned day also lists jobs below the team's coverage goals for that weekday,
    /// so you see it before the day comes.
    public static func build(teams: [PlannerTeam], plans: [TeamDayPlan], start: Date, days: Int = 7, calendar: Calendar,
                             goals: CoverageGoals = CoverageGoals()) -> [Day] {
        var usual: [String: Int] = [:]
        for team in teams {
            let counts = plans.filter { $0.team == team.team && !$0.people.isEmpty }.map(\.working.count)
            if let typical = typical(counts) { usual[team.id] = typical }
        }
        let first = calendar.startOfDay(for: start)
        return (0..<days).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: first) else { return nil }
            let key = TeamDayPlan.dayKey(date, calendar: calendar)
            let cells = teams.map { team -> Cell in
                let plan = plans.first { $0.day == key && $0.team == team.team }
                let working = plan?.working.count ?? 0
                let planned = !(plan?.people.isEmpty ?? true)
                let typical = usual[team.id] ?? 0
                let short = planned && typical >= 3 && Double(working) < Double(typical) * 0.8
                let gaps = plan?.goalShortfalls(goals.goals(for: team.id), calendar: calendar) ?? []
                return Cell(teamID: team.id, name: team.name, working: working, calledOff: plan?.calledOffPeople.count ?? 0,
                            planned: planned, isShort: short, goalGaps: gaps)
            }
            return Day(key: key, date: date, cells: cells)
        }
    }

    /// The middle headcount of the days planned (the lower middle for an even count).
    static func typical(_ counts: [Int]) -> Int? {
        guard !counts.isEmpty else { return nil }
        let sorted = counts.sorted()
        return sorted[(sorted.count - 1) / 2]
    }
}

// MARK: Planner now (Lock Screen and Watch)

/// A day's plan as dated blocks with who's on what in each, for the Lock Screen widget and the Watch.
public enum PlannerNow {
    public struct Block: Codable, Hashable, Sendable {
        public var team: String
        public var title: String
        public var start: Date
        public var end: Date
        /// "Tasha G.: Throw truck", or the names on a lunch or break.
        public var lines: [String]

        public init(team: String, title: String, start: Date, end: Date, lines: [String]) {
            self.team = team
            self.title = title
            self.start = start
            self.end = end
            self.lines = lines
        }
    }

    /// The day's blocks. With no time blocks, one block for the whole day from people's assignments
    /// (split where someone left early, so they drop off from then on). Someone who left early isn't
    /// in a block that starts after they left.
    public static func blocks(name: String, plan: TeamDayPlan, calendar: Calendar) -> [Block] {
        guard let day = TeamDayPlan.date(fromKey: plan.day, calendar: calendar) else { return [] }
        func at(_ minutes: Int) -> Date { day.addingTimeInterval(TimeInterval(minutes * 60)) }
        let working = plan.working
        if plan.blocks.isEmpty {
            guard let start = working.map(\.start).min(), let end = working.map(\.end).max() else { return [] }
            let cuts = Set(working.compactMap(\.leftEarlyAt).filter { $0 > start && $0 < end }).sorted()
            let edges = [start] + cuts + [end]
            return zip(edges, edges.dropFirst()).map { from, to in
                let lines = working.filter { !$0.hasLeft(by: from) }
                    .map { "\(shortName($0.name)): \($0.assignmentText ?? "no assignment yet")" }
                return Block(team: name, title: "Shift", start: at(from), end: at(to), lines: lines)
            }
        }
        return plan.orderedBlocks.map { block in
            let lines: [String]
            if block.kind.takesAreas {
                lines = plan.onShift(during: block).map { person in
                    let doing = plan.area(for: person.id, in: block) ?? plan.dayAssignment(for: person.id, in: block)
                    return doing.map { "\(shortName(person.name)): \($0)" } ?? shortName(person.name)
                }
            } else {
                // Lunches and breaks: whoever's lunch falls in it, or who you put in it.
                let named = Set(block.assignments.map(\.personID))
                let names = working.filter { person in
                    if person.hasLeft(by: block.start) { return false }
                    if named.contains(person.id) { return true }
                    guard let start = person.lunchStart, let end = person.lunchEnd else { return false }
                    return start < block.end && block.start < end
                }.map { shortName($0.name) }
                lines = names.isEmpty ? [] : [names.joined(separator: ", ")]
            }
            return Block(team: name, title: block.displayTitle, start: at(block.start), end: at(block.end), lines: lines)
        }
    }

    /// The block going on at `date`, if any.
    public static func current(_ blocks: [Block], at date: Date) -> Block? {
        blocks.first { $0.start <= date && date < $0.end }
    }

    /// The next block to start after `date`.
    public static func next(_ blocks: [Block], after date: Date) -> Block? {
        blocks.filter { $0.start > date }.min { $0.start < $1.start }
    }

    /// "Tasha Green" → "Tasha G."; one name stays as it is.
    public static func shortName(_ name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        guard words.count >= 2, let last = words.last?.first else { return name }
        return "\(words[0]) \(last)."
    }
}
