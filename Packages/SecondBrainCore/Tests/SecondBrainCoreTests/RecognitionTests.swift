import XCTest
@testable import SecondBrainCore

final class RecognitionTests: XCTestCase {
    private let cal = Fixtures.calendar

    private func daysAgo(_ days: Int) -> Date {
        cal.date(byAdding: .day, value: -days, to: Fixtures.now)!
    }

    // MARK: Reading typed lines

    func testHuddleLinesBecomeWhoAndWhy() {
        let text = """
        Dana - crushed the frozen truck
        • Marcus: great zoning in aisle 12
        Shout-out to Priya for helping Luis on the pallet jack
        Keisha Brown, covered two lunches
        Thanks Luis for staying late
        Great job everyone!
        """
        let drafts = Recognition.drafts(from: text)
        XCTAssertEqual(drafts, [
            .init(name: "Dana", why: "Crushed the frozen truck"),
            .init(name: "Marcus", why: "Great zoning in aisle 12"),
            .init(name: "Priya", why: "Helping Luis on the pallet jack"),
            .init(name: "Keisha Brown", why: "Covered two lunches"),
            .init(name: "Luis", why: "Staying late"),
            .init(name: "", why: "Great job everyone!")
        ], "A line that doesn't say who keeps its text with no name, so nobody is guessed")
    }

    func testAKnownNameAtTheStartIsUsedWithoutASeparator() {
        let known = ["Tasha Green", "Dana Reyes", "Dana Smith", "Luis Ortiz"]
        XCTAssertEqual(Recognition.draft(fromLine: "Tasha Green crushed the truck", knownNames: known),
                       .init(name: "Tasha Green", why: "Crushed the truck"))
        XCTAssertEqual(Recognition.draft(fromLine: "Luis had zero holes in dairy", knownNames: known),
                       .init(name: "Luis Ortiz", why: "Had zero holes in dairy"), "A unique first name finds the full name")
        XCTAssertEqual(Recognition.draft(fromLine: "Dana kept the backroom clean", knownNames: known),
                       .init(name: "", why: "Dana kept the backroom clean"), "Two Danas: it doesn't pick one")
        XCTAssertEqual(Recognition.draft(fromLine: "Great job Tasha!", knownNames: known),
                       .init(name: "Tasha Green", why: "Great job"))
        XCTAssertNil(Recognition.draft(fromLine: "   "))
    }

    func testLowercaseOrLongTextIsNotTakenForAName() {
        XCTAssertEqual(Recognition.draft(fromLine: "the whole team - great push")?.name, "")
        XCTAssertEqual(Recognition.draft(fromLine: "Team - great push today")?.name, "")
        XCTAssertEqual(Recognition.draft(fromLine: "Stock 1: finished the truck early")?.name, "")
        XCTAssertEqual(Recognition.draft(fromLine: "Dana")?.name, "Dana")
        XCTAssertEqual(Recognition.draft(fromLine: "Dana - "), .init(name: "Dana", why: ""), "A line started from a name chip")
    }

    // MARK: Names

    func testNamesMatchWithoutCaseDotsOrAMiddleInitial() {
        XCTAssertTrue(Recognition.sameName("dana reyes", "Dana J. Reyes"))
        XCTAssertTrue(Recognition.sameName("Dana", "Dana Reyes"), "A first name matches the full name")
        XCTAssertFalse(Recognition.sameName("Dana Smith", "Dana Reyes"))
        XCTAssertFalse(Recognition.sameName("", "Dana"))
    }

    // MARK: Who's due a shout-out

    func testNobodyIsSurfacedWhileTheLogIsEmpty() {
        XCTAssertTrue(Recognition.notRecognizedLately(team: ["Dana", "Luis"], log: [], now: Fixtures.now, calendar: cal).isEmpty)
    }

    func testTodaysTeamWithoutARecentShoutOutIsSurfacedNeverFirst() {
        let log = [
            ShoutOut(name: "Dana", why: "Truck", date: daysAgo(2)),
            ShoutOut(name: "Marcus Lee", why: "Zoning", date: daysAgo(20)),
            ShoutOut(name: "Priya", why: "Lunches", date: daysAgo(40)),
            ShoutOut(name: "Marcus Lee", why: "Old one", date: daysAgo(60))
        ]
        let team = ["Dana Reyes", "Marcus Lee", "Priya Shah", "Luis Ortiz", "luis ortiz"]
        let nudges = Recognition.notRecognizedLately(team: team, log: log, now: Fixtures.now, calendar: cal)
        XCTAssertEqual(nudges.map(\.name), ["Luis Ortiz", "Priya Shah", "Marcus Lee"],
                       "Never recognized first, then the longest ago; Dana had one 2 days ago; repeats are dropped")
        XCTAssertNil(nudges[0].daysSince)
        XCTAssertEqual(nudges[1].daysSince, 40)
        XCTAssertEqual(nudges[2].daysSince, 20, "The latest shout-out counts")
        XCTAssertEqual(Recognition.sinceText(nudges[0]), "No shout-out yet")
        XCTAssertEqual(Recognition.sinceText(nudges[2]), "Last one 2 weeks ago")
        XCTAssertEqual(Recognition.notRecognizedLately(team: team, log: log, now: Fixtures.now, calendar: cal, limit: 1).count, 1)
    }

    func testExactlyTwoWeeksCountsAsAWhile() {
        let log = [ShoutOut(name: "Dana", date: daysAgo(14)), ShoutOut(name: "Luis", date: daysAgo(13))]
        let nudges = Recognition.notRecognizedLately(team: ["Dana", "Luis"], log: log, now: Fixtures.now, calendar: cal)
        XCTAssertEqual(nudges.map(\.name), ["Dana"])
    }

    // MARK: Reading the log

    func testPeopleAndSummaryCountEachPerson() {
        let log = [
            ShoutOut(name: "Dana", why: "Truck", date: daysAgo(1)),
            ShoutOut(name: "dana", why: "Zoning", date: daysAgo(3)),
            ShoutOut(name: "Luis", why: "Lunches", date: daysAgo(2))
        ]
        let people = Recognition.people(in: log)
        XCTAssertEqual(people.map(\.name), ["Dana", "Luis"])
        XCTAssertEqual(people.map(\.count), [2, 1])
        XCTAssertEqual(Recognition.summary(log), "3 shout-outs to 2 people")
        XCTAssertEqual(Recognition.summary(Array(log.prefix(1))), "1 shout-out to Dana")
        XCTAssertEqual(Recognition.summary([]), "No shout-outs yet")
        XCTAssertEqual(Recognition.entries(for: "Dana Reyes", in: log).map(\.why), ["Truck", "Zoning"])
        XCTAssertEqual(Recognition.between(daysAgo(2), Fixtures.now, in: log).map(\.why), ["Truck", "Lunches"])
    }

    // MARK: Changing the log

    func testSavingTheSameHuddleTwiceDoesNotCountAnyoneTwice() {
        let first = Recognition.adding([ShoutOut(name: " Dana ", why: "Truck ", date: Fixtures.now),
                                        ShoutOut(name: "", why: "No name", date: Fixtures.now)], to: [], calendar: cal)
        XCTAssertEqual(first.map(\.name), ["Dana"], "Names are trimmed and a shout-out needs a name")
        XCTAssertEqual(first.first?.why, "Truck")
        let again = Recognition.adding([ShoutOut(name: "dana", why: "truck", date: Fixtures.now.addingTimeInterval(600))],
                                       to: first, calendar: cal)
        XCTAssertEqual(again.count, 1)
        let tomorrow = Recognition.adding([ShoutOut(name: "Dana", why: "Truck", date: daysAgo(-1))], to: first, calendar: cal)
        XCTAssertEqual(tomorrow.count, 2, "The same shout-out on another day is a new one")
    }

    func testRestoringABackupAddsOnlyWhatIsMissing() {
        let mine = [ShoutOut(name: "Dana", why: "Truck", date: daysAgo(1))]
        let theirs = [mine[0], ShoutOut(name: "Luis", why: "Lunches", date: daysAgo(2)), ShoutOut(name: " ", date: daysAgo(3))]
        let merged = Recognition.merged(mine, with: theirs)
        XCTAssertEqual(merged.map(\.name), ["Dana", "Luis"])
        XCTAssertEqual(Recognition.merged(merged, with: theirs).count, 2, "Restoring twice changes nothing")
    }

    func testShareTextListsTheWeekInOrder() {
        let items = [ShoutOut(name: "Luis", why: "", date: daysAgo(1)), ShoutOut(name: "Dana", why: "Truck", date: daysAgo(3))]
        XCTAssertEqual(Recognition.shareText(items, heading: "Shout-outs this week"),
                       "Shout-outs this week\n• Dana: Truck\n• Luis\nThank you all!")
    }

    func testTheLogRoundTripsAsJSON() throws {
        let log = [ShoutOut(name: "Dana", why: "Truck", date: Fixtures.now)]
        let data = try JSONEncoder().encode(log)
        XCTAssertEqual(try JSONDecoder().decode([ShoutOut].self, from: data), log)
    }

    // MARK: Weekly recap

    func testWeeklyRecapCountsShoutOutsWithoutNames() {
        let review = WeeklyReview.build(tasks: [], now: Fixtures.now, calendar: cal, weekStartsOn: 1)
        let text = WeeklyRecap.text(review: review, role: nil, calendar: cal, shoutOuts: 3)
        XCTAssertTrue(text.contains("Shout-outs given: 3."), text)
        XCTAssertFalse(WeeklyRecap.text(review: review, role: nil, calendar: cal).contains("Shout-outs"))
    }
}

final class ShiftStartTests: XCTestCase {
    private let cal = Fixtures.calendar

    func testStepsTickThemselvesFromWhatTheAppKnows() {
        let fresh = ShiftStart.items(.init())
        XCTAssertEqual(fresh.map(\.step), [.team, .topThree, .huddle, .walk])
        XCTAssertTrue(fresh.allSatisfy { !$0.done })
        XCTAssertEqual(fresh[0].detail, "No one planned for today yet")

        let partway = ShiftStart.items(.init(working: 6, assigned: 4, hasTopThree: true, walkChecked: 5, marked: [.huddle]))
        XCTAssertFalse(partway[0].done)
        XCTAssertEqual(partway[0].detail, "4 of 6 working have an assignment")
        XCTAssertTrue(partway[1].done, "Top 3 chosen")
        XCTAssertTrue(partway[2].done, "Huddle shared or saved")
        XCTAssertFalse(partway[3].done)
        XCTAssertEqual(partway[3].detail, "5 checked so far")

        let all = ShiftStart.items(.init(working: 6, assigned: 6, marked: [.topThree, .huddle, .walk]))
        XCTAssertTrue(all.allSatisfy(\.done))
        XCTAssertTrue(ShiftStart.items(.init(marked: [.team]))[0].done, "Ticked by hand")
    }

    func testTheCardShowsAroundTheStartOfTheShift() {
        let start = Fixtures.date(2026, 11, 23, 7)
        let end = Fixtures.date(2026, 11, 23, 17)
        let windows = [(start: start, end: end)]
        XCTAssertNil(ShiftStart.startingShift(now: Fixtures.date(2026, 11, 23, 5, 59), windows: windows))
        XCTAssertNotNil(ShiftStart.startingShift(now: Fixtures.date(2026, 11, 23, 6, 0), windows: windows))
        XCTAssertNotNil(ShiftStart.startingShift(now: Fixtures.date(2026, 11, 23, 9, 59), windows: windows))
        XCTAssertNil(ShiftStart.startingShift(now: Fixtures.date(2026, 11, 23, 10, 0), windows: windows))
    }

    func testAnOvernightShiftStillCountsAfterMidnight() {
        let start = Fixtures.date(2026, 11, 22, 22)
        let end = Fixtures.date(2026, 11, 23, 7)
        let windows = [(start: start, end: end), (start: Fixtures.date(2026, 11, 23, 22), end: Fixtures.date(2026, 11, 24, 7))]
        XCTAssertEqual(ShiftStart.startingShift(now: Fixtures.date(2026, 11, 23, 0, 30), windows: windows)?.start, start)
        XCTAssertEqual(ShiftStart.shiftStart(now: Fixtures.date(2026, 11, 23, 5), windows: windows), start)
        XCTAssertNil(ShiftStart.shiftStart(now: Fixtures.date(2026, 11, 23, 12), windows: windows), "Between shifts")
        XCTAssertEqual(ShiftStart.shiftStart(now: Fixtures.date(2026, 11, 23, 21, 15), windows: windows),
                       Fixtures.date(2026, 11, 23, 22), "The hour before counts as the next shift")
    }

    func testLastShiftNoteIsTheNewestFromBeforeThisShift() {
        let start = Fixtures.date(2026, 11, 23, 7)
        let notes: [(endedAt: Date, text: String)] = [
            (Fixtures.date(2026, 11, 20, 17), "Old note"),
            (Fixtures.date(2026, 11, 22, 17, 5), "  Baler is full, call it in  "),
            (Fixtures.date(2026, 11, 22, 18), "   "),
            (Fixtures.date(2026, 11, 23, 12), "Written during this shift")
        ]
        let note = ShiftStart.lastShiftNote(notes, shiftStart: start)
        XCTAssertEqual(note?.text, "Baler is full, call it in")
        XCTAssertNil(ShiftStart.lastShiftNote([(Fixtures.date(2026, 11, 18, 17), "Too old")], shiftStart: start))
    }

    func testDayStateStartsFreshOnANewDay() {
        let saved = ShiftStart.DayState(day: "2026-11-22", marked: [.huddle], hidden: true)
        XCTAssertEqual(ShiftStart.DayState.current(saved, day: "2026-11-22"), saved)
        XCTAssertEqual(ShiftStart.DayState.current(saved, day: "2026-11-23"), ShiftStart.DayState(day: "2026-11-23"))
        XCTAssertEqual(ShiftStart.DayState.current(nil, day: "2026-11-23").marked, [])
    }
}
