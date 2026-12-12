import Foundation

// MARK: Coverage goals

/// A simple minimum for a team: "Stocking 2 TL: at least 1 every day", or "Unloader TA: at least 3
/// on Mon, Wed, Fri". Goals only warn (in Heads up, the week and the cover sheet); they never change
/// anyone's assignment.
public struct CoverageGoal: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    /// The job, like "Stocking 2 TL". Matched without regard to capitals or a code in brackets.
    public var job: String
    /// At least this many people working in the job. Always 1 or more.
    public var minimum: Int
    /// The days it applies to, 1 = Sunday … 7 = Saturday (like `Calendar`). Empty means every day.
    public var weekdays: [Int]

    public init(id: UUID = UUID(), job: String, minimum: Int = 1, weekdays: [Int] = []) {
        self.id = id
        self.job = job.trimmingCharacters(in: .whitespacesAndNewlines)
        self.minimum = max(1, minimum)
        self.weekdays = Self.tidy(weekdays)
    }

    private enum CodingKeys: String, CodingKey { case id, job, minimum, weekdays }

    /// Read leniently, so a goal saved by a later version (or typed into a file) still opens.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: (try? c.decode(UUID.self, forKey: .id)) ?? UUID(),
                  job: try c.decode(String.self, forKey: .job),
                  minimum: (try? c.decode(Int.self, forKey: .minimum)) ?? 1,
                  weekdays: (try? c.decode([Int].self, forKey: .weekdays)) ?? [])
    }

    /// Every day of the week.
    public var isEveryDay: Bool { weekdays.isEmpty }

    public func applies(onWeekday weekday: Int) -> Bool { weekdays.isEmpty || weekdays.contains(weekday) }

    /// Whether it applies on a plan's day ("yyyy-MM-dd").
    public func applies(toDay key: String, calendar: Calendar) -> Bool {
        guard let date = TeamDayPlan.date(fromKey: key, calendar: calendar) else { return false }
        return applies(onWeekday: calendar.component(.weekday, from: date))
    }

    /// "every day", "weekdays", "weekends", or "Mon, Wed, Fri".
    public var daysText: String {
        if weekdays.isEmpty { return "every day" }
        if weekdays == [2, 3, 4, 5, 6] { return "weekdays" }
        if weekdays == [1, 7] { return "weekends" }
        // Monday first, the way a week of shifts reads.
        return Self.mondayFirst.filter(weekdays.contains).map { Self.dayNames[$0 - 1] }.joined(separator: ", ")
    }

    /// "Stocking 2 TL: at least 1 every day" or "Unloader TA: at least 3 on Mon, Wed, Fri".
    public var text: String {
        let named = weekdays.isEmpty || weekdays == [2, 3, 4, 5, 6] || weekdays == [1, 7]
        return "\(job): at least \(minimum) " + (named ? daysText : "on " + daysText)
    }

    /// The days of the week Monday first, as `Calendar` numbers them (1 = Sunday).
    public static let mondayFirst = [2, 3, 4, 5, 6, 7, 1]

    /// Short day names, Sunday first (`Calendar` order).
    public static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    /// Days in 1…7, once each, in order. All seven is the same as every day.
    static func tidy(_ days: [Int]) -> [Int] {
        let set = Set(days.filter { (1...7).contains($0) })
        return set.count == 7 ? [] : set.sorted()
    }
}

/// A job short of its goal on a day: "Stocking 2 TL: 0 of 1 working".
public struct GoalShortfall: Hashable, Sendable, Identifiable {
    public let job: String
    public let minimum: Int
    public let count: Int

    public init(job: String, minimum: Int, count: Int) {
        self.job = job
        self.minimum = minimum
        self.count = count
    }

    public var id: String { JobKeyTasks.normalized(job) }
    /// "Stocking 2 TL: 0 of 1 working".
    public var text: String { "\(job): \(count) of \(minimum) working" }
    /// "Stocking 2 TL 0 of 1", for a short line in the week.
    public var shortText: String { "\(job) \(count) of \(minimum)" }
}

/// Every team's coverage goals, by team id. Kept until you change them.
public struct CoverageGoals: Codable, Hashable, Sendable {
    public private(set) var teams: [String: [CoverageGoal]]

    public init(teams: [String: [CoverageGoal]] = [:]) {
        self.teams = teams.filter { !$0.value.isEmpty }
    }

    private enum CodingKeys: String, CodingKey { case teams }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(teams: (try? c.decode([String: [CoverageGoal]].self, forKey: .teams)) ?? [:])
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(teams, forKey: .teams)
    }

    public var isEmpty: Bool { teams.isEmpty }

    public func goals(for teamID: String) -> [CoverageGoal] { teams[teamID] ?? [] }

    /// Sets a team's goals. Goals without a job are left out; no goals takes the team off.
    public mutating func setGoals(_ goals: [CoverageGoal], for teamID: String) {
        let kept = goals.filter { !JobKeyTasks.normalized($0.job).isEmpty }
        teams[teamID] = kept.isEmpty ? nil : kept
    }

    /// Restoring a backup: for each team, goals the phone doesn't have (same job and days) are added;
    /// ones it has are kept as they are.
    public static func merged(_ mine: CoverageGoals, with theirs: CoverageGoals) -> CoverageGoals {
        var result = mine
        for (team, incoming) in theirs.teams {
            var goals = result.goals(for: team)
            for goal in incoming where !goals.contains(where: { $0.isSameGoal(as: goal) }) {
                goals.append(goal)
            }
            result.setGoals(goals, for: team)
        }
        return result
    }
}

extension CoverageGoal {
    /// The same job on the same days, whatever the id or minimum.
    public func isSameGoal(as other: CoverageGoal) -> Bool {
        JobKeyTasks.normalized(job) == JobKeyTasks.normalized(other.job) && weekdays == other.weekdays
    }
}

extension TeamDayPlan {
    /// Jobs short of their goal on this day, counting people working in the job who are still there at
    /// `minute` (call-offs never count; someone who left early stops counting once their time passes;
    /// with no time, the day is over). When two goals for a job apply, the higher minimum is used.
    /// Nothing is said for a day with no one on it yet.
    public func goalShortfalls(_ goals: [CoverageGoal], at minute: Int? = nil,
                               calendar: Calendar = Calendar(identifier: .gregorian)) -> [GoalShortfall] {
        guard !people.isEmpty, !goals.isEmpty else { return [] }
        var needed: [(key: String, job: String, minimum: Int)] = []
        for goal in goals where goal.applies(toDay: day, calendar: calendar) {
            let key = JobKeyTasks.normalized(goal.job)
            guard !key.isEmpty else { continue }
            if let index = needed.firstIndex(where: { $0.key == key }) {
                needed[index].minimum = max(needed[index].minimum, goal.minimum)
            } else {
                needed.append((key, goal.job, goal.minimum))
            }
        }
        guard !needed.isEmpty else { return [] }
        let here = stillHere(at: minute)
        return needed.compactMap { need in
            let count = here.filter { JobKeyTasks.normalized($0.job) == need.key }.count
            return count < need.minimum ? GoalShortfall(job: need.job, minimum: need.minimum, count: count) : nil
        }
    }

    /// After a call-off or someone leaving early: their job's goal, if losing them left it short (or
    /// shorter than it was). For the top of the cover sheet. Nil when there's nothing to say.
    public func goalShortfall(afterLosing personID: UUID, goals: [CoverageGoal],
                              calendar: Calendar = Calendar(identifier: .gregorian)) -> GoalShortfall? {
        guard let index = people.firstIndex(where: { $0.id == personID }), let job = people[index].jobText else { return nil }
        let key = JobKeyTasks.normalized(job)
        guard let after = goalShortfalls(goals, calendar: calendar).first(where: { $0.id == key }) else { return nil }
        var before = self
        before.people[index].calledOff = false
        before.people[index].leftAt = nil
        let was = before.goalShortfalls(goals, calendar: calendar).first { $0.id == key }
        return (was?.count ?? Int.max) > after.count ? after : nil
    }
}
