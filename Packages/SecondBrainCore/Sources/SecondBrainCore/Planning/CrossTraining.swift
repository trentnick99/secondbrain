import Foundation

/// Who can run what: for each person, the jobs they can run, like "Stocking 2 TL" or "Unloader TA".
/// Job skills only, as a yes per job: no dates, reasons or records. Kept by name (capitals, dots and
/// a middle initial don't matter), so it follows people across days and teams. Someone with no jobs
/// marked isn't on the board, and the Planner says nothing about them.
public struct CrossTraining: Codable, Hashable, Sendable {
    public struct Person: Codable, Hashable, Sendable, Identifiable {
        /// The name as you last saved it.
        public var name: String
        /// The jobs they can run.
        public var jobs: [String]

        public init(name: String, jobs: [String]) {
            self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            self.jobs = CrossTraining.tidy(jobs)
        }

        public var id: String { AssociateMatch.key(name) }
    }

    /// Everyone on the board, by `AssociateMatch.key` of their name.
    public private(set) var people: [String: Person]

    public init(people: [Person] = []) {
        var byKey: [String: Person] = [:]
        for person in people {
            let fresh = Person(name: person.name, jobs: person.jobs)
            guard !fresh.id.isEmpty, !fresh.jobs.isEmpty else { continue }
            if let existing = byKey[fresh.id] {
                byKey[fresh.id] = Person(name: existing.name, jobs: existing.jobs + fresh.jobs)
            } else {
                byKey[fresh.id] = fresh
            }
        }
        self.people = byKey
    }

    private enum CodingKeys: String, CodingKey { case people }

    /// Read back by name, so a board saved with an older way of matching names still lines up.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let stored = try c.decodeIfPresent([String: Person].self, forKey: .people) ?? [:]
        self.init(people: stored.keys.sorted().compactMap { stored[$0] })
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(people, forKey: .people)
    }

    public var isEmpty: Bool { people.isEmpty }

    /// Everyone on the board, by name.
    public var everyone: [Person] {
        people.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func entry(for name: String) -> Person? { people[AssociateMatch.key(name)] }

    /// True once at least one job is marked for them.
    public func hasEntry(for name: String) -> Bool { entry(for: name) != nil }

    public func jobs(for name: String) -> [String] { entry(for: name)?.jobs ?? [] }

    /// Marked as able to run the job ("STOCKING 2 TL (1-000)" and "Stocking 2 TL" are the same job).
    public func canRun(_ name: String, job: String) -> Bool {
        let key = JobKeyTasks.normalized(job)
        guard !key.isEmpty else { return false }
        return jobs(for: name).contains { JobKeyTasks.normalized($0) == key }
    }

    /// Someone on the board is marked for this job.
    public func knows(job: String) -> Bool {
        let key = JobKeyTasks.normalized(job)
        guard !key.isEmpty else { return false }
        return people.values.contains { $0.jobs.contains { JobKeyTasks.normalized($0) == key } }
    }

    /// Everyone marked for a job, by name.
    public func names(whoCanRun job: String) -> [String] {
        everyone.filter { canRun($0.name, job: job) }.map(\.name)
    }

    /// Marks or unmarks one job for someone. Taking off their last job takes them off the board.
    public mutating func set(_ name: String, job: String, canRun on: Bool) {
        let key = JobKeyTasks.normalized(job)
        guard !key.isEmpty else { return }
        let current = jobs(for: name)
        guard current.contains(where: { JobKeyTasks.normalized($0) == key }) != on else { return }
        let jobs = on ? current + [job] : current.filter { JobKeyTasks.normalized($0) != key }
        setJobs(jobs, for: entry(for: name)?.name ?? name)
    }

    /// Sets everything someone can run. No jobs takes them off the board.
    public mutating func setJobs(_ jobs: [String], for name: String) {
        let person = Person(name: name, jobs: jobs)
        guard !person.id.isEmpty else { return }
        people[person.id] = person.jobs.isEmpty ? nil : person
    }

    /// Restoring a backup: people the phone doesn't have are added; ones it has are kept as they are.
    public static func merged(_ mine: CrossTraining, with theirs: CrossTraining) -> CrossTraining {
        var result = mine
        for (key, person) in theirs.people where result.people[key] == nil {
            result.people[key] = person
        }
        return result
    }

    /// Jobs to offer on the board: your key-task jobs first, then jobs people have on these plans
    /// (most recent first), then any already marked. Each job once.
    public static func jobChoices(keyTasks: [JobKeyTasks], plans: [TeamDayPlan], skills: CrossTraining) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        func add(_ job: String) {
            let trimmed = job.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = JobKeyTasks.normalized(trimmed)
            if !key.isEmpty, seen.insert(key).inserted { result.append(trimmed) }
        }
        keyTasks.forEach { add($0.job) }
        for plan in plans.sorted(by: { $0.day > $1.day }) {
            plan.orderedPeople.forEach { add($0.job) }
        }
        skills.everyone.flatMap(\.jobs).forEach(add)
        return result
    }

    /// Everyone on these plans, once each by name (the most recent spelling), by name.
    public static func people(in plans: [TeamDayPlan]) -> [String] {
        var names: [String: String] = [:]
        for plan in plans.sorted(by: { $0.day < $1.day }) {
            for person in plan.people {
                let key = AssociateMatch.key(person.name)
                if !key.isEmpty { names[key] = person.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
        }
        return names.values.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Jobs with what's left after trimming, each once.
    static func tidy(_ jobs: [String]) -> [String] {
        var seen = Set<String>()
        return jobs.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { seen.insert(JobKeyTasks.normalized($0)).inserted && !JobKeyTasks.normalized($0).isEmpty }
    }
}

// MARK: Heads up and covering a call-off

extension TeamDayPlan {
    /// What the board says about the day, only when it has something to go on: a job someone on the
    /// day has that no one working can run (after a call-off), who could step in when someone can,
    /// and people working a job they aren't marked for.
    /// "Working" here is who's still there at `minute`: someone who left early counts as out, like a call-off.
    func crossTrainingWarnings(skills: CrossTraining, at minute: Int? = nil) -> [CoverageWarning] {
        guard !skills.isEmpty, !people.isEmpty else { return [] }
        let working = stillHere(at: minute)
        let gone = goneEarly(by: minute)
        var warnings: [CoverageWarning] = []
        var nobody: [String] = []
        var seen = Set<String>()
        for person in orderedPeople {
            guard let job = person.jobText else { continue }
            let key = JobKeyTasks.normalized(job)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            // Someone working has the job today: it's covered (a missing mark is said below).
            guard !working.contains(where: { JobKeyTasks.normalized($0.job) == key }), skills.knows(job: job) else { continue }
            let able = working.filter { skills.canRun($0.name, job: job) }
            if able.isEmpty {
                nobody.append(job)
            } else {
                let off = calledOffPeople.filter { JobKeyTasks.normalized($0.job) == key }.map(\.name)
                let left = gone.filter { JobKeyTasks.normalized($0.job) == key }.map(\.name)
                var out: [String] = []
                if !off.isEmpty { out.append("\(Self.andList(off)) called off") }
                if !left.isEmpty { out.append("\(Self.andList(left)) left early") }
                let who = able.count <= 2 ? able.map(\.name).joined(separator: " or ") : "\(able.count) people working"
                warnings.append(.init(kind: .canCover, text: "\(job): \(out.joined(separator: ", ")) · \(who) can run it"))
            }
        }
        if !nobody.isEmpty {
            warnings.insert(.init(kind: .noOneCanRun, text: "No one working can run " + Self.orList(nobody)), at: 0)
        }

        let unmarked = working.filter { person in
            guard person.jobText != nil else { return false }
            return skills.hasEntry(for: person.name) && !skills.canRun(person.name, job: person.job)
        }
        if unmarked.count == 1, let person = unmarked.first, let job = person.jobText {
            warnings.append(.init(kind: .notMarked, text: "\(person.name) is on \(job) but isn't marked as able to run it"))
        } else if unmarked.count > 1 {
            let list = unmarked.map { "\($0.name) (\($0.jobText ?? ""))" }.joined(separator: ", ")
            warnings.append(.init(kind: .notMarked, text: "Not marked as able to run their job: " + list))
        }
        return warnings
    }

    /// When someone calls off, who could pick up each piece of their assignment that no one working
    /// has yet: first people whose shift overlaps theirs, then people with the same job or marked as
    /// able to run it, then whoever has done the piece most lately, then whoever has the least so far.
    /// When someone leaves early, the same for the pieces they didn't finish, among people still
    /// there, looking at the rest of their shift. Nothing is changed; you check the suggestions first.
    public func coverSuggestions(for personID: UUID, skills: CrossTraining = CrossTraining(),
                                 history: [TeamDayPlan] = []) -> [CoverSuggestion] {
        guard let out = person(personID) else { return [] }
        let candidates = coverCandidates(for: personID)
        guard !candidates.isEmpty else { return [] }
        // Leaving early: only what's left of their shift, and only what they didn't finish.
        let from = out.leftEarlyAt ?? out.start
        let pieces = out.leftEarlyAt == nil ? RosterEntry.parts(of: out.assignment) : out.unfinishedParts
        let earlier = history.filter { $0.team == team && $0.day < day }

        var covered = Set<String>()
        for person in candidates { RosterEntry.parts(of: person.assignment).forEach { covered.insert($0.lowercased()) } }
        let workingIDs = Set(candidates.map(\.id))
        for block in blocks {
            for assignment in block.assignments where workingIDs.contains(assignment.personID) {
                RosterEntry.parts(of: assignment.area).forEach { covered.insert($0.lowercased()) }
            }
        }

        let job = out.jobText
        var load: [UUID: Int] = [:]
        for person in candidates { load[person.id] = RosterEntry.parts(of: person.assignment).count }

        func sameJob(_ person: RosterEntry) -> Bool {
            guard let job else { return false }
            return JobKeyTasks.normalized(person.job) == JobKeyTasks.normalized(job)
        }
        func marked(_ person: RosterEntry) -> Bool { job.map { skills.canRun(person.name, job: $0) } ?? false }
        func overlap(_ person: RosterEntry) -> Int { max(0, min(person.effectiveEnd, out.end) - max(person.start, from)) }
        func timesDone(_ person: RosterEntry, _ piece: String) -> Int {
            let key = AssociateMatch.key(person.name)
            return earlier.reduce(0) { total, plan in
                total + plan.people.filter { !$0.calledOff && AssociateMatch.key($0.name) == key && RosterEntry.contains(piece, in: $0.assignment) }.count
            }
        }

        var result: [CoverSuggestion] = []
        for piece in pieces where !covered.contains(piece.lowercased()) {
            covered.insert(piece.lowercased())
            guard let best = candidates.min(by: { a, b in
                let overlapA = overlap(a) > 0, overlapB = overlap(b) > 0
                if overlapA != overlapB { return overlapA }
                let fitA = sameJob(a) || marked(a), fitB = sameJob(b) || marked(b)
                if fitA != fitB { return fitA }
                let doneA = timesDone(a, piece), doneB = timesDone(b, piece)
                if doneA != doneB { return doneA > doneB }
                let loadA = load[a.id] ?? 0, loadB = load[b.id] ?? 0
                if loadA != loadB { return loadA < loadB }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }) else { continue }
            var reasons: [String] = []
            if sameJob(best), let job { reasons.append("Also \(job)") } else if marked(best), let job { reasons.append("Can run \(job)") }
            let done = timesDone(best, piece)
            if done > 0 { reasons.append(done == 1 ? "Had it once lately" : "Had it \(done) times lately") }
            if reasons.isEmpty { reasons.append((load[best.id] ?? 0) == 0 ? "Nothing yet" : "Lightest load") }
            if overlap(best) == 0 { reasons.append("Not on at the same time") }
            load[best.id, default: 0] += 1
            result.append(CoverSuggestion(piece: piece, personID: best.id, name: best.name, reason: reasons.joined(separator: " · ")))
        }
        return result
    }

    /// "Dana Lee", "Dana Lee and Luis Ortiz", "Dana Lee, Luis Ortiz and Keisha Brown".
    static func andList(_ items: [String]) -> String { joinedList(items, last: "and") }
    static func orList(_ items: [String]) -> String { joinedList(items, last: "or") }

    private static func joinedList(_ items: [String], last word: String) -> String {
        guard items.count > 1, let last = items.last else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " \(word) " + last
    }
}

/// Who could pick up a piece of a called-off person's assignment, and why.
public struct CoverSuggestion: Hashable, Sendable, Identifiable {
    public let piece: String
    public let personID: UUID
    public let name: String
    /// "Can run Stocking 2 TA · Had it twice lately".
    public let reason: String

    public init(piece: String, personID: UUID, name: String, reason: String) {
        self.piece = piece
        self.personID = personID
        self.name = name
        self.reason = reason
    }

    public var id: String { piece.lowercased() }
}
