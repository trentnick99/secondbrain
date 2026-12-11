import XCTest
@testable import SecondBrainCore

/// "You already have this" in Quick Capture, and the one-tap date choices for pushing a task.
final class QuickActionsTests: XCTestCase {

    // MARK: - Similar open tasks

    func testSameWordsInAnyOrderAreSimilar() {
        XCTAssertTrue(SimilarTasks.isSimilar("Check dairy dates", "Check the dates in dairy"))
        XCTAssertTrue(SimilarTasks.isSimilar("Zone the front", "zone the FRONT!"))
        XCTAssertTrue(SimilarTasks.isSimilar("Clean up spill aisle 12", "Clean up the spill in aisle 12"))
    }

    func testMostlyTheSameWordsAreSimilar() {
        XCTAssertTrue(SimilarTasks.isSimilar("Zone the front", "Zone the front end"))
        XCTAssertTrue(SimilarTasks.isSimilar("Order pallet wrap", "Order more pallet wrap for receiving"))
        XCTAssertTrue(SimilarTasks.isSimilar("Fill holes in aisles 4", "Fill the holes in aisle 4"), "Plurals fold together")
    }

    func testDifferentTasksAreNotSimilar() {
        XCTAssertFalse(SimilarTasks.isSimilar("Zone aisle 5", "Zone aisle 6"), "A different aisle is a different task")
        XCTAssertFalse(SimilarTasks.isSimilar("Call Dana", "Call Marcus"))
        XCTAssertFalse(SimilarTasks.isSimilar("Work the truck", "Work the steel"))
        XCTAssertFalse(SimilarTasks.isSimilar("Zone", "Zone aisle 5 and the front end"), "One shared word isn't enough")
        XCTAssertFalse(SimilarTasks.isSimilar("", "Zone the front"))
        XCTAssertFalse(SimilarTasks.isSimilar("the", "the"), "Only filler words")
    }

    func testBestMatchIgnoresFinishedWork() {
        let tasks = [
            Fixtures.task("Zone the front", status: .completed, completedAt: Fixtures.now),
            Fixtures.task("Zone the front", status: .archived),
            Fixtures.task("Work the truck")
        ]
        XCTAssertNil(SimilarTasks.bestMatch(for: "Zone the front", among: tasks))
    }

    func testBestMatchPrefersTheClosestThenTheSoonest() {
        let later = Fixtures.task("Walk the sales floor", due: Fixtures.date(2026, 11, 25), recurring: true)
        let today = Fixtures.task("Walk the sales floor", due: Fixtures.date(2026, 11, 23), recurring: true)
        let looser = Fixtures.task("Walk the sales floor with Dana", due: Fixtures.date(2026, 11, 22))
        let match = SimilarTasks.bestMatch(for: "walk sales floor", among: [later, looser, today])
        XCTAssertEqual(match?.id, today.id, "The same words beat extra words; then the copy due soonest")
    }

    func testBestMatchFindsInboxItems() {
        let inbox = Fixtures.task("Order pallet wrap", status: .inbox)
        XCTAssertEqual(SimilarTasks.bestMatch(for: "Order more pallet wrap", among: [inbox])?.id, inbox.id)
    }

    func testCapturedTitleIsComparedWithoutItsDateWords() {
        let p = Fixtures.parse("Zone the front tomorrow")
        let existing = Fixtures.task("Zone the front", due: Fixtures.date(2026, 11, 23))
        XCTAssertNotNil(SimilarTasks.bestMatch(for: p.title, among: [existing]))
    }

    // MARK: - Quick dates

    private var weekdaysOnly: ShiftSchedule {
        // Mon–Fri 7–5, weekends off.
        ShiftSchedule(shifts: [nil, .opening, .opening, .opening, .opening, .opening, nil])
    }

    func testTomorrowAndNextWeekAlwaysShowTheirDates() {
        let choices = QuickDates.pushChoices(dueDate: nil, hasDueTime: false, now: Fixtures.now, calendar: Fixtures.calendar,
                                             schedule: nil, weekStartsOn: 1)
        XCTAssertEqual(choices.map(\.kind), [.tomorrow, .nextWeek])
        XCTAssertEqual(Fixtures.day(choices[0].date), "2026-11-24")
        XCTAssertEqual(choices[0].label, "Tomorrow · Tue, Nov 24")
        XCTAssertEqual(Fixtures.day(choices[1].date), "2026-11-30", "Next week starts on Monday the 30th")
    }

    func testNextShiftSkipsDaysOff() {
        let friday = Fixtures.date(2026, 11, 27, 15)
        let choices = QuickDates.pushChoices(dueDate: nil, hasDueTime: false, now: friday, calendar: Fixtures.calendar,
                                             schedule: weekdaysOnly, weekStartsOn: 1)
        XCTAssertEqual(choices.map(\.kind), [.tomorrow, .nextShift, .nextWeek])
        XCTAssertTrue(choices[0].detail.hasSuffix("day off"), "Tomorrow is Saturday, a day off")
        XCTAssertEqual(Fixtures.day(choices[1].date), "2026-11-30", "Next shift is Monday")
    }

    func testNoNextShiftChoiceWhenItIsTomorrow() {
        let choices = QuickDates.pushChoices(dueDate: nil, hasDueTime: false, now: Fixtures.now, calendar: Fixtures.calendar,
                                             schedule: weekdaysOnly, weekStartsOn: 1)
        XCTAssertFalse(choices.contains { $0.kind == .nextShift })
        XCTAssertFalse(choices[0].detail.contains("day off"))
    }

    func testNextWeekMovesToAWorkday() {
        // Works Tue–Sat only: next week's first weekday (Mon) is off, so Tuesday.
        let tueToSat = ShiftSchedule(shifts: [nil, nil, .opening, .opening, .opening, .opening, .opening])
        let next = QuickDates.nextWeek(now: Fixtures.now, calendar: Fixtures.calendar, schedule: tueToSat, weekStartsOn: 1)
        XCTAssertEqual(Fixtures.day(next.date), "2026-12-01")
        // A Saturday week start keeps Capture's meaning of "next week": the first weekday of it.
        let saturdayStart = QuickDates.nextWeek(now: Fixtures.now, calendar: Fixtures.calendar, schedule: nil, weekStartsOn: 7)
        XCTAssertEqual(Fixtures.day(saturdayStart.date), "2026-11-30")
    }

    func testLaterTodayOnlyForTimedTasks() {
        let cal = Fixtures.calendar
        // Due 2:00 PM today: an hour after the due time.
        let timed = QuickDates.laterToday(dueDate: Fixtures.date(2026, 11, 23, 14), hasDueTime: true, now: Fixtures.now, calendar: cal)
        XCTAssertEqual(Fixtures.time(timed?.date), "15:00")
        // Already late (due 9:07 AM, now 10:00): an hour from now, on the quarter hour.
        let late = QuickDates.laterToday(dueDate: Fixtures.date(2026, 11, 23, 9, 7), hasDueTime: true,
                                         now: Fixtures.date(2026, 11, 23, 10, 5), calendar: cal)
        XCTAssertEqual(Fixtures.time(late?.date), "11:15")
        XCTAssertNil(QuickDates.laterToday(dueDate: Fixtures.date(2026, 11, 23), hasDueTime: false, now: Fixtures.now, calendar: cal),
                     "A date-only task is already due by the end of the day")
        XCTAssertNil(QuickDates.laterToday(dueDate: Fixtures.date(2026, 11, 24, 9), hasDueTime: true, now: Fixtures.now, calendar: cal),
                     "Not for a task due another day")
        XCTAssertNil(QuickDates.laterToday(dueDate: Fixtures.date(2026, 11, 23, 23), hasDueTime: true, now: Fixtures.now, calendar: cal),
                     "Never rolls over into tomorrow")
    }

    func testRoundingToTheQuarterHour() {
        let cal = Fixtures.calendar
        XCTAssertEqual(Fixtures.time(QuickDates.roundUpToQuarterHour(Fixtures.date(2026, 11, 23, 15, 7), calendar: cal)), "15:15")
        XCTAssertEqual(Fixtures.time(QuickDates.roundUpToQuarterHour(Fixtures.date(2026, 11, 23, 15, 15), calendar: cal)), "15:15")
        XCTAssertEqual(Fixtures.time(QuickDates.roundUpToQuarterHour(Fixtures.date(2026, 11, 23, 15, 15).addingTimeInterval(20), calendar: cal)), "15:30")
    }

    func testCaptureChoices() {
        let friday = Fixtures.date(2026, 11, 27, 15)
        let choices = QuickDates.captureChoices(now: friday, calendar: Fixtures.calendar, schedule: weekdaysOnly)
        XCTAssertEqual(choices.map(\.title), ["Today", "Tomorrow", "Next shift"])
        XCTAssertEqual(Fixtures.day(choices[0].date), "2026-11-27")
        XCTAssertEqual(QuickDates.captureChoices(now: Fixtures.now, calendar: Fixtures.calendar, schedule: nil).count, 2)
    }
}
