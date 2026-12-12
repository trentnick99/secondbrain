import SwiftData
import XCTest
@testable import SecondBrain
import SecondBrainCore

/// Your own start-of-shift steps: kept in settings, in backups and removed by Delete all data; ticked
/// for the shift's day (a late tap from the widget or Watch is ignored); and sent to the Watch with
/// which steps can be ticked there.
@MainActor
final class Shift2Tests: XCTestCase {
    var container: ModelContainer!
    var context: ModelContext!
    /// The shift windows are read from the shared settings, so each test sets its own schedule there
    /// (2–11 PM every day) instead of depending on what the simulator or another test left behind.
    private var savedSchedule: String?

    override func setUp() async throws {
        container = PersistenceController.makeInMemory()
        context = ModelContext(container)
        DataChange.handlers = []
        savedSchedule = AppGroup.defaults.string(forKey: SettingsKey.shiftSchedule)
        let everyDay = ShiftSchedule(shifts: Array(repeating: ShiftTime(startHour: 14, endHour: 23), count: 7))
        AppGroup.defaults.set(ScheduleStorage.encode(everyDay), forKey: SettingsKey.shiftSchedule)
    }

    override func tearDown() async throws {
        if let savedSchedule {
            AppGroup.defaults.set(savedSchedule, forKey: SettingsKey.shiftSchedule)
        } else {
            AppGroup.defaults.removeObject(forKey: SettingsKey.shiftSchedule)
        }
        context = nil
        container = nil
    }

    private func defaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "shift2-\(UUID())"))
    }

    func testTheStepListIsSavedAndTheBuiltInStepsLeaveNothingBehind() throws {
        let store = try defaults()
        XCTAssertEqual(ShiftStepsStore.load(defaults: store), .standard, "No saved list: the four built-in steps")

        var list = ShiftStart.StepList.standard
        list.add("Count the registers", id: "registers")
        list.setHidden("walk", true)
        ShiftStepsStore.save(list, defaults: store)
        XCTAssertEqual(ShiftStepsStore.load(defaults: store), list)
        XCTAssertEqual(ShiftStart.items(.init(), list: ShiftStepsStore.load(defaults: store)).map(\.id),
                       ["team", "topThree", "huddle", "registers"])

        ShiftStepsStore.save(.standard, defaults: store)
        XCTAssertNil(store.string(forKey: SettingsKey.shiftStartSteps), "Back to the built-in steps leaves nothing saved")
    }

    func testYourStepsAreTickedForTheShiftAndALateTapIsIgnored() throws {
        let store = try defaults()
        XCTAssertTrue(ShiftStartStore.set("registers", done: true, defaults: store))
        XCTAssertFalse(ShiftStartStore.set("registers", done: true, defaults: store), "Already ticked")
        XCTAssertTrue(ShiftStartStore.set("huddle", done: true, defaults: store))
        var state = ShiftStartStore.load(defaults: store)
        XCTAssertEqual(state.ticked, ["registers"])
        XCTAssertEqual(state.marked, [.huddle])

        XCTAssertFalse(ShiftStartStore.set("registers", done: false, day: "2000-01-01", defaults: store),
                       "A tap for a shift that's over doesn't change this one")
        XCTAssertTrue(ShiftStartStore.load(defaults: store).ticked.contains("registers"))
        XCTAssertTrue(ShiftStartStore.set("registers", done: false, day: state.day, defaults: store))
        state = ShiftStartStore.load(defaults: store)
        XCTAssertTrue(state.ticked.isEmpty)
        XCTAssertEqual(state.marked, [.huddle], "Unticking your own step leaves the huddle alone")
    }

    func testStepsAreInBackupsMergeAndDeleteAllRemovesThem() throws {
        let source = try defaults()
        var theirs = ShiftStart.StepList.standard
        theirs.add("Check temp logs", id: "temps")
        theirs.rename("team", to: "Plan the team")
        ShiftStepsStore.save(theirs, defaults: source)
        let data = try BackupService.makeBackup(from: context, defaults: source)

        let empty = try defaults()
        _ = try BackupService.restore(data, into: ModelContext(PersistenceController.makeInMemory()), defaults: empty)
        XCTAssertEqual(ShiftStepsStore.load(defaults: empty), theirs, "A phone with no list takes the backup's")

        let target = try defaults()
        var mine = ShiftStart.StepList.standard
        mine.add("Count the registers", id: "registers")
        ShiftStepsStore.save(mine, defaults: target)
        _ = try BackupService.restore(data, into: ModelContext(PersistenceController.makeInMemory()), defaults: target)
        let merged = ShiftStepsStore.load(defaults: target)
        XCTAssertEqual(merged.entries.map(\.title),
                       ["Plan who's on what", "Pick today's top 3", "Hold the huddle", "Walk the floor", "Count the registers", "Check temp logs"],
                       "The phone's list is kept and the backup's own steps are added")

        BackupService.deleteEverything(in: context, defaults: target, backupsFolder: nil, photosFolder: nil)
        XCTAssertNil(target.string(forKey: SettingsKey.shiftStartSteps))
        XCTAssertEqual(ShiftStepsStore.load(defaults: target), .standard)
    }

    func testTheWatchGetsTheStepsAndWhichCanBeTickedThere() throws {
        let store = try defaults()
        var list = ShiftStart.StepList.standard
        list.add("Check temp logs", id: "temps")
        list.setHidden("walk", true)
        ShiftStepsStore.save(list, defaults: store)
        // Half an hour before the next shift on the schedule, whatever it is.
        guard let window = ShiftStartStore.upcomingWindows(now: Date()).first(where: { $0.start > Date() }) else {
            throw XCTSkip("No shift on the schedule this week")
        }
        let now = window.start.addingTimeInterval(-30 * 60)

        let payload = ShiftStartStore.watchPayload(in: context, now: now, defaults: store)
        let day = try XCTUnwrap(payload["day"] as? String)
        XCTAssertEqual(day, TeamDayPlan.dayKey(window.start, calendar: .current))
        let steps = try XCTUnwrap(payload["steps"] as? [[String: Any]])
        XCTAssertEqual(steps.compactMap { $0["id"] as? String }, ["team", "topThree", "huddle", "temps"], "Hidden steps aren't sent")
        let temps = try XCTUnwrap(steps.last)
        XCTAssertEqual(temps["hand"] as? Bool, true, "Your own steps can be ticked from the wrist")
        XCTAssertEqual(temps["done"] as? Bool, false)
        let opens = try XCTUnwrap(payload["opens"] as? Double)
        XCTAssertEqual(opens, window.start.addingTimeInterval(-3600).timeIntervalSince1970, accuracy: 1)

        // Ticked on the watch for that shift: the next payload shows it done.
        XCTAssertTrue(ShiftStartStore.set("temps", done: true, day: day, now: now, defaults: store))
        let after = try XCTUnwrap(ShiftStartStore.watchPayload(in: context, now: now, defaults: store)["steps"] as? [[String: Any]])
        XCTAssertEqual(after.last?["done"] as? Bool, true)

        // Hidden for today on Home, or the card turned off: the watch shows nothing.
        var state = ShiftStartStore.load(now: now, defaults: store)
        state.hidden = true
        ShiftStartStore.save(state, defaults: store)
        XCTAssertTrue(ShiftStartStore.watchPayload(in: context, now: now, defaults: store).isEmpty)
        state.hidden = false
        ShiftStartStore.save(state, defaults: store)
        store.set(false, forKey: SettingsKey.shiftStartCard)
        XCTAssertTrue(ShiftStartStore.watchPayload(in: context, now: now, defaults: store).isEmpty)
    }
}
