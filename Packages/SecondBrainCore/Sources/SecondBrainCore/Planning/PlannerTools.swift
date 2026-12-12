import Foundation

// MARK: Plan the day

/// A suggested assignment for someone working without one, and why.
public struct AssignmentProposal: Hashable, Sendable, Identifiable {
    public let personID: UUID
    public let name: String
    public var pieces: [String]
    /// "Usual", "Covers Zone", "From Stocking 2 TA's key tasks"…
    public var reasons: [String]

    public var id: UUID { personID }
    public var text: String { pieces.joined(separator: " / ") }
}

extension TeamDayPlan {
    /// Suggests an assignment for everyone working without one, without changing anyone who has one:
    /// first what each person had last time, then every starred key task nobody has yet (to someone
    /// with that job who's done it most, then whoever has the least so far; with no one in that job,
    /// to someone marked under Who can run what as able to run it, and never to someone the board
    /// says can't if anyone else can take it), then key tasks from their job for anyone still
    /// without, spreading the pieces around. Nothing is saved; you review the suggestions first.
    public func proposals(keyTasks: [JobKeyTasks], history: [TeamDayPlan],
                          skills: CrossTraining = CrossTraining()) -> [AssignmentProposal] {
        let earlier = history.filter { $0.team == team && $0.day < day }
        // Not someone who left early: there's nothing left of their shift to plan.
        let targets = working.filter { $0.assignmentText == nil && $0.leftEarlyAt == nil }
        guard !targets.isEmpty else { return [] }
        var proposals = targets.map { AssignmentProposal(personID: $0.id, name: $0.name, pieces: [], reasons: []) }

        func has(_ piece: String, _ pieces: [String]) -> Bool { pieces.contains { $0.lowercased() == piece.lowercased() } }
        func usedCount(_ piece: String) -> Int {
            proposals.filter { has(piece, $0.pieces) }.count
                + working.filter { RosterEntry.contains(piece, in: $0.assignment) }.count
        }
        func timesDone(_ name: String, _ piece: String) -> Int {
            let key = AssociateMatch.key(name)
            return earlier.reduce(0) { total, plan in
                total + plan.people.filter { AssociateMatch.key($0.name) == key && RosterEntry.contains(piece, in: $0.assignment) }.count
            }
        }

        // 1. What each person had last time.
        for index in proposals.indices {
            if let last = TeamDayPlan.lastAssignment(for: proposals[index].name, in: earlier, before: day) {
                proposals[index].pieces = RosterEntry.parts(of: last.text)
                proposals[index].reasons.append("Same as last time")
            }
        }

        // 2. Starred key tasks for jobs working today that nobody has.
        for person in working {
            guard let list = JobKeyTasks.list(for: person.job, in: keyTasks) else { continue }
            for task in list.everyDay where usedCount(task) == 0 {
                let withJob = proposals.indices.filter { index in
                    let job = targets.first { $0.id == proposals[index].personID }?.job ?? ""
                    return JobKeyTasks.normalized(job) == JobKeyTasks.normalized(list.job)
                }
                // No one in the job: someone marked as able to run it, else anyone the board doesn't rule out.
                let canRun = proposals.indices.filter { skills.canRun(proposals[$0].name, job: list.job) }
                let notRuledOut = proposals.indices.filter { !skills.hasEntry(for: proposals[$0].name) }
                let pool = !withJob.isEmpty ? withJob
                    : !canRun.isEmpty ? canRun
                    : !notRuledOut.isEmpty ? notRuledOut : Array(proposals.indices)
                guard let best = pool.min(by: { a, b in
                    let doneA = timesDone(proposals[a].name, task), doneB = timesDone(proposals[b].name, task)
                    if doneA != doneB { return doneA > doneB }
                    if proposals[a].pieces.count != proposals[b].pieces.count { return proposals[a].pieces.count < proposals[b].pieces.count }
                    return proposals[a].name < proposals[b].name
                }) else { continue }
                proposals[best].pieces.append(task)
                proposals[best].reasons.append("Covers \(task)")
                if withJob.isEmpty, canRun.contains(best) {
                    proposals[best].reasons.append("Can run \(list.job)")
                }
            }
        }

        // 3. Anyone still without: two of their job's key tasks, least used first.
        for index in proposals.indices where proposals[index].pieces.isEmpty {
            let person = targets.first { $0.id == proposals[index].personID }
            guard let list = person.flatMap({ JobKeyTasks.list(for: $0.job, in: keyTasks) }), !list.tasks.isEmpty else { continue }
            let picks = list.tasks.enumerated()
                .sorted { a, b in usedCount(a.element) != usedCount(b.element) ? usedCount(a.element) < usedCount(b.element) : a.offset < b.offset }
                .prefix(2).map(\.element)
            proposals[index].pieces = Array(picks)
            proposals[index].reasons.append("From \(list.job)'s key tasks")
        }
        return proposals.filter { !$0.pieces.isEmpty }
    }
}

// MARK: Coverage timeline

/// Everyone's shift across the day as bars, with lunches, and how many are on the floor each hour.
public struct CoverageTimeline: Hashable, Sendable {
    public struct Row: Hashable, Sendable, Identifiable {
        public let id: UUID
        public let name: String
        public let start: Int
        /// When they're off the floor: the end of their shift, or when they left early.
        public let end: Int
        public let lunchStart: Int?
        public let lunchEnd: Int?
        /// When they left early, if they did; their shift was meant to run to `shiftEnd`.
        public var leftAt: Int? = nil
        public var shiftEnd: Int? = nil
    }

    public struct Hour: Hashable, Sendable, Identifiable {
        /// Minutes from midnight of the plan's day.
        public let minute: Int
        /// On shift and not at lunch at the top of the hour.
        public let onFloor: Int
        public var id: Int { minute }
    }

    /// The span shown, rounded out to whole hours.
    public let start: Int
    public let end: Int
    public let rows: [Row]
    public let hours: [Hour]

    public init(plan: TeamDayPlan) {
        let working = plan.working
        let first = (working.map(\.start).min() ?? 9 * 60) / 60 * 60
        let lastEnd = working.map(\.end).max() ?? 17 * 60
        let last = (lastEnd + 59) / 60 * 60
        start = first
        end = max(last, first + 60)
        rows = working.map {
            Row(id: $0.id, name: $0.name, start: $0.start, end: $0.effectiveEnd, lunchStart: $0.lunchStart, lunchEnd: $0.lunchEnd,
                leftAt: $0.leftEarlyAt, shiftEnd: $0.leftEarlyAt == nil ? nil : $0.end)
        }
        // Someone who left early isn't on the floor from then on.
        hours = stride(from: first, to: end, by: 60).map { minute in
            let count = working.filter { person in
                guard person.start <= minute, minute < person.effectiveEnd else { return false }
                if let lunch = person.lunchStart, let lunchEnd = person.lunchEnd, lunch <= minute, minute < lunchEnd { return false }
                return true
            }.count
            return Hour(minute: minute, onFloor: count)
        }
    }

    /// The hour with the fewest people on the floor while anyone's on shift, if it's fewer than half the team.
    public var thinnest: Hour? {
        let busy = hours.filter { $0.onFloor > 0 }
        guard let low = busy.min(by: { $0.onFloor < $1.onFloor }), let high = busy.map(\.onFloor).max(),
              low.onFloor * 2 < high else { return nil }
        return low
    }
}

// MARK: Day templates

/// A saved pattern for a kind of day (Truck day, Mod day, Holiday week): its time blocks and the
/// assignments people with each job had. Applying one gives those assignments to people working
/// without one, by job.
public struct DayTemplate: Codable, Hashable, Identifiable, Sendable {
    public struct Block: Codable, Hashable, Sendable {
        public var start: Int
        public var end: Int
        public var title: String
        public var kind: TeamBlockKind

        public init(start: Int, end: Int, title: String, kind: TeamBlockKind) {
            self.start = start
            self.end = end
            self.title = title
            self.kind = kind
        }
    }

    public struct JobAssignments: Codable, Hashable, Sendable {
        /// The job, or empty for people without one.
        public var job: String
        public var assignments: [String]

        public init(job: String, assignments: [String]) {
            self.job = job
            self.assignments = assignments
        }
    }

    public var id: UUID
    public var name: String
    /// The team it was saved from; nil for any team.
    public var team: String?
    public var blocks: [Block]
    public var jobs: [JobAssignments]

    public init(id: UUID = UUID(), name: String, team: String?, blocks: [Block], jobs: [JobAssignments]) {
        self.id = id
        self.name = name
        self.team = team
        self.blocks = blocks
        self.jobs = jobs
    }

    /// A template from a day: its time blocks and each working person's assignment, by job.
    public static func from(_ plan: TeamDayPlan, name: String) -> DayTemplate {
        let blocks = plan.orderedBlocks.map { Block(start: $0.start, end: $0.end, title: $0.title, kind: $0.kind) }
        var jobs: [JobAssignments] = []
        for person in plan.working {
            guard let text = person.assignmentText else { continue }
            let job = person.jobText ?? ""
            if let index = jobs.firstIndex(where: { JobKeyTasks.normalized($0.job) == JobKeyTasks.normalized(job) }) {
                jobs[index].assignments.append(text)
            } else {
                jobs.append(JobAssignments(job: job, assignments: [text]))
            }
        }
        return DayTemplate(name: name.trimmingCharacters(in: .whitespacesAndNewlines), team: plan.team.rawValue, blocks: blocks, jobs: jobs)
    }

    public var summary: String {
        let count = jobs.reduce(0) { $0 + $1.assignments.count }
        return "\(blocks.count) time block\(blocks.count == 1 ? "" : "s") · \(count) assignment\(count == 1 ? "" : "s")"
    }

    /// Applies the template: its time blocks (in place of the day's, when `replaceBlocks`), and its
    /// assignments to people working without one, by job. Someone who had one of the job's
    /// assignments last time gets that one first.
    @discardableResult
    public func apply(to plan: inout TeamDayPlan, history: [TeamDayPlan], replaceBlocks: Bool) -> (blocks: Int, assignments: Int) {
        var blocksAdded = 0
        if replaceBlocks || plan.blocks.isEmpty, !blocks.isEmpty {
            plan.blocks = blocks.map { TeamBlock(start: $0.start, end: $0.end, title: $0.title, kind: $0.kind) }
            blocksAdded = blocks.count
        }
        var given = 0
        for group in jobs {
            var left = group.assignments
            let key = JobKeyTasks.normalized(group.job)
            let people = plan.people.indices.filter { index in
                let person = plan.people[index]
                return !person.calledOff && person.leftEarlyAt == nil && person.assignmentText == nil && JobKeyTasks.normalized(person.job) == key
            }
            var waiting: [Int] = []
            for index in people {
                let last = TeamDayPlan.lastAssignment(for: plan.people[index].name, in: history.filter { $0.team == plan.team }, before: plan.day)
                if let last, let match = left.firstIndex(where: { $0.lowercased() == last.text.lowercased() }) {
                    plan.people[index].assignment = left.remove(at: match)
                    given += 1
                } else {
                    waiting.append(index)
                }
            }
            for index in waiting where !left.isEmpty {
                plan.people[index].assignment = left.removeFirst()
                given += 1
            }
        }
        return (blocksAdded, given)
    }
}

// MARK: Siri

/// Answers for Siri and Shortcuts, from today's plans.
public enum PlannerVoice {
    /// "Who's on Zone?" — people whose assignment, or area in the block going on, matches. Someone who
    /// left early isn't on anything after they left.
    public static func whoIsOn(_ query: String, teams: [(name: String, plan: TeamDayPlan)], at minute: Int? = nil) -> String {
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !wanted.isEmpty else { return "Which task or area?" }
        var names: [String] = []
        for team in teams {
            for person in team.plan.stillHere(at: minute) {
                var doing = RosterEntry.parts(of: person.assignment)
                if let minute {
                    for block in team.plan.blocks where block.start <= minute && minute < block.end {
                        if let area = team.plan.area(for: person.id, in: block) { doing.append(area) }
                    }
                }
                if doing.contains(where: { $0.lowercased().contains(wanted) }), !names.contains(person.name) {
                    names.append(person.name)
                }
            }
        }
        guard !names.isEmpty else { return "No one is on \(query) today." }
        let list = names.count <= 2 ? names.joined(separator: " and ") : names.dropLast().joined(separator: ", ") + " and " + names.last!
        return "\(list) \(names.count == 1 ? "is" : "are") on \(query)."
    }

    /// People working today whose name matches what was said: the whole name, or a first name.
    public static func people(named spoken: String, in teams: [(name: String, plan: TeamDayPlan)]) -> [(team: Int, person: RosterEntry)] {
        let wanted = AssociateMatch.key(spoken)
        guard !wanted.isEmpty else { return [] }
        var exact: [(Int, RosterEntry)] = [], first: [(Int, RosterEntry)] = []
        for (index, team) in teams.enumerated() {
            for person in team.plan.working {
                let key = AssociateMatch.key(person.name)
                if key == wanted { exact.append((index, person)) }
                else if key.split(separator: " ").first.map(String.init) == wanted { first.append((index, person)) }
            }
        }
        return (exact.isEmpty ? first : exact).map { (team: $0.0, person: $0.1) }
    }

    /// "Who can run Stocking 2 TL?" — from Who can run what, and who of them is working today.
    /// The job matches without regard to capitals or a code in brackets, or by part of its name.
    public static func whoCanRun(_ spoken: String, skills: CrossTraining, teams: [(name: String, plan: TeamDayPlan)]) -> String {
        let wanted = JobKeyTasks.normalized(spoken)
        guard !wanted.isEmpty else { return "Which job?" }
        let jobs = skills.everyone.flatMap(\.jobs)
        guard let job = jobs.first(where: { JobKeyTasks.normalized($0) == wanted })
                ?? jobs.first(where: { JobKeyTasks.normalized($0).contains(wanted) }) else {
            return "No one is marked as able to run \(spoken.trimmingCharacters(in: .whitespaces)) yet. Mark it in the Planner under More, Who can run what."
        }
        let names = skills.names(whoCanRun: job)
        let working = Set(teams.flatMap { $0.plan.working.map { AssociateMatch.key($0.name) } })
        let on = names.filter { working.contains(AssociateMatch.key($0)) }
        let off = names.count == 1 ? " Not working today." : " None of them are working today."
        return "\(TeamDayPlan.andList(names)) can run \(job)." + (on.isEmpty ? off : " Working today: \(TeamDayPlan.andList(on)).")
    }

    /// "Freight until 6 PM. Tasha G.: Throw truck. …" for the block going on, or the next one.
    public static func now(_ blocks: [PlannerNow.Block], at date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        formatter.timeZone = timeZone
        let time: (Date) -> String = { formatter.string(from: $0) }
        if let block = PlannerNow.current(blocks, at: date) {
            let who = block.lines.prefix(6).joined(separator: ". ")
            return "\(block.team): \(block.title) until \(time(block.end))." + (who.isEmpty ? "" : " \(who).")
        }
        if let next = PlannerNow.next(blocks, after: date), next.start.timeIntervalSince(date) < 12 * 3600 {
            return "Nothing is going on right now. Next: \(next.team) \(next.title) at \(time(next.start))."
        }
        return "Nothing is planned right now."
    }
}
