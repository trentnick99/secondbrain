import SwiftData
import XCTest
@testable import SecondBrain

/// Undo, quick moves, Select, "Already on your list" and Inbox sorting, against an in-memory store.
@MainActor
final class TasksTests: XCTestCase {
    var container: ModelContainer!
    var context: ModelContext!

    override func setUp() async throws {
        container = PersistenceController.makeInMemory()
        context = ModelContext(container)
        DataChange.handlers = []
    }

    override func tearDown() async throws {
        context = nil
        container = nil
    }

    private var tomorrow: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))!
    }

    private func task(_ title: String, due: Date? = nil, hasTime: Bool = false, status: TaskStatus = .notStarted,
                      category: TaskCategory = .general) -> TaskItem {
        let t = TaskItem(title: title, status: status)
        t.dueDate = due
        t.hasDueTime = hasTime && due != nil
        t.category = category
        context.insert(t)
        TaskActions.log(.created, "Created", task: t, in: context)
        try? context.save()
        return t
    }

    private func history(_ t: TaskItem) -> [String] { (t.activity ?? []).map(\.summary) }

    // MARK: Undo

    func testUndoCompletePutsTheTaskBackAsItWas() throws {
        let t = task("Work the steel in aisle 9", due: Date())
        t.delegatedTo = "Marcus"
        t.status = .waiting
        try context.save()
        let before = TaskUndo.capture([t])
        XCTAssertTrue(TaskActions.complete(t, in: context))
        XCTAssertEqual(t.status, .completed)

        XCTAssertEqual(TaskUndo.restore(before, in: context), 1)
        XCTAssertEqual(t.status, .waiting, "Back to waiting on Marcus, not just “not started”")
        XCTAssertNil(t.completedAt)
        XCTAssertFalse(history(t).contains { $0.hasPrefix("Completed") }, "The undone completion leaves no history")
        XCTAssertEqual(history(t), ["Created"])
    }

    func testUndoingAFollowUpRemovesTheResolvedEntryFromThePersonsHistory() throws {
        let dana = Associate(name: "Dana Reyes")
        context.insert(dana)
        let t = task("Get back to Dana about her schedule", due: Date())
        t.kind = .followUp
        t.associate = dana
        try context.save()
        let before = TaskUndo.capture([t])
        TaskActions.complete(t, in: context)
        XCTAssertTrue((dana.activity ?? []).contains { $0.summary.hasPrefix("Resolved") })

        TaskUndo.restore(before, in: context)
        XCTAssertTrue(t.isOpen)
        XCTAssertFalse((dana.activity ?? []).contains { $0.summary.hasPrefix("Resolved") })
    }

    func testUndoMoveRestoresTheDateReminderAndPostponementCount() throws {
        let due = DateMath(calendar: .current).date(on: Date(), minutes: 12 * 60)   // today at noon
        let t = task("Cover the open SCO shifts", due: due, hasTime: true)
        t.reminderDate = due
        try context.save()
        let before = TaskUndo.capture([t])
        let choice = QuickDates.tomorrow(now: Date(), calendar: .current, schedule: nil)
        TaskActions.push(t, to: choice, in: context)
        XCTAssertEqual(t.rescheduleCount, 1)
        XCTAssertTrue(Calendar.current.isDate(t.dueDate!, inSameDayAs: tomorrow))

        TaskUndo.restore(before, in: context)
        XCTAssertEqual(t.dueDate, due)
        XCTAssertTrue(t.hasDueTime)
        XCTAssertEqual(t.reminderDate, due)
        XCTAssertEqual(t.rescheduleCount, 0)
    }

    func testUndoArchiveBringsItBack() throws {
        let t = task("Reorganize the old training binder", status: .inProgress)
        let before = TaskUndo.capture([t])
        TaskActions.archive(t, in: context)
        XCTAssertEqual(t.status, .archived)
        TaskUndo.restore(before, in: context)
        XCTAssertEqual(t.status, .inProgress)
        XCTAssertNil(t.archivedAt)
    }

    func testUndoSkipsATaskDeletedInTheMeantime() throws {
        let t = task("Reprint missing shelf labels")
        let before = TaskUndo.capture([t])
        TaskActions.complete(t, in: context)
        TaskActions.delete(t, in: context)
        XCTAssertEqual(TaskUndo.restore(before, in: context), 0)
    }

    // MARK: Quick moves

    func testLaterTodayMovesTheTimeAndTheReminderTogether() throws {
        let cal = Calendar.current
        let due = cal.date(byAdding: .minute, value: 30, to: Date())!
        let t = task("Restock the water", due: due, hasTime: true)
        t.reminderDate = cal.date(byAdding: .minute, value: -10, to: due)
        try context.save()
        let later = cal.date(byAdding: .minute, value: 90, to: due)!
        let choice = QuickDate(kind: .laterToday, date: later, title: "Later today", detail: "")
        TaskActions.push(t, to: choice, in: context)
        XCTAssertEqual(t.dueDate, later)
        XCTAssertTrue(t.hasDueTime)
        XCTAssertEqual(t.reminderDate, cal.date(byAdding: .minute, value: -10, to: later), "The reminder keeps its lead time")
        XCTAssertEqual(t.rescheduleCount, 0, "Later the same day isn't a postponement")
    }

    func testPushChoicesAlwaysCarryTheirDates() {
        let choices = TaskActions.pushChoices(for: nil)
        XCTAssertTrue(choices.contains { $0.kind == .tomorrow })
        XCTAssertTrue(choices.allSatisfy { !$0.detail.isEmpty }, "Each choice shows the date it means")
    }

    // MARK: Select

    func testMovingSeveralKeepsEachTimeOfDayAndSkipsFinishedOnes() throws {
        let cal = Calendar.current
        let timed = task("Truck at 2", due: DateMath(calendar: cal).date(on: Date(), minutes: 14 * 60), hasTime: true)
        let allDay = task("Zone the front", due: Date())
        let done = task("Huddle", due: Date(), status: .completed)
        let moved = TaskActions.move([timed, allDay, done], to: tomorrow, in: context)
        XCTAssertEqual(moved, 2)
        XCTAssertTrue(cal.isDate(timed.dueDate!, inSameDayAs: tomorrow))
        XCTAssertEqual(cal.component(.hour, from: timed.dueDate!), 14)
        XCTAssertTrue(cal.isDate(allDay.dueDate!, inSameDayAs: tomorrow))
        XCTAssertTrue(cal.isDateInToday(done.dueDate!), "Finished work isn't moved")
    }

    func testCompletingSeveralCanBeUndoneTogether() throws {
        let a = task("Fill holes in dairy", due: Date())
        let b = task("Wet floor by the restrooms", due: Date(), category: .safety)
        XCTAssertTrue(TaskActions.isSafety(b))
        XCTAssertFalse(TaskActions.isSafety(a))
        let before = TaskUndo.capture([a, b])
        XCTAssertEqual(TaskActions.complete([a, b], in: context), 2)
        XCTAssertEqual(TaskUndo.restore(before, in: context), 2)
        XCTAssertTrue(a.isOpen && b.isOpen)
    }

    func testSettingPriorityOnSeveralCanBeUndone() throws {
        let a = task("Freight plan")
        let before = TaskUndo.capture([a])
        TaskActions.setPriority([a], .high, in: context)
        XCTAssertEqual(a.priority, .high)
        TaskUndo.restore(before, in: context)
        XCTAssertEqual(a.priority, .normal)
    }

    // MARK: Already on your list

    func testOpenTasksAreCheckedForOneLikeTheCapture() throws {
        _ = task("Zone the front", due: Date())
        _ = task("Zone the front end", status: .completed)
        let open = try context.fetch(TaskQueries.open())
        XCTAssertEqual(open.count, 1, "Finished work isn't compared")
        let match = SimilarTasks.bestMatch(for: "zone the front", among: open.map(\.snapshot))
        XCTAssertEqual(match?.title, "Zone the front")
        XCTAssertNil(SimilarTasks.bestMatch(for: "Zone aisle 6", among: open.map(\.snapshot)))
    }

    // MARK: Inbox sort

    func testSortingAnInboxHandOffKeepsItWaitingAndNeverMakesATeamAContact() throws {
        let inbox = try XCTUnwrap(CaptureSaver.saveToInbox("Have Stock 2 work the remix tonight", in: context))
        let draft = CaptureSaver.suggestion(for: inbox, knownAssociates: [])
        XCTAssertEqual(draft.delegateTo, "Stock 2")
        CaptureSaver.apply(draft, to: inbox, in: context)
        XCTAssertEqual(inbox.delegatedTo, "Stock 2")
        XCTAssertEqual(inbox.status, .waiting)
        XCTAssertFalse(inbox.delegationConfirmed, "A hand-off is never assumed accepted")
        XCTAssertNil(inbox.associate)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Associate>()).isEmpty, "A team never becomes a contact")
    }

    func testSortingARepeatingInboxItemMakesARepeatingTaskAndKeepsTheItem() throws {
        let inbox = try XCTUnwrap(CaptureSaver.saveToInbox("Remind me every Monday to review safety observations", in: context))
        let draft = CaptureSaver.suggestion(for: inbox, knownAssociates: [])
        XCTAssertNotNil(draft.recurrence)
        CaptureSaver.apply(draft, to: inbox, in: context)
        let series = try context.fetch(FetchDescriptor<RecurrenceSeries>())
        XCTAssertEqual(series.count, 1)
        XCTAssertEqual(inbox.status, .archived, "The Inbox item is archived, not deleted")
        XCTAssertTrue(history(inbox).contains { $0.hasPrefix("Made into a repeating task") })
    }

    func testSortingANoteFromTheInboxSavesANote() throws {
        let inbox = try XCTUnwrap(CaptureSaver.saveToInbox("note: order more labels", in: context))
        CaptureSaver.apply(CaptureSaver.suggestion(for: inbox, knownAssociates: []), to: inbox, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Note>()).count, 1)
        XCTAssertEqual(inbox.status, .archived)
    }
}
