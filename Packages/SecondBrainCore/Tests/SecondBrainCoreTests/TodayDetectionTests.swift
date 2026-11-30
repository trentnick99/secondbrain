import XCTest
@testable import SecondBrainCore

/// Phrases a coach types on the floor that mean "today", found by testing real shift wording.
/// The clock is Monday, November 23, 2026 at 10:00 AM, shift 7:00 AM–4:00 PM.
final class TodayDetectionTests: XCTestCase {
    private let today = "2026-11-23"

    func testUrgentWordsMakeItDueTodayAndSaySo() {
        for text in ["Fix the endcap in aisle 12 asap", "Urgent: clean up the spill in dairy",
                     "Call maintenance right away about the cooler", "Get the pallet off the floor immediately",
                     "Restock the water ASAP!!", "time sensitive: price change batch",
                     "Need to get the freezer temps logged now", "Due now: freight team huddle"] {
            let r = Fixtures.parse(text)
            XCTAssertEqual(Fixtures.day(r.dueDate), today, text)
            XCTAssertFalse(r.hasDueTime, text)
            XCTAssertTrue(r.notes.contains { $0.contains("due today") }, "\(text) says why it's due today")
        }
        XCTAssertTrue(Fixtures.parse("Fix the endcap asap").notes.contains("“ASAP” → due today"))
    }

    func testShiftWordsMeanTodayAtTheRightTime() {
        let cases: [(String, String)] = [
            ("Zone the seasonal aisle this shift", "16:00"),
            ("Finish the bakery mod before close", "16:00"),
            ("Before the end of the night, zone toys", "16:00"),
            ("Push the truck before lunch", "12:00"),
            ("Fill the holes on 14 before 11", "11:00"),
            ("this PM work the backstock", "13:00"),
            ("Check the coolers this morning", "09:00"),
            ("this AM check the bakery temps", "09:00")
        ]
        for (text, time) in cases {
            let r = Fixtures.parse(text)
            XCTAssertEqual(Fixtures.day(r.dueDate), today, text)
            XCTAssertEqual(Fixtures.time(r.dueDate), time, text)
        }
    }

    func testShorthandForToday() {
        for text in ["Clean the break room tdy", "Fix the pallet jack 2day", "Do the bins later today", "Price changes tonite"] {
            XCTAssertEqual(Fixtures.day(Fixtures.parse(text).dueDate), today, text)
        }
        XCTAssertEqual(Fixtures.parse("Do the bins later today").title, "Do the bins")
    }

    func testBeforeAnEventIsTodayAndKeepsTheEventInTheTitle() {
        let r = Fixtures.parse("Pull the outs before the truck comes")
        XCTAssertEqual(Fixtures.day(r.dueDate), today)
        XCTAssertTrue(r.notes.contains("“before the truck” → due today"))
        XCTAssertTrue(r.title.contains("before the truck"), "The event stays in the title: \(r.title)")
        XCTAssertEqual(Fixtures.day(Fixtures.parse("Fix the endcaps before the market walk").dueDate), today)
    }

    func testASafetyHazardWithNoDateIsDueToday() {
        let r = Fixtures.parse("Wet floor near the restrooms")
        XCTAssertEqual(Fixtures.day(r.dueDate), today)
        XCTAssertTrue(r.notes.contains("Safety issue → due today"))
    }

    func testNothingIsInventedWithoutACue() {
        for text in ["Associates need breaks covered", "Zone toys, not urgent", "Now that the reset is done, plan the endcaps",
                     "Plan the January resets"] {
            XCTAssertNil(Fixtures.parse(text).dueDate, text)
        }
        XCTAssertNil(Fixtures.parse("Idea: an ASAP lane for pickups").dueDate, "Ideas and notes never get a date")
        XCTAssertNil(Fixtures.parse("Note: the spill by dairy was cleaned").dueDate)
        XCTAssertEqual(Fixtures.day(Fixtures.parse("Restock the water ASAP tomorrow").dueDate), "2026-11-24",
                       "A date you give wins over ASAP")
    }
}
