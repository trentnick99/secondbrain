import Foundation

/// The key tasks you hand out for one job, like "Stocking 2 TA": Throw truck, Breakdown, Pull.
/// When you give someone an assignment, their job's key tasks are offered to tap.
public struct JobKeyTasks: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var job: String
    public var tasks: [String]
    /// Key tasks someone should be on every day this job works. The Planner warns when no one is.
    public var everyDay: [String]

    public init(id: UUID = UUID(), job: String, tasks: [String] = [], everyDay: [String] = []) {
        self.id = id
        self.job = job
        self.tasks = tasks
        self.everyDay = everyDay
    }

    /// Lists saved before every-day tasks still open.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        job = try c.decode(String.self, forKey: .job)
        tasks = try c.decodeIfPresent([String].self, forKey: .tasks) ?? []
        everyDay = try c.decodeIfPresent([String].self, forKey: .everyDay) ?? []
    }

    public func isEveryDay(_ task: String) -> Bool {
        everyDay.contains { $0.lowercased() == task.lowercased() }
    }

    /// "STOCKING 2 TA (1-695-7540)" and "Stocking 2  TA" are the same job.
    public static func normalized(_ job: String) -> String {
        var text = job
        while let open = text.lastIndex(of: "("), text[open...].contains(")") {
            text = String(text[..<open])
        }
        return text.lowercased().split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
    }

    /// The list for a job, if you've made one.
    public static func list(for job: String, in lists: [JobKeyTasks]) -> JobKeyTasks? {
        let key = normalized(job)
        guard !key.isEmpty else { return nil }
        return lists.first { normalized($0.job) == key }
    }

    /// Adds a task to the end of a list. Blank ones and repeats (any capitals) are left out.
    public static func adding(_ task: String, to tasks: [String]) -> [String] {
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "/", with: "-")
        guard !trimmed.isEmpty, !tasks.contains(where: { $0.lowercased() == trimmed.lowercased() }) else { return tasks }
        return tasks + [trimmed]
    }

    /// Adds a new job, unless there's already a list for it. Returns the lists and the new job's id.
    public static func addingJob(_ job: String, to lists: [JobKeyTasks]) -> (lists: [JobKeyTasks], id: UUID?) {
        let trimmed = job.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized(trimmed).isEmpty else { return (lists, nil) }
        if let existing = list(for: trimmed, in: lists) { return (lists, existing.id) }
        let fresh = JobKeyTasks(job: trimmed)
        return (lists + [fresh], fresh.id)
    }

    /// Jobs people have in your plans that don't have key tasks yet, to offer as a start.
    public static func jobsWithoutLists(in plans: [TeamDayPlan], lists: [JobKeyTasks]) -> [String] {
        var seen = Set(lists.map { normalized($0.job) })
        var result: [String] = []
        for plan in plans.sorted(by: { $0.day > $1.day }) {
            for person in plan.people {
                guard let job = person.jobText else { continue }
                let key = normalized(job)
                if !key.isEmpty, seen.insert(key).inserted { result.append(job) }
            }
        }
        return result
    }

    /// Restoring a backup: jobs the phone doesn't have are added; ones it has are kept as they are.
    public static func merged(_ mine: [JobKeyTasks], with theirs: [JobKeyTasks]) -> [JobKeyTasks] {
        var result = mine
        for list in theirs where Self.list(for: list.job, in: result) == nil && !normalized(list.job).isEmpty {
            result.append(list)
        }
        return result
    }
}
