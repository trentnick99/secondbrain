import Foundation
import SecondBrainCore

// The Planner's stores. They live in the shared settings so the app, its widgets and backups all
// see the same plans, teams and key tasks.

/// Planner day plans, kept on this iPhone for 14 days and then removed on their own.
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

/// Your teams' plans for a day, in the Planner's order. Days with nothing planned are left out.
enum PlannerDay {
    static func plans(on date: Date, calendar: Calendar = .current, defaults: UserDefaults = AppGroup.defaults)
        -> [(team: PlannerTeam, plan: TeamDayPlan)] {
        let key = TeamDayPlan.dayKey(date, calendar: calendar)
        let plans = TeamPlanStore.all(defaults: defaults)
        return PlannerTeamsStore.teams(defaults: defaults).compactMap { team in
            plans.first { $0.day == key && $0.team == team.team }.map { (team: team, plan: $0) }
        }
    }

    /// Teams on a day with assignments that haven't been closed out.
    static func needingCloseOut(on date: Date, calendar: Calendar = .current, defaults: UserDefaults = AppGroup.defaults)
        -> [(team: PlannerTeam, plan: TeamDayPlan)] {
        plans(on: date, calendar: calendar, defaults: defaults).filter { !$0.plan.assigned.isEmpty && !$0.plan.isClosedOut }
    }
}

/// The Planner as dated blocks with who's on what, for the Lock Screen widget and the Watch:
/// yesterday's (for shifts past midnight), today's and tomorrow's, for each of your teams.
enum PlannerToday {
    static func blocks(around now: Date = Date(), calendar: Calendar = .current,
                       defaults: UserDefaults = AppGroup.defaults) -> [PlannerNow.Block] {
        let teams = PlannerTeamsStore.teams(defaults: defaults)
        let plans = TeamPlanStore.all(defaults: defaults)
        var result: [PlannerNow.Block] = []
        for offset in [-1, 0, 1] {
            guard let date = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let key = TeamDayPlan.dayKey(date, calendar: calendar)
            for team in teams {
                guard let plan = plans.first(where: { $0.day == key && $0.team == team.team }) else { continue }
                result += PlannerNow.blocks(name: team.name, plan: plan, calendar: calendar)
            }
        }
        return result.sorted { $0.start < $1.start }
    }
}

/// Who can run what: the jobs each person can run, by name. Job skills only. Kept until you change
/// it; backups include it and Delete all data removes it.
enum CrossTrainingStore {
    static func load(defaults: UserDefaults = AppGroup.defaults) -> CrossTraining {
        CrossTrainingStorage.decode(defaults.string(forKey: SettingsKey.crossTraining) ?? "")
    }

    static func save(_ skills: CrossTraining, defaults: UserDefaults = AppGroup.defaults) {
        if skills.isEmpty {
            defaults.removeObject(forKey: SettingsKey.crossTraining)
        } else {
            defaults.set(CrossTrainingStorage.encode(skills), forKey: SettingsKey.crossTraining)
        }
    }
}

enum CrossTrainingStorage {
    static func decode(_ json: String) -> CrossTraining { JSONStorage.decode(CrossTraining.self, from: json) ?? CrossTraining() }
    static func encode(_ skills: CrossTraining) -> String { JSONStorage.encode(skills) }
}

/// Coverage goals per team ("Stocking 2 TL: at least 1 every day"). Kept until you change them;
/// backups include them and Delete all data removes them. They only warn.
enum CoverageGoalsStore {
    static func load(defaults: UserDefaults = AppGroup.defaults) -> CoverageGoals {
        CoverageGoalsStorage.decode(defaults.string(forKey: SettingsKey.coverageGoals) ?? "")
    }

    static func goals(for teamID: String, defaults: UserDefaults = AppGroup.defaults) -> [CoverageGoal] {
        load(defaults: defaults).goals(for: teamID)
    }

    static func save(_ goals: CoverageGoals, defaults: UserDefaults = AppGroup.defaults) {
        if goals.isEmpty {
            defaults.removeObject(forKey: SettingsKey.coverageGoals)
        } else {
            defaults.set(CoverageGoalsStorage.encode(goals), forKey: SettingsKey.coverageGoals)
        }
    }

    /// Sets one team's goals, leaving the other teams' as they are.
    static func save(_ goals: [CoverageGoal], for teamID: String, defaults: UserDefaults = AppGroup.defaults) {
        var all = load(defaults: defaults)
        all.setGoals(goals, for: teamID)
        save(all, defaults: defaults)
    }
}

enum CoverageGoalsStorage {
    static func decode(_ json: String) -> CoverageGoals { JSONStorage.decode(CoverageGoals.self, from: json) ?? CoverageGoals() }
    static func encode(_ goals: CoverageGoals) -> String { JSONStorage.encode(goals) }
}

/// Day templates you've saved, kept until you delete them.
enum DayTemplatesStore {
    static func all(defaults: UserDefaults = AppGroup.defaults) -> [DayTemplate] {
        DayTemplatesStorage.decode(defaults.string(forKey: SettingsKey.dayTemplates) ?? "")
    }

    static func save(_ templates: [DayTemplate], defaults: UserDefaults = AppGroup.defaults) {
        if templates.isEmpty {
            defaults.removeObject(forKey: SettingsKey.dayTemplates)
        } else {
            defaults.set(DayTemplatesStorage.encode(templates), forKey: SettingsKey.dayTemplates)
        }
    }
}
