import Foundation
import SwiftData
import SecondBrainCore

/// Share your setup: builds the file from what's on this iPhone, and adds another coach's setup
/// after you confirm. The file format and the merging live in the engine (`SetupPackage`,
/// `SetupMerge`); this reads and saves the stores.
@MainActor
enum SetupSharing {
    /// Repeating tasks that can go in a setup: still repeating, not a follow-up, not linked to a person.
    static func shareableSeries(in context: ModelContext) -> [RecurrenceSeries] {
        RecurrenceService.allSeries(in: context).filter { series in
            !series.isDiscontinued && series.associate == nil && series.kind != .followUp && series.rule != nil
        }
    }

    /// Everything that can be shared, from this iPhone. Day plans, people, notes, follow-ups and
    /// history are never read here.
    static func makePackage(in context: ModelContext, defaults: UserDefaults = AppGroup.defaults,
                            now: Date = Date(), calendar: Calendar = .current) -> SetupPackage {
        let today = calendar.startOfDay(for: now)
        let routines = shareableSeries(in: context).compactMap { series -> SetupPackage.Routine? in
            guard let rule = series.rule else { return nil }
            if let end = rule.endDate, end < today { return nil }   // already finished repeating
            return SetupPackage.Routine(title: series.title, rule: rule, anchor: series.anchorDate,
                                        timeMinutes: series.hasTime ? series.timeMinutes : nil, kind: series.kind,
                                        category: series.category, priority: series.priority,
                                        department: series.department, calendar: calendar)
        }
        let role = RoleStorage.decode(defaults.string(forKey: SettingsKey.userRole) ?? "")
        return SetupPackage.make(teams: PlannerTeamsStore.teams(defaults: defaults),
                                 jobs: JobKeyTasksStore.all(defaults: defaults),
                                 templates: DayTemplatesStore.all(defaults: defaults),
                                 routines: routines,
                                 standards: StandardListStorage.decode(defaults.string(forKey: SettingsKey.standardLists) ?? ""),
                                 processSteps: AskStepsStorage.decode(defaults.string(forKey: SettingsKey.askStoreSteps) ?? ""),
                                 areas: role?.areas ?? [], now: now)
    }

    /// Names of people on your team (Associates and anyone on a Planner day), so anything that
    /// mentions one starts unticked when sharing.
    static func peopleNames(in context: ModelContext, defaults: UserDefaults = AppGroup.defaults) -> [String] {
        var names = Set(TaskActions.associates(in: context).map(\.name))
        for plan in TeamPlanStore.all(defaults: defaults) {
            for person in plan.people { names.insert(person.name) }
        }
        // Names kept after their plans age out: Who can run what and the shout-out log.
        for person in CrossTrainingStore.load(defaults: defaults).everyone { names.insert(person.name) }
        for shoutOut in RecognitionStore.all(defaults: defaults) { names.insert(shoutOut.name) }
        return names.sorted()
    }

    /// What's on this iPhone now, to compare a setup with.
    static func current(in context: ModelContext, defaults: UserDefaults = AppGroup.defaults) -> SetupMerge.Current {
        SetupMerge.Current(
            teams: PlannerTeamsStore.teams(defaults: defaults),
            jobs: JobKeyTasksStore.all(defaults: defaults),
            templates: DayTemplatesStore.all(defaults: defaults),
            routineTitles: RecurrenceService.allSeries(in: context).filter { !$0.isDiscontinued }.map(\.title),
            standards: StandardListStorage.decode(defaults.string(forKey: SettingsKey.standardLists) ?? ""),
            processSteps: AskStepsStorage.decode(defaults.string(forKey: SettingsKey.askStoreSteps) ?? ""))
    }

    /// Adds the ticked parts of a setup. Teams, key tasks and templates go to the Planner, lists to
    /// Standards, and repeating tasks start today. Nothing already here is replaced or removed.
    @discardableResult
    static func add(_ package: SetupPackage, selected: Set<String>, in context: ModelContext,
                    defaults: UserDefaults = AppGroup.defaults, now: Date = Date()) -> SetupMerge.Result {
        let result = SetupMerge.apply(package, selected: selected, current: current(in: context, defaults: defaults))
        if let teams = result.teams { PlannerTeamsStore.save(teams, defaults: defaults) }
        if let jobs = result.jobs { JobKeyTasksStore.save(jobs, defaults: defaults) }
        if let templates = result.templates { DayTemplatesStore.save(templates, defaults: defaults) }
        if let standards = result.standards { defaults.set(JSONStorage.encode(standards), forKey: SettingsKey.standardLists) }
        if let steps = result.processSteps { defaults.set(JSONStorage.encode(steps), forKey: SettingsKey.askStoreSteps) }
        for routine in result.routines {
            RecurrenceService.createSeries(title: routine.title, details: "", rule: routine.rule, anchor: now,
                                           timeMinutes: routine.timeMinutes, kind: routine.kind, category: routine.category,
                                           priority: routine.priority, quadrant: nil, associate: nil,
                                           department: routine.department, in: context)
        }
        return result
    }

    /// Writes the setup to a temporary file named "Coach Spark setup.coachsetup", for the share sheet.
    /// Its own extension means tapping it on another iPhone opens Coach Spark (see IncomingSetup.swift).
    static func writeFile(_ package: SetupPackage) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SharedSetup", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(SetupPackage.fileName)
        try package.encoded().write(to: url, options: .atomic)
        return url
    }
}
