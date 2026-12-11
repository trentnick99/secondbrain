import Foundation

/// Adding a setup from another coach: what's new, what's already on the phone, and the merged
/// lists to save. Nothing on the phone is replaced or removed. Things are matched by name, with
/// capitals and extra spaces ignored (jobs also ignore a code in brackets, like "(1-695)").
public enum SetupMerge {
    /// What's on the phone now.
    public struct Current: Equatable, Sendable {
        public var teams: [PlannerTeam]
        public var jobs: [JobKeyTasks]
        public var templates: [DayTemplate]
        /// Titles of repeating tasks that haven't been stopped.
        public var routineTitles: [String]
        public var standards: [StandardList]
        public var processSteps: [String: String]

        public init(teams: [PlannerTeam] = [], jobs: [JobKeyTasks] = [], templates: [DayTemplate] = [],
                    routineTitles: [String] = [], standards: [StandardList] = [], processSteps: [String: String] = [:]) {
            self.teams = teams
            self.jobs = jobs
            self.templates = templates
            self.routineTitles = routineTitles
            self.standards = standards
            self.processSteps = processSteps
        }
    }

    public enum Status: Hashable, Sendable {
        case new
        /// A job you already have: only the key tasks it's missing are added.
        case addsTasks([String])
        case alreadyHere
    }

    public struct Row: Identifiable, Hashable, Sendable {
        public let entry: SetupPackage.Entry
        public let status: Status

        public var id: String { entry.id }
        public var canAdd: Bool { status != .alreadyHere }

        /// "Already on your iPhone", "Adds Bins, Zone to your job".
        public var note: String? {
            switch status {
            case .new: return nil
            case .alreadyHere: return "Already on your iPhone"
            case .addsTasks(let tasks): return "You have this job. Adds " + SetupMerge.list(tasks)
            }
        }
    }

    /// Every entry with whether it would be added.
    public static func preview(_ package: SetupPackage, current: Current, calendar: Calendar = .current) -> [Row] {
        var seen = Keys(current)
        return package.entries(calendar: calendar).map { entry in
            Row(entry: entry, status: seen.take(entry, in: package))
        }
    }

    public struct Result: Equatable, Sendable {
        /// The full lists to save; nil when that part didn't change.
        public var teams: [PlannerTeam]?
        public var jobs: [JobKeyTasks]?
        public var templates: [DayTemplate]?
        public var standards: [StandardList]?
        public var processSteps: [String: String]?
        /// Repeating tasks to create, starting today.
        public var routines: [SetupPackage.Routine]
        /// How many of each part were added (a job that only got key tasks isn't counted here).
        public var added: [SetupPackage.Part: Int]
        /// Key tasks added to jobs you already had.
        public var tasksAddedToJobs: Int

        public var isEmpty: Bool { added.values.reduce(0, +) == 0 && tasksAddedToJobs == 0 }

        /// "Added 2 teams, 3 jobs and 1 template. 2 key tasks added to jobs you had."
        public var summary: String {
            let parts = SetupPackage.Part.allCases.compactMap { part -> String? in
                let n = added[part] ?? 0
                return n > 0 ? part.count(n) : nil
            }
            var text = parts.isEmpty ? "" : "Added " + SetupMerge.list(parts) + "."
            if tasksAddedToJobs > 0 {
                text += (text.isEmpty ? "" : " ") + "\(tasksAddedToJobs) key task\(tasksAddedToJobs == 1 ? "" : "s") added to jobs you had."
            }
            return text.isEmpty ? "Nothing new to add. You already have all of it." : text
        }
    }

    /// Adds the chosen entries (by `Entry.id`). Teams come first so templates can find their team
    /// by name; a template whose team isn't here is for any team.
    public static func apply(_ package: SetupPackage, selected: Set<String>, current: Current,
                             calendar: Calendar = .current, makeTeamID: () -> String = PlannerTeam.newID) -> Result {
        var result = Result(routines: [], added: [:], tasksAddedToJobs: 0)
        var seen = Keys(current)
        var teams = current.teams, jobs = current.jobs, templates = current.templates
        var standards = current.standards, steps = current.processSteps
        func count(_ part: SetupPackage.Part) { result.added[part, default: 0] += 1 }

        let chosen = package.entries(calendar: calendar).filter { selected.contains($0.id) }
        for entry in chosen.sorted(by: { order($0.part) < order($1.part) }) {
            let status = seen.take(entry, in: package)
            guard status != .alreadyHere else { continue }
            switch entry.part {
            case .teams:
                let team = package.teams[entry.index]
                var id = makeTeamID()
                while teams.contains(where: { $0.id == id }) { id = makeTeamID() }
                teams.append(PlannerTeam(id: id, name: team.name, note: team.note, hours: team.hours, area: team.area))
                count(.teams)
            case .jobs:
                let job = package.jobs[entry.index]
                if case .addsTasks(let missing) = status, let index = jobs.firstIndex(where: { key(job: $0.job) == key(job: job.job) }) {
                    for task in missing {
                        let before = jobs[index].tasks.count
                        jobs[index].tasks = JobKeyTasks.adding(task, to: jobs[index].tasks)
                        guard jobs[index].tasks.count > before, let added = jobs[index].tasks.last else { continue }
                        result.tasksAddedToJobs += 1
                        if job.everyDay.contains(where: { $0.lowercased() == task.lowercased() }), !jobs[index].isEveryDay(added) {
                            jobs[index].everyDay.append(added)
                        }
                    }
                } else {
                    var tasks: [String] = []
                    for task in job.tasks { tasks = JobKeyTasks.adding(task, to: tasks) }
                    let everyDay = tasks.filter { task in job.everyDay.contains { $0.lowercased() == task.lowercased() } }
                    jobs.append(JobKeyTasks(job: job.job.trimmingCharacters(in: .whitespacesAndNewlines), tasks: tasks, everyDay: everyDay))
                    count(.jobs)
                }
            case .templates:
                let template = package.templates[entry.index]
                let teamID = template.team.flatMap { name in teams.first { key($0.name) == key(name) }?.id }
                templates.append(DayTemplate(name: template.name, team: teamID, blocks: template.blocks, jobs: template.jobs))
                count(.templates)
            case .routines:
                result.routines.append(package.routines[entry.index])
                count(.routines)
            case .standards:
                let standard = package.standards[entry.index]
                let list = StandardList(title: standard.title, kind: standard.kind,
                                        items: standard.lines.map { StandardItem(name: $0.name, value: $0.value) },
                                        note: standard.note).cleaned
                standards.append(list)
                count(.standards)
            case .processSteps:
                let item = package.processSteps[entry.index]
                steps[item.process] = item.steps
                count(.processSteps)
            }
        }
        if teams != current.teams { result.teams = teams }
        if jobs != current.jobs { result.jobs = jobs }
        if templates != current.templates { result.templates = templates }
        if standards != current.standards { result.standards = standards }
        if steps != current.processSteps { result.processSteps = steps }
        return result
    }

    // MARK: Matching

    /// Capitals and extra spaces don't matter.
    public static func key(_ text: String) -> String {
        text.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func key(job: String) -> String { JobKeyTasks.normalized(job) }

    private static func order(_ part: SetupPackage.Part) -> Int {
        SetupPackage.Part.allCases.firstIndex(of: part) ?? 0
    }

    /// "Zone", "Zone and Bins", "Zone, Bins and Pull".
    static func list(_ items: [String]) -> String {
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return "\(items[0]) and \(items[1])"
        default: return items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
        }
    }

    /// Names already on the phone (or added earlier in this setup), part by part.
    private struct Keys {
        var teams: Set<String>
        /// Job key → its tasks, lowercased.
        var jobs: [String: Set<String>]
        /// Template name → the names of the teams it's for ("" for any team).
        var templates: [String: Set<String>]
        var routines: Set<String>
        var standards: Set<String>
        var steps: Set<String>

        init(_ current: Current) {
            teams = Set(current.teams.map { SetupMerge.key($0.name) })
            var jobs: [String: Set<String>] = [:]
            for list in current.jobs {
                jobs[SetupMerge.key(job: list.job), default: []].formUnion(list.tasks.map { $0.lowercased() })
            }
            self.jobs = jobs
            let teamNames = Dictionary(current.teams.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
            var templates: [String: Set<String>] = [:]
            for template in current.templates {
                let team = template.team.flatMap { teamNames[$0] ?? PlannerTeam.builtIn($0)?.name }
                templates[SetupMerge.key(template.name), default: []].insert(SetupMerge.key(team ?? ""))
            }
            self.templates = templates
            routines = Set(current.routineTitles.map { SetupMerge.key($0) })
            standards = Set(current.standards.map { Keys.standard($0.title, kind: $0.kind) })
            steps = Set(current.processSteps.filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map(\.key))
        }

        static func standard(_ title: String, kind: StandardList.Kind) -> String {
            kind.rawValue + "|" + SetupMerge.key(title)
        }

        /// The entry's status, and remembers it so a repeat later in the same setup isn't added twice.
        mutating func take(_ entry: SetupPackage.Entry, in package: SetupPackage) -> Status {
            switch entry.part {
            case .teams:
                return teams.insert(SetupMerge.key(package.teams[entry.index].name)).inserted ? .new : .alreadyHere
            case .jobs:
                let job = package.jobs[entry.index]
                let key = SetupMerge.key(job: job.job)
                guard !key.isEmpty else { return .alreadyHere }
                guard let have = jobs[key] else {
                    jobs[key] = Set(job.tasks.map { $0.lowercased() })
                    return .new
                }
                var missing: [String] = []
                for task in job.tasks {
                    let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty, !have.contains(trimmed.lowercased()),
                          !missing.contains(where: { $0.lowercased() == trimmed.lowercased() }) else { continue }
                    missing.append(trimmed)
                }
                jobs[key] = have.union(missing.map { $0.lowercased() })
                return missing.isEmpty ? .alreadyHere : .addsTasks(missing)
            case .templates:
                // Same name, and the same team or one of them is for any team.
                let template = package.templates[entry.index]
                let name = SetupMerge.key(template.name), team = SetupMerge.key(template.team ?? "")
                if let teams = templates[name], team.isEmpty || teams.contains("") || teams.contains(team) { return .alreadyHere }
                templates[name, default: []].insert(team)
                return .new
            case .routines:
                return routines.insert(SetupMerge.key(package.routines[entry.index].title)).inserted ? .new : .alreadyHere
            case .standards:
                let standard = package.standards[entry.index]
                return standards.insert(Keys.standard(standard.title, kind: standard.kind)).inserted ? .new : .alreadyHere
            case .processSteps:
                return steps.insert(package.processSteps[entry.index].process).inserted ? .new : .alreadyHere
            }
        }
    }
}
