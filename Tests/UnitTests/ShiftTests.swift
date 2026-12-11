import SwiftData
import XCTest
@testable import SecondBrain
import SecondBrainCore

/// The shout-out log (saved, deduplicated, backed up, removed by Delete all data), the start-of-shift
/// steps, and End My Shift keeping one log per day.
@MainActor
final class ShiftTests: XCTestCase {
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

    private func defaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "shift-\(UUID())"))
    }

    // MARK: Shout-out log

    func testShoutOutsAreSavedOnceAndDeletedOnlyWhenAsked() throws {
        let store = try defaults()
        let now = Date()
        let added = RecognitionStore.add([ShoutOut(name: "Dana", why: "Crushed the frozen truck", date: now),
                                          ShoutOut(name: "  ", why: "No name", date: now)], defaults: store)
        XCTAssertEqual(added, 1, "A shout-out needs a name")
        XCTAssertEqual(RecognitionStore.add([ShoutOut(name: "dana", why: "crushed the frozen truck", date: now)], defaults: store), 0,
                       "Saving the same huddle twice doesn't count anyone twice")
        let saved = RecognitionStore.all(defaults: store)
        XCTAssertEqual(saved.map(\.name), ["Dana"])

        RecognitionStore.remove(id: saved[0].id, defaults: store)
        XCTAssertTrue(RecognitionStore.all(defaults: store).isEmpty)
        XCTAssertNil(store.string(forKey: SettingsKey.recognitionLog), "An empty log leaves nothing behind")
        RecognitionStore.restore(saved[0], defaults: store)
        XCTAssertEqual(RecognitionStore.all(defaults: store).map(\.id), [saved[0].id])
    }

    func testShoutOutsAreInBackupsMergeAndDeleteAllRemovesThem() throws {
        let source = try defaults()
        let dana = ShoutOut(name: "Dana", why: "Truck", date: Date())
        let luis = ShoutOut(name: "Luis", why: "Lunches", date: Date())
        RecognitionStore.save([dana, luis], defaults: source)
        let data = try BackupService.makeBackup(from: context, defaults: source)

        let target = try defaults()
        let marcus = ShoutOut(name: "Marcus", why: "Zoning", date: Date())
        RecognitionStore.save([marcus, dana], defaults: target)
        _ = try BackupService.restore(data, into: ModelContext(PersistenceController.makeInMemory()), defaults: target)
        XCTAssertEqual(Set(RecognitionStore.all(defaults: target).map(\.name)), ["Marcus", "Dana", "Luis"],
                       "What the phone has is kept; what's missing is added once")
        XCTAssertEqual(RecognitionStore.all(defaults: target).count, 3)

        BackupService.deleteEverything(in: context, defaults: target, backupsFolder: nil, photosFolder: nil)
        XCTAssertTrue(RecognitionStore.all(defaults: target).isEmpty)
    }

    // MARK: Start of shift

    func testStartOfShiftStepsAreKeptForTheDay() throws {
        let store = try defaults()
        ShiftStartStore.mark(.huddle, defaults: store)
        ShiftStartStore.mark(.huddle, defaults: store)
        ShiftStartStore.mark(.walk, defaults: store)
        let state = ShiftStartStore.state(from: store.string(forKey: SettingsKey.shiftStartDay) ?? "")
        XCTAssertEqual(state.marked, [.huddle, .walk])
        XCTAssertFalse(state.hidden)

        // Yesterday's ticks never carry over.
        let old = ShiftStart.DayState(day: "2000-01-01", marked: [.huddle], hidden: true)
        let fresh = ShiftStartStore.state(from: JSONStorage.encode(old))
        XCTAssertTrue(fresh.marked.isEmpty)
        XCTAssertFalse(fresh.hidden)
    }

    // MARK: End My Shift

    func testFinishingTwiceKeepsOneLogAndOneNotePerChange() throws {
        let now = Date()
        ShiftLogRecorder.record(completed: 4, carried: 2, openCommitments: 1, notes: "Baler is full", in: context, now: now)
        ShiftLogRecorder.record(completed: 6, carried: 1, openCommitments: 1, notes: "Baler is full ", in: context,
                                now: now.addingTimeInterval(60))
        try context.save()

        let logs = try context.fetch(FetchDescriptor<ShiftLog>())
        XCTAssertEqual(logs.count, 1, "The weekly review counts one shift, not two")
        XCTAssertEqual(logs[0].completedCount, 6)
        XCTAssertEqual(logs[0].carriedForwardCount, 3, "Carried items add up")
        XCTAssertEqual(try context.fetch(FetchDescriptor<Note>()).count, 1, "The same notes aren't saved twice")
        XCTAssertEqual(ShiftLogRecorder.todaysLog(in: context, now: now)?.reflection, "Baler is full ")

        ShiftLogRecorder.record(completed: 6, carried: 0, openCommitments: 0, notes: "Baler is full. Call it in.", in: context,
                                now: now.addingTimeInterval(120))
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<Note>()).count, 2, "Changed notes are saved again")
        XCTAssertEqual(try context.fetch(FetchDescriptor<ShiftLog>()).count, 1)
    }

    func testLastShiftNotesShowAtTheNextShift() throws {
        let cal = Calendar.current
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date())))
        let ended = try XCTUnwrap(cal.date(byAdding: .hour, value: 17, to: yesterday))
        ShiftLogRecorder.record(completed: 3, carried: 0, openCommitments: 0, notes: "Dairy cooler door sticks",
                                in: context, now: ended)
        try context.save()
        let logs = try context.fetch(FetchDescriptor<ShiftLog>())
        let start = try XCTUnwrap(cal.date(byAdding: .hour, value: 7, to: cal.startOfDay(for: Date())))
        let note = ShiftStart.lastShiftNote(logs.map { (endedAt: $0.endedAt, text: $0.reflection) }, shiftStart: start)
        XCTAssertEqual(note?.text, "Dairy cooler door sticks")
    }
}
