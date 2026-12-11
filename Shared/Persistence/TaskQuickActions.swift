import Foundation
import SwiftData
import SecondBrainCore

/// Quick moves and actions on several tasks at once. Every one goes through the same rules as
/// `TaskActions` (history, postponement counts, reminders), and nothing here runs without the
/// person choosing it.
@MainActor
extension TaskActions {
    /// Later today (for a timed task), Tomorrow, Next shift and Next week, each with its date, from
    /// your schedule and week start.
    static func pushChoices(for task: TaskItem?, now: Date = Date()) -> [QuickDate] {
        QuickDates.pushChoices(dueDate: task?.dueDate, hasDueTime: task?.hasDueTime ?? false, now: now,
                               calendar: .current, schedule: AppSettings.shiftSchedule,
                               weekStartsOn: AppSettings.weekStartsOn)
    }

    /// Moves a task to a quick choice. "Later today" moves the due time, and any reminder with it;
    /// the other choices move the day and keep the time of day.
    static func push(_ task: TaskItem, to choice: QuickDate, in context: ModelContext, now: Date = Date()) {
        guard choice.kind == .laterToday, let due = task.dueDate, task.hasDueTime else {
            reschedule(task, to: choice.date, in: context, now: now)
            return
        }
        let delta = choice.date.timeIntervalSince(due)
        task.dueDate = choice.date
        if let reminder = task.reminderDate {
            let moved = reminder.addingTimeInterval(delta)
            task.reminderDate = moved > now ? moved : nil
        }
        if task.status == .inbox || task.status == .deferred { task.status = .notStarted }
        task.updatedAt = now
        log(.rescheduled, "Moved to \(RelativeDateText.timeText(choice.date, calendar: .current))", task: task, in: context, date: now)
        reclassifyIfAutomatic(task, now: now)
        save(context)
    }

    /// Safety items are never moved or finished in bulk without the person seeing them called out.
    static func isSafety(_ task: TaskItem) -> Bool { task.category == .safety }

    /// Completes the open ones among `tasks`. Returns how many were completed.
    @discardableResult
    static func complete(_ tasks: [TaskItem], in context: ModelContext, now: Date = Date()) -> Int {
        var count = 0
        for task in tasks where task.isOpen {
            if complete(task, in: context, now: now) { count += 1 }
        }
        return count
    }

    /// Moves the open ones among `tasks` to `day`, each keeping its time of day. Returns how many moved.
    @discardableResult
    static func move(_ tasks: [TaskItem], to day: Date, in context: ModelContext, now: Date = Date()) -> Int {
        var count = 0
        for task in tasks where task.isOpen {
            reschedule(task, to: day, in: context, now: now)
            count += 1
        }
        return count
    }

    /// Sets the same priority on several tasks.
    static func setPriority(_ tasks: [TaskItem], _ priority: TaskPriority, in context: ModelContext) {
        for task in tasks { setPriority(task, priority, in: context) }
    }

    /// Archives several tasks (they stay in Archived and keep their history).
    @discardableResult
    static func archive(_ tasks: [TaskItem], in context: ModelContext) -> Int {
        var count = 0
        for task in tasks where task.status != .archived {
            archive(task, in: context)
            count += 1
        }
        return count
    }
}
