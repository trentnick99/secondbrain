import Foundation
import SwiftData
import SecondBrainCore

/// Stock 1 and CAP 2 day plans, kept on this iPhone for 14 days and then removed on their own.
/// They live in the app's settings, so backups include them and Delete all data removes them.
enum TeamPlanStore {
    static let keepDays = 14

    static func all(defaults: UserDefaults = AppGroup.defaults) -> [TeamDayPlan] {
        TeamPlanStorage.decode(defaults.string(forKey: SettingsKey.teamPlans) ?? "")
    }

    static func plan(day: String, team: PlanTeam, defaults: UserDefaults = AppGroup.defaults) -> TeamDayPlan {
        all(defaults: defaults).first { $0.day == day && $0.team == team } ?? TeamDayPlan(day: day, team: team)
    }

    /// Saves one day's plan (an empty plan is removed) and drops plans older than two weeks.
    static func save(_ plan: TeamDayPlan, defaults: UserDefaults = AppGroup.defaults,
                     now: Date = Date(), calendar: Calendar = .current) {
        let oldest = calendar.date(byAdding: .day, value: -keepDays, to: calendar.startOfDay(for: now)) ?? now
        let oldestKey = TeamDayPlan.dayKey(oldest, calendar: calendar)
        var plans = all(defaults: defaults).filter { $0.key != plan.key && $0.day >= oldestKey }
        if !plan.isEmpty { plans.append(plan) }
        plans.sort { $0.key < $1.key }
        defaults.set(TeamPlanStorage.encode(plans), forKey: SettingsKey.teamPlans)
    }

    /// The most recent earlier day for this team that has blocks, to copy from.
    static func lastPlanWithBlocks(before day: String, team: PlanTeam, defaults: UserDefaults = AppGroup.defaults) -> TeamDayPlan? {
        all(defaults: defaults)
            .filter { $0.team == team && $0.day < day && !$0.blocks.isEmpty }
            .max { $0.day < $1.day }
    }
}

/// Your key tasks per job, kept until you change them. Backups include them and Delete all data
/// removes them.
enum JobKeyTasksStore {
    static func all(defaults: UserDefaults = AppGroup.defaults) -> [JobKeyTasks] {
        JobKeyTasksStorage.decode(defaults.string(forKey: SettingsKey.jobKeyTasks) ?? "")
    }

    static func save(_ lists: [JobKeyTasks], defaults: UserDefaults = AppGroup.defaults) {
        if lists.isEmpty {
            defaults.removeObject(forKey: SettingsKey.jobKeyTasks)
        } else {
            defaults.set(JobKeyTasksStorage.encode(lists), forKey: SettingsKey.jobKeyTasks)
        }
    }
}

/// The Planner's teams: the ones you've set, otherwise the teams for your role (Stock 1 and CAP 2
/// for a stocking coach, the GM departments for a GM coach, and so on).
enum PlannerTeamsStore {
    static func teams(defaults: UserDefaults = AppGroup.defaults, role: UserRole?? = nil) -> [PlannerTeam] {
        let saved = PlannerTeamsStorage.decode(defaults.string(forKey: SettingsKey.plannerTeams) ?? "")
        if !saved.isEmpty { return saved }
        let role = role ?? RoleStorage.decode(defaults.string(forKey: SettingsKey.userRole) ?? "")
        return PlannerTeam.defaults(for: role)
    }

    /// True once you've added, renamed, reordered or removed a team.
    static func isCustom(defaults: UserDefaults = AppGroup.defaults) -> Bool {
        !PlannerTeamsStorage.decode(defaults.string(forKey: SettingsKey.plannerTeams) ?? "").isEmpty
    }

    static func save(_ teams: [PlannerTeam], defaults: UserDefaults = AppGroup.defaults) {
        if teams.isEmpty {
            defaults.removeObject(forKey: SettingsKey.plannerTeams)
        } else {
            defaults.set(PlannerTeamsStorage.encode(teams), forKey: SettingsKey.plannerTeams)
        }
    }

    /// Back to the teams for your role. Day plans aren't touched.
    static func reset(defaults: UserDefaults = AppGroup.defaults) {
        defaults.removeObject(forKey: SettingsKey.plannerTeams)
    }
}

/// Adds imported people to the Associates list: from the Planner, or a screenshot in Associates.
enum PlannerAssociates {
    /// New names are added with their job as the role and the area from their title (or `area`), and
    /// an empty role or area is filled for people already there. Nothing else about anyone changes.
    @MainActor
    @discardableResult
    static func add(_ entries: [RosterEntry], area: String? = nil, in context: ModelContext, now: Date = Date()) -> AssociateMatch.Result {
        add(people: entries.map { (name: $0.name, job: $0.jobText) }, area: area, in: context, now: now)
    }

    @MainActor
    @discardableResult
    static func add(people: [(name: String, job: String?)], area: String?, in context: ModelContext, now: Date = Date()) -> AssociateMatch.Result {
        let everyone = TaskActions.associates(in: context)
        let existing = everyone.map { AssociateMatch.Existing(id: $0.id, name: $0.name, role: $0.role, department: $0.department) }
        let result = AssociateMatch.plan(people: people, existing: existing, area: area)
        for person in everyone {
            let role = result.fillRole[person.id], department = result.fillDepartment[person.id]
            guard role != nil || department != nil else { continue }
            if let role { person.role = role }
            if let department { person.department = department }
            person.updatedAt = now
        }
        for new in result.add {
            context.insert(Associate(name: new.name, department: new.department, role: new.role))
        }
        if !result.add.isEmpty || !result.fillRole.isEmpty || !result.fillDepartment.isEmpty { TaskActions.save(context) }
        return result
    }

    /// "2 new in Associates · 3 already there", for a toast.
    static func summary(_ result: AssociateMatch.Result) -> String {
        var parts: [String] = []
        if !result.add.isEmpty { parts.append("\(result.add.count) new in Associates") }
        if result.alreadyThere > 0 { parts.append("\(result.alreadyThere) already there") }
        return parts.isEmpty ? "No one to add" : parts.joined(separator: " · ")
    }
}
