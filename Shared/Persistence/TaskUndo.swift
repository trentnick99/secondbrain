import Foundation
import SwiftData
import SecondBrainCore

/// How a task looked just before a quick action (complete, archive, move, priority), so the action can be
/// taken back from the Undo toast. Kept in memory only, for a few seconds.
struct TaskUndoState {
    let taskID: UUID
    let status: TaskStatus
    let completedAt: Date?
    let archivedAt: Date?
    let dueDate: Date?
    let hasDueTime: Bool
    let reminderDate: Date?
    let rescheduleCount: Int
    let priority: TaskPriority
    let isUrgent: Bool
    let isImportant: Bool
    let classificationReasons: String
    let updatedAt: Date
    /// History entries that already existed; anything newer was written by the action being undone.
    let activityIDs: Set<UUID>
    let associateLastInteraction: Date?

    @MainActor
    init(_ task: TaskItem) {
        taskID = task.id
        status = task.status
        completedAt = task.completedAt
        archivedAt = task.archivedAt
        dueDate = task.dueDate
        hasDueTime = task.hasDueTime
        reminderDate = task.reminderDate
        rescheduleCount = task.rescheduleCount
        priority = task.priority
        isUrgent = task.isUrgent
        isImportant = task.isImportant
        classificationReasons = task.classificationReasons
        updatedAt = task.updatedAt
        activityIDs = Set((task.activity ?? []).map(\.id))
        associateLastInteraction = task.associate?.lastInteractionAt
    }
}

@MainActor
enum TaskUndo {
    static func capture(_ tasks: [TaskItem]) -> [TaskUndoState] { tasks.map { TaskUndoState($0) } }

    /// Puts each task back the way it was and removes the history the action wrote, as if it hadn't
    /// happened. A task deleted in the meantime is skipped. Returns how many were put back.
    @discardableResult
    static func restore(_ states: [TaskUndoState], in context: ModelContext) -> Int {
        var restored = 0
        for state in states {
            guard let task = TaskActions.task(with: state.taskID, in: context) else { continue }
            task.status = state.status
            task.completedAt = state.completedAt
            task.archivedAt = state.archivedAt
            task.dueDate = state.dueDate
            task.hasDueTime = state.hasDueTime
            task.reminderDate = state.reminderDate
            task.rescheduleCount = state.rescheduleCount
            task.priority = state.priority
            task.isUrgent = state.isUrgent
            task.isImportant = state.isImportant
            task.classificationReasons = state.classificationReasons
            task.updatedAt = state.updatedAt   // untouched repeating copies stay untouched
            for event in task.activity ?? [] where !state.activityIDs.contains(event.id) {
                context.delete(event)
            }
            if let person = task.associate {
                person.lastInteractionAt = state.associateLastInteraction
            }
            restored += 1
        }
        if restored > 0 { TaskActions.save(context) }
        return restored
    }
}
