import AppIntents
import Foundation
import SwiftData
import SecondBrainCore

// Actions for the Shortcuts app (not Siri phrases: an app can have only ten of those, and they're
// taken). Mark a task done or move it to your next shift by picking it from your open tasks, and add
// something to the Inbox exactly as given. Useful in automations, on the Home Screen or the Action button.

/// One of your open tasks, to pick in a shortcut.
struct OpenTaskEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Task"
    static var defaultQuery = OpenTaskQuery()

    let id: UUID
    let title: String
    /// "Today 3:00 PM", "Overdue · Mon" or "No date".
    let detail: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(detail)")
    }

    init(_ snapshot: TaskSnapshot, now: Date = Date(), calendar: Calendar = .current) {
        id = snapshot.id
        title = snapshot.title
        var text = snapshot.dueDate.map { RelativeDateText.dueText(due: $0, hasTime: snapshot.hasDueTime, now: now, calendar: calendar) }
            ?? "No date"
        if snapshot.isOverdue(now: now, calendar: calendar) { text = "Overdue · " + text }
        detail = text
    }

    /// Open tasks, soonest due first, up to 50.
    @MainActor
    static func open() -> [OpenTaskEntity] {
        let context = PersistenceController.shared.mainContext
        let snapshots = TaskActions.openTasks(in: context).map(\.snapshot).sortedByDue()
        return snapshots.prefix(50).map { OpenTaskEntity($0) }
    }
}

struct OpenTaskQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [OpenTaskEntity] {
        let context = PersistenceController.shared.mainContext
        return identifiers.compactMap { TaskActions.task(with: $0, in: context) }.map { OpenTaskEntity($0.snapshot) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [OpenTaskEntity] {
        let wanted = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let all = OpenTaskEntity.open()
        return wanted.isEmpty ? all : all.filter { $0.title.lowercased().contains(wanted) }
    }

    @MainActor
    func suggestedEntities() async throws -> [OpenTaskEntity] {
        OpenTaskEntity.open()
    }
}

/// "Mark a task done" in the Shortcuts app: pick one of your open tasks.
struct MarkTaskDoneIntent: AppIntent {
    static var title: LocalizedStringResource = "Mark a Task Done"
    static var description = IntentDescription("Marks one of your open Coach Spark tasks as done. You can reopen it in the app.")

    @Parameter(title: "Task", requestValueDialog: IntentDialog("Which task?"))
    var task: OpenTaskEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: TaskShortcuts.markDone(task.id, in: PersistenceController.shared.mainContext)))
    }
}

/// "Move a task to next shift" in the Shortcuts app: its due date and reminder move to your next
/// scheduled shift, skipping days off, like the widget's arrow.
struct MoveTaskToNextShiftIntent: AppIntent {
    static var title: LocalizedStringResource = "Move a Task to Next Shift"
    static var description = IntentDescription("Moves one of your open Coach Spark tasks to your next scheduled shift, skipping days off.")

    @Parameter(title: "Task", requestValueDialog: IntentDialog("Which task?"))
    var task: OpenTaskEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: TaskShortcuts.moveToNextShift(task.id, in: PersistenceController.shared.mainContext)))
    }
}

/// "Add to Inbox" in the Shortcuts app: saves exactly what you give it to the Inbox, with no date or
/// person, to sort later in Tasks › Inbox.
struct AddToInboxIntent: AppIntent {
    static var title: LocalizedStringResource = "Add to Inbox"
    static var description = IntentDescription("Saves a task to your Coach Spark Inbox exactly as given, with no date or person, to sort later.")

    @Parameter(title: "Task", requestValueDialog: IntentDialog("What should I add?"))
    var text: String

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: IntentDialog(stringLiteral: TaskShortcuts.addToInbox(text, in: PersistenceController.shared.mainContext)))
    }
}

/// What the task shortcuts do, shared with tests.
@MainActor
enum TaskShortcuts {
    static func markDone(_ id: UUID, in context: ModelContext) -> String {
        guard let task = TaskActions.task(with: id, in: context) else { return "I couldn't find that task." }
        guard task.isOpen else { return "“\(task.displayTitle)” is already done." }
        TaskActions.complete(task, in: context)
        return "Marked “\(task.displayTitle)” done."
    }

    static func moveToNextShift(_ id: UUID, in context: ModelContext, now: Date = Date()) -> String {
        guard let task = TaskActions.task(with: id, in: context) else { return "I couldn't find that task." }
        guard task.isOpen else { return "“\(task.displayTitle)” is already done." }
        guard task.category != .safety else {
            return "“\(task.displayTitle)” is a safety item, so it stays where it is. Open Coach Spark to move it."
        }
        TaskActions.carryForward([task], to: AppSettings.nextShiftDay(after: now), in: context, from: "Shortcuts")
        let label = AppSettings.nextShiftLabel(after: now)   // "Tomorrow" or "Thu"
        return "Moved “\(task.displayTitle)” to \(label == "Tomorrow" ? "tomorrow" : label)."
    }

    static func addToInbox(_ text: String, in context: ModelContext) -> String {
        guard let task = CaptureSaver.saveToInbox(text, in: context) else { return "I didn't catch anything to add." }
        var reply = "Added “\(task.displayTitle)” to your Inbox."
        if let notice = SensitiveContent.check(task.title) { reply += " Heads up: " + notice.message }
        return reply
    }
}
