import Foundation

/// A coach's setup as one file, to hand to another coach or team lead: Planner teams, key tasks by
/// job (with the every-day ones), day templates, repeating tasks (title, rule, time, category), your
/// own Standards lists and your store's steps for processes.
///
/// Never in it: associates or anyone's name from a day plan, notes, follow-ups, call-offs, who's
/// working, the assignments of a day, task details or any history. Repeating tasks linked to a
/// person, and follow-ups, are left out. `mentions(of:)` finds anything else that names someone on
/// your team, so it can start unticked.
///
/// The file is plain JSON with a format name and a version. Readers skip parts they don't
/// understand instead of failing, so a newer file still adds what an older app knows about.
public struct SetupPackage: Codable, Hashable, Sendable {
    public static let format = "coach-spark-setup"
    /// 1: teams, jobs, templates, routines, standards and process steps.
    public static let currentVersion = 1
    /// "Coach Spark setup.coachsetup": its own extension, so tapping the file opens Coach Spark
    /// (see `SetupFile`). Plain .json setups from earlier versions are still read.
    public static let fileName = "\(SetupFile.displayName).\(SetupFile.fileExtension)"

    /// The kinds of things a setup holds, in the order they're shown.
    public enum Part: String, CaseIterable, Codable, Hashable, Sendable {
        case teams, jobs, templates, routines, standards, processSteps

        public var title: String {
            switch self {
            case .teams: return "Planner teams"
            case .jobs: return "Key tasks by job"
            case .templates: return "Day templates"
            case .routines: return "Repeating tasks"
            case .standards: return "Standards lists"
            case .processSteps: return "Your store's steps for processes"
            }
        }

        public var systemImage: String {
            switch self {
            case .teams: return "person.3"
            case .jobs: return "list.star"
            case .templates: return "doc.on.doc"
            case .routines: return "repeat"
            case .standards: return "thermometer.medium"
            case .processSteps: return "list.number"
            }
        }

        /// "2 teams", "1 job".
        public func count(_ n: Int) -> String {
            let names: (one: String, many: String)
            switch self {
            case .teams: names = ("team", "teams")
            case .jobs: names = ("job", "jobs")
            case .templates: names = ("template", "templates")
            case .routines: names = ("repeating task", "repeating tasks")
            case .standards: names = ("Standards list", "Standards lists")
            case .processSteps: names = ("set of process steps", "sets of process steps")
            }
            return "\(n) \(n == 1 ? names.one : names.many)"
        }
    }

    public struct Team: Codable, Hashable, Sendable {
        public var name: String
        public var note: String
        public var hours: TeamHours
        public var area: String

        public init(name: String, note: String = "", hours: TeamHours = .day, area: String = "") {
            self.name = name
            self.note = note
            self.hours = hours
            self.area = area
        }
    }

    public struct Job: Codable, Hashable, Sendable {
        public var job: String
        public var tasks: [String]
        public var everyDay: [String]

        public init(job: String, tasks: [String], everyDay: [String] = []) {
            self.job = job
            self.tasks = tasks
            self.everyDay = everyDay
        }
    }

    public struct Template: Codable, Hashable, Sendable {
        public var name: String
        /// The team's name (matched by name when added); nil for any team.
        public var team: String?
        public var blocks: [DayTemplate.Block]
        public var jobs: [DayTemplate.JobAssignments]

        public init(name: String, team: String?, blocks: [DayTemplate.Block], jobs: [DayTemplate.JobAssignments]) {
            self.name = name
            self.team = team
            self.blocks = blocks
            self.jobs = jobs
        }
    }

    /// A repeating task: what, how often and when. No details, person, history or start date; it
    /// starts the day it's added.
    public struct Routine: Codable, Hashable, Sendable {
        public var title: String
        public var rule: RecurrenceRule
        /// Minutes from midnight, or nil for a date-only task.
        public var timeMinutes: Int?
        public var kind: TaskKind
        public var category: TaskCategory
        public var priority: TaskPriority
        public var department: String

        public init(title: String, rule: RecurrenceRule, timeMinutes: Int? = nil, kind: TaskKind = .task,
                    category: TaskCategory = .general, priority: TaskPriority = .normal, department: String = "") {
            self.title = title
            self.rule = rule
            self.timeMinutes = timeMinutes
            self.kind = kind
            self.category = category
            self.priority = priority
            self.department = department
        }

        /// From a repeating series. A rule that depends on its start day ("every week" or "monthly on
        /// the same day") gets that day written out, so it means the same thing when it starts on
        /// another day.
        public init(title: String, rule: RecurrenceRule, anchor: Date, timeMinutes: Int?, kind: TaskKind,
                    category: TaskCategory, priority: TaskPriority, department: String, calendar: Calendar) {
            var rule = rule
            let math = DateMath(calendar: calendar)
            if rule.frequency == .weekly && rule.weekdays.isEmpty {
                rule = RecurrenceRule(frequency: .weekly, interval: rule.interval, weekdays: [math.weekday(anchor)],
                                      endDate: rule.endDate)
            }
            if rule.frequency == .monthly && rule.dayOfMonth == nil {
                rule = RecurrenceRule(frequency: .monthly, interval: rule.interval,
                                      dayOfMonth: calendar.component(.day, from: anchor), endDate: rule.endDate)
            }
            self.init(title: title.trimmingCharacters(in: .whitespacesAndNewlines), rule: rule, timeMinutes: timeMinutes,
                      kind: kind, category: category, priority: priority,
                      department: department.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    public struct Standard: Codable, Hashable, Sendable {
        public struct Line: Codable, Hashable, Sendable {
            public var name: String
            public var value: String

            public init(name: String, value: String = "") {
                self.name = name
                self.value = value
            }
        }

        public var title: String
        public var kind: StandardList.Kind
        public var lines: [Line]
        public var note: String

        public init(title: String, kind: StandardList.Kind, lines: [Line], note: String = "") {
            self.title = title
            self.kind = kind
            self.lines = lines
            self.note = note
        }
    }

    /// Your store's own steps for one of the built-in processes in Standards.
    public struct ProcessSteps: Codable, Hashable, Sendable {
        /// The process's id (see `CoachGuides.all`).
        public var process: String
        public var steps: String

        public init(process: String, steps: String) {
            self.process = process
            self.steps = steps
        }
    }

    public var format: String
    public var version: Int
    public var createdAt: Date
    /// The areas it was made for, like "Stocking". Only shown when adding it.
    public var areas: [String]
    public var teams: [Team]
    public var jobs: [Job]
    public var templates: [Template]
    public var routines: [Routine]
    public var standards: [Standard]
    public var processSteps: [ProcessSteps]

    public init(createdAt: Date = Date(), areas: [String] = [], teams: [Team] = [], jobs: [Job] = [],
                templates: [Template] = [], routines: [Routine] = [], standards: [Standard] = [],
                processSteps: [ProcessSteps] = []) {
        self.format = Self.format
        self.version = Self.currentVersion
        self.createdAt = createdAt
        self.areas = areas
        self.teams = teams
        self.jobs = jobs
        self.templates = templates
        self.routines = routines
        self.standards = standards
        self.processSteps = processSteps
    }

    public var isEmpty: Bool {
        teams.isEmpty && jobs.isEmpty && templates.isEmpty && routines.isEmpty && standards.isEmpty && processSteps.isEmpty
    }

    /// Made by a newer version of Coach Spark: parts this version doesn't know are left out.
    public var isNewer: Bool { version > Self.currentVersion }

    // MARK: Reading and writing

    enum CodingKeys: String, CodingKey {
        case format, version, createdAt, areas, teams, jobs, templates, routines, standards, processSteps
    }

    /// Parts are read one item at a time: an item this version can't read is skipped, not the file.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = (try? c.decode(String.self, forKey: .format)) ?? ""
        guard format == Self.format else { throw ReadError.notASetup }
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date(timeIntervalSince1970: 0)
        areas = c.lossy(String.self, forKey: .areas, limit: 20)
        teams = c.lossy(Team.self, forKey: .teams, limit: 50)
        jobs = c.lossy(Job.self, forKey: .jobs, limit: 200)
        templates = c.lossy(Template.self, forKey: .templates, limit: 100)
        routines = c.lossy(Routine.self, forKey: .routines, limit: 200)
        standards = c.lossy(Standard.self, forKey: .standards, limit: 200)
        processSteps = c.lossy(ProcessSteps.self, forKey: .processSteps, limit: 100)
    }

    public enum ReadError: Error, Equatable, Sendable {
        /// A full backup, which is restored from Settings › Restore from backup instead.
        case isBackup
        /// JSON, but not a setup.
        case notASetup
        /// Not JSON at all.
        case unreadable

        public var message: String {
            switch self {
            case .isBackup:
                return "That's a full backup, not a setup file. To bring a backup back, use Restore from backup in Settings."
            case .notASetup, .unreadable:
                return "That file isn't a Coach Spark setup. Ask for the file made with Share your setup."
            }
        }
    }

    public static func read(_ data: Data) throws -> SetupPackage {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let package = try? decoder.decode(SetupPackage.self, from: data) { return package }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw ReadError.unreadable }
        if object["formatVersion"] != nil && object["tasks"] != nil { throw ReadError.isBackup }
        throw ReadError.notASetup
    }

    /// True when the data is a setup file, so a restore can point to the right place.
    public static func looksLikeSetup(_ data: Data) -> Bool {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["format"] as? String == format
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    // MARK: Making one

    /// A setup from what's on the phone. Blank names, empty lists and steps for processes this
    /// version doesn't have are left out. A template's team is written as the team's name.
    public static func make(teams: [PlannerTeam], jobs: [JobKeyTasks], templates: [DayTemplate], routines: [Routine],
                            standards: [StandardList], processSteps: [String: String], areas: [String] = [],
                            now: Date = Date()) -> SetupPackage {
        func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        let teamParts = teams.compactMap { team -> Team? in
            let name = trimmed(team.name)
            return name.isEmpty ? nil : Team(name: name, note: trimmed(team.note), hours: team.hours, area: team.area)
        }
        let jobParts = jobs.compactMap { list -> Job? in
            let job = trimmed(list.job)
            let tasks = list.tasks.map(trimmed).filter { !$0.isEmpty }
            guard !job.isEmpty else { return nil }
            return Job(job: job, tasks: tasks, everyDay: tasks.filter { list.isEveryDay($0) })
        }
        let templateParts = templates.compactMap { template -> Template? in
            let name = trimmed(template.name)
            guard !name.isEmpty else { return nil }
            let team = template.team.flatMap { id in teams.first { $0.id == id }?.name ?? PlannerTeam.builtIn(id)?.name }
            let jobs = template.jobs.filter { !$0.assignments.isEmpty }
            return Template(name: name, team: team, blocks: template.blocks, jobs: jobs)
        }
        let standardParts = standards.filter(\.isValid).map { list -> Standard in
            let clean = list.cleaned
            return Standard(title: clean.title, kind: clean.kind,
                            lines: clean.items.map { Standard.Line(name: $0.name, value: $0.value) }, note: clean.note)
        }
        let known = Set(CoachGuides.all.map(\.id))
        let stepParts = processSteps.keys.sorted().compactMap { id -> ProcessSteps? in
            let steps = trimmed(processSteps[id] ?? "")
            return known.contains(id) && !steps.isEmpty ? ProcessSteps(process: id, steps: steps) : nil
        }
        // Whole seconds, as the file stores them, so a setup reads back exactly as it was made.
        let createdAt = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        return SetupPackage(createdAt: createdAt, areas: areas, teams: teamParts, jobs: jobParts, templates: templateParts,
                            routines: routines.filter { !trimmed($0.title).isEmpty && $0.kind != .followUp },
                            standards: standardParts, processSteps: stepParts)
    }

    // MARK: What's in it

    /// One thing in a setup, for a list with checkboxes.
    public struct Entry: Identifiable, Hashable, Sendable {
        public let part: Part
        /// Its place in that part of the package.
        public let index: Int
        public let title: String
        public let detail: String
        /// Everything it says, for the name check.
        let words: [String]

        public var id: String { "\(part.rawValue)-\(index)" }
    }

    /// Everything in the setup, part by part. Steps for a process this version doesn't have aren't listed.
    public func entries(calendar: Calendar = .current) -> [Entry] {
        var result: [Entry] = []
        for (i, team) in teams.enumerated() {
            let detail = [team.hours.title, team.area.isEmpty ? "" : StoreAreas.shortName(team.area)].filter { !$0.isEmpty }
            result.append(Entry(part: .teams, index: i, title: team.name, detail: detail.joined(separator: " · "),
                                words: [team.name, team.note]))
        }
        for (i, job) in jobs.enumerated() {
            var detail = "\(job.tasks.count) key task\(job.tasks.count == 1 ? "" : "s")"
            if !job.everyDay.isEmpty { detail += " · \(job.everyDay.count) every day" }
            result.append(Entry(part: .jobs, index: i, title: job.job, detail: detail, words: [job.job] + job.tasks))
        }
        for (i, template) in templates.enumerated() {
            let count = template.jobs.reduce(0) { $0 + $1.assignments.count }
            let detail = [template.team ?? "Any team",
                          "\(template.blocks.count) time block\(template.blocks.count == 1 ? "" : "s")",
                          "\(count) assignment\(count == 1 ? "" : "s")"]
            result.append(Entry(part: .templates, index: i, title: template.name, detail: detail.joined(separator: " · "),
                                words: [template.name] + template.blocks.map(\.title) + template.jobs.flatMap { [$0.job] + $0.assignments }))
        }
        for (i, routine) in routines.enumerated() {
            var detail = routine.rule.summary(calendar: calendar)
            if let minutes = routine.timeMinutes { detail += " at " + RelativeDateText.minutesText(minutes, calendar: calendar) }
            if routine.category != .general { detail += " · " + routine.category.title }
            result.append(Entry(part: .routines, index: i, title: routine.title, detail: detail,
                                words: [routine.title, routine.department]))
        }
        for (i, standard) in standards.enumerated() {
            let detail = "\(standard.kind.singular.prefix(1).uppercased())\(standard.kind.singular.dropFirst()) · "
                + "\(standard.lines.count) line\(standard.lines.count == 1 ? "" : "s")"
            result.append(Entry(part: .standards, index: i, title: standard.title, detail: detail,
                                words: [standard.title, standard.note] + standard.lines.flatMap { [$0.name, $0.value] }))
        }
        for (i, steps) in processSteps.enumerated() {
            guard let guide = CoachGuides.all.first(where: { $0.id == steps.process }) else { continue }
            let lines = steps.steps.split(whereSeparator: \.isNewline).count
            result.append(Entry(part: .processSteps, index: i, title: guide.title,
                                detail: "\(lines) line\(lines == 1 ? "" : "s") of your store's steps", words: [steps.steps]))
        }
        return result
    }

    /// The setup with only these entries (by `Entry.id`).
    public func keeping(_ ids: Set<String>) -> SetupPackage {
        func pick<T>(_ items: [T], _ part: Part) -> [T] {
            items.enumerated().filter { ids.contains("\(part.rawValue)-\($0.offset)") }.map(\.element)
        }
        var copy = self
        copy.teams = pick(teams, .teams)
        copy.jobs = pick(jobs, .jobs)
        copy.templates = pick(templates, .templates)
        copy.routines = pick(routines, .routines)
        copy.standards = pick(standards, .standards)
        copy.processSteps = pick(processSteps, .processSteps)
        return copy
    }

    /// Entries that mention someone by name (a whole first name or full name, any capitals), with
    /// the name found. Sharing starts with these unticked.
    public func mentions(of names: [String], calendar: Calendar = .current) -> [String: String] {
        let people: [(name: String, words: [String])] = names.compactMap { name in
            let words = Self.words(name)
            guard let first = words.first, first.count >= 2 else { return nil }
            return (name.trimmingCharacters(in: .whitespacesAndNewlines), words)
        }
        guard !people.isEmpty else { return [:] }
        var found: [String: String] = [:]
        for entry in entries(calendar: calendar) {
            let words = entry.words.flatMap(Self.words)
            let set = Set(words)
            for person in people {
                let first = person.words[0]
                let whole = person.words.count > 1 && Self.contains(person.words, in: words)
                if whole || set.contains(first) {
                    found[entry.id] = person.name
                    break
                }
            }
        }
        return found
    }

    /// Lowercased words. A possessive "'s" is dropped, so "Marcus's zone" still finds Marcus.
    static func words(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" })
            .map { word -> String in
                var word = String(word)
                if word.hasSuffix("'s") { word.removeLast(2) }
                return word.trimmingCharacters(in: CharacterSet(charactersIn: "'"))
            }
            .filter { !$0.isEmpty }
    }

    private static func contains(_ sequence: [String], in words: [String]) -> Bool {
        guard !sequence.isEmpty, words.count >= sequence.count else { return false }
        for start in 0...(words.count - sequence.count) where Array(words[start..<(start + sequence.count)]) == sequence {
            return true
        }
        return false
    }
}

private struct LossyItem<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

extension KeyedDecodingContainer {
    /// An array where items that can't be read are skipped; a missing or broken array is empty.
    fileprivate func lossy<T: Decodable>(_ type: T.Type, forKey key: Key, limit: Int) -> [T] {
        guard let items = try? decodeIfPresent([LossyItem<T>].self, forKey: key) else { return [] }
        return Array(items.compactMap(\.value).prefix(limit))
    }
}
