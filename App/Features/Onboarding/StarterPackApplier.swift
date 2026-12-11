import Foundation
import SwiftData
import SecondBrainCore

/// Adds what you picked from a starter pack: key tasks go into Key tasks by job (through its store),
/// and routines become recurring tasks. Nothing you already have is added twice.
@MainActor
enum StarterPackApplier {
    struct Result: Equatable {
        var addedTasks = 0
        var addedJobs = 0
        var addedRoutines = 0
        /// Your key tasks before, for Undo.
        var previousLists: [JobKeyTasks] = []

        var isEmpty: Bool { addedTasks == 0 && addedRoutines == 0 }

        /// "Added 12 key tasks for 4 jobs and 2 routines."
        var summary: String {
            if isEmpty { return "You already have everything you picked." }
            var parts: [String] = []
            if addedTasks > 0 {
                parts.append("\(addedTasks) key task\(addedTasks == 1 ? "" : "s")"
                             + (addedJobs > 0 ? " (\(addedJobs) new job\(addedJobs == 1 ? "" : "s"))" : ""))
            }
            if addedRoutines > 0 { parts.append("\(addedRoutines) routine\(addedRoutines == 1 ? "" : "s")") }
            return "Added " + parts.joined(separator: " and ") + "."
        }
    }

    /// Titles of the recurring tasks you have, to leave out routines you already repeat.
    static func routineTitles(in context: ModelContext) -> [String] {
        RecurrenceService.allSeries(in: context).map(\.title)
    }

    /// Routines from Suggested routines or a starter pack you've already added.
    static func addedRoutineIDs(defaults: UserDefaults = AppGroup.defaults) -> Set<String> {
        RolePlaybook.currentIDs(SeasonPlanStore.keys(defaults.string(forKey: SettingsKey.routinesAdded) ?? ""))
    }

    @discardableResult
    static func apply(jobs: [StarterJob], routines: [RoutineSuggestion], defaults: UserDefaults = AppGroup.defaults,
                      in context: ModelContext) -> Result {
        var result = Result()
        let before = JobKeyTasksStore.all(defaults: defaults)
        result.previousLists = before
        let merge = StarterPacks.merging(jobs, into: before)
        if merge.addedTasks > 0 {
            JobKeyTasksStore.save(merge.lists, defaults: defaults)
            result.addedTasks = merge.addedTasks
            result.addedJobs = merge.addedJobs
        }

        var keys = addedRoutineIDs(defaults: defaults)
        let fresh = StarterPacks.missingRoutines(routines, existingTitles: routineTitles(in: context), addedIDs: keys)
        for routine in fresh {
            RecurrenceService.createSeries(
                title: routine.title, details: "Starter routine — change or remove it any time.",
                rule: routine.recurrence, anchor: Date(), timeMinutes: nil, kind: .task,
                category: routine.category, priority: .normal, quadrant: nil, associate: nil,
                department: routine.area ?? "", in: context)
            keys.insert(routine.id)
        }
        if !fresh.isEmpty {
            defaults.set(SeasonPlanStore.joined(keys), forKey: SettingsKey.routinesAdded)
            result.addedRoutines = fresh.count
        }
        return result
    }

    /// Puts your key tasks back the way they were before the pack was added. Routines stay; stop
    /// them from the task itself or Tasks › ⋯ › Recurring.
    static func undoKeyTasks(_ result: Result, defaults: UserDefaults = AppGroup.defaults) {
        JobKeyTasksStore.save(result.previousLists, defaults: defaults)
    }
}
