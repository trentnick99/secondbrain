import XCTest
@testable import SecondBrainCore

final class CloseOutTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    private func plan() -> TeamDayPlan {
        let h = 60
        return TeamDayPlan(day: "2026-12-03", team: .cap2, people: [
            RosterEntry(name: "Tara Quinn", start: 14 * h, end: 23 * h, lunchStart: 18 * h, lunchEnd: 19 * h,
                        assignment: "Throw truck / Breakdown / Pull"),
            RosterEntry(name: "Ravi Shah", start: 14 * h, end: 23 * h, lunchStart: 18 * h, lunchEnd: 19 * h, assignment: "Process / Cleanup"),
            RosterEntry(name: "Lee Park", start: 15 * h, end: 24 * h, lunchStart: 19 * h, lunchEnd: 20 * h),
            RosterEntry(name: "Sam Reed", start: 16 * h, end: 25 * h, assignment: "Zone", calledOff: true)
        ])
    }

    func testClosingOutMarksWhatWasFinished() {
        var p = plan()
        let tara = p.people[0].id, ravi = p.people[1].id
        XCTAssertEqual(p.assigned.map(\.name), ["Ravi Shah", "Tara Quinn"], "Working and with an assignment")
        p.closeOut(finished: [tara: ["throw truck", "Breakdown", "Something else"], ravi: ["Process", "Cleanup"]], at: Date())
        XCTAssertTrue(p.isClosedOut)
        XCTAssertEqual(p.people[0].finishedParts, ["Throw truck", "Breakdown"], "Pieces not in the assignment are ignored")
        XCTAssertEqual(p.people[0].unfinishedParts, ["Pull"])
        XCTAssertEqual(p.unfinished.map(\.text), ["Pull"], "Ravi finished; Lee had nothing; Sam called off")
        XCTAssertEqual(p.unfinished.first?.person, "Tara Quinn")
        XCTAssertEqual(p.unfinished.first?.fromDay, "2026-12-03")
        XCTAssertTrue(p.shareText(dateTitle: "Thu").contains("Not finished: Pull (Tara Quinn)"))
        p.reopen()
        XCTAssertFalse(p.isClosedOut)
        XCTAssertEqual(p.people[0].finishedParts, ["Throw truck", "Breakdown"], "Reopening keeps what was marked")
    }

    func testUnfinishedWorkCarriesToTheNextDay() {
        var today = plan()
        today.closeOut(finished: [today.people[0].id: ["Throw truck"]], at: Date())
        XCTAssertEqual(TeamDayPlan.nextDayKey(after: today.day, calendar: calendar), "2026-12-04")
        XCTAssertEqual(TeamDayPlan.nextDayKey(after: "2026-12-31", calendar: calendar), "2027-01-01")

        var tomorrow = TeamDayPlan(day: "2026-12-04", team: .cap2)
        XCTAssertTrue(tomorrow.isEmpty)
        tomorrow.carry(today.unfinished)
        tomorrow.carry(today.unfinished)
        XCTAssertEqual(tomorrow.carryOver.map(\.text), ["Process", "Cleanup", "Breakdown", "Pull"], "Carried once each")
        XCTAssertFalse(tomorrow.isEmpty, "A day with only carried-over work is kept")
        XCTAssertTrue(tomorrow.shareText(dateTitle: "Fri").contains("Left from earlier: Process (Ravi Shah), Cleanup (Ravi Shah), Breakdown (Tara Quinn)"))

        let jo = RosterEntry(name: "Jo Bell", start: 14 * 60, end: 23 * 60, assignment: "Pull")
        tomorrow.people.append(jo)
        let pull = tomorrow.carryOver.first { $0.text == "Pull" }!.id
        tomorrow.give(pull, to: jo.id)
        XCTAssertEqual(tomorrow.people[0].assignment, "Pull", "Already in Jo's assignment: not added twice")
        let breakdown = tomorrow.carryOver.first { $0.text == "Breakdown" }!.id
        tomorrow.give(breakdown, to: jo.id)
        XCTAssertEqual(tomorrow.people[0].assignmentText, "Pull / Breakdown")
        XCTAssertEqual(tomorrow.carryOver.map(\.text), ["Process", "Cleanup"])
        tomorrow.dismiss(tomorrow.carryOver[0].id)
        XCTAssertEqual(tomorrow.carryOver.map(\.text), ["Cleanup"], "Only what you dismiss goes")
    }

    func testChangingACloseOutOnlyCarriesWhatsNew() {
        var today = plan()
        let tara = today.people[0].id
        today.closeOut(finished: [tara: ["Throw truck"]], at: Date())
        let first = today.unfinished
        var tomorrow = TeamDayPlan(day: "2026-12-04", team: .cap2)
        tomorrow.carry(first)
        let pull = tomorrow.carryOver.first { $0.text == "Pull" }!.id
        tomorrow.dismiss(pull)   // handled another way

        // Later: Breakdown did get done after all.
        today.closeOut(finished: [tara: ["Throw truck", "Breakdown"]], at: Date())
        let second = today.unfinished
        XCTAssertTrue(TeamDayPlan.newlyUnfinished(second, comparedTo: first).isEmpty, "Pull isn't carried again")
        tomorrow.uncarry(TeamDayPlan.newlyUnfinished(first, comparedTo: second))
        XCTAssertEqual(tomorrow.carryOver.map(\.text), ["Process", "Cleanup"], "Breakdown is taken back")
    }

    func testPlansSavedBeforeCloseOutsStillOpen() throws {
        let old = #"{"day":"2026-12-01","team":"cap2","people":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Sam Reed","start":840,"end":1380,"assignment":"Zone"}],"blocks":[]}"#
        let decoded = try JSONDecoder().decode(TeamDayPlan.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.carryOver, [])
        XCTAssertNil(decoded.closedOutAt)
        XCTAssertEqual(decoded.people[0].finished, [])
        var changed = decoded
        changed.closeOut(finished: [changed.people[0].id: ["Zone"]], at: Date(timeIntervalSince1970: 1_800_000_000))
        changed.carry([CarryOver(text: "Pull", person: "Tara Quinn", fromDay: "2026-11-30")])
        XCTAssertEqual(try JSONDecoder().decode(TeamDayPlan.self, from: JSONEncoder().encode(changed)), changed)
    }

    func testTheHuddleSaysWhosOnWhat() {
        var p = plan()
        p.carry([CarryOver(text: "Bins", person: "Jo Bell", fromDay: "2026-12-02")])
        let section = Huddle.teamSection(name: "CAP 2", plan: p)
        XCTAssertEqual(section?.title, "CAP 2 today")
        XCTAssertEqual(section?.lines, [
            "3 working · 1 called off",
            "Ravi Shah: Process / Cleanup",
            "Tara Quinn: Throw truck / Breakdown / Pull",
            "Lee Park: no assignment yet",
            "Lunches: 6:00–7:00 PM Ravi Shah, Tara Quinn; 7:00–8:00 PM Lee Park",
            "Left from earlier: Bins (Jo Bell)"
        ])
        XCTAssertFalse(section!.lines.joined().contains("Sam Reed"), "Who called off isn't read out")
        XCTAssertNil(Huddle.teamSection(name: "Stock 1", plan: TeamDayPlan(day: "2026-12-03", team: .stock1)))

        let script = Huddle.build(tasks: [], role: nil, now: Date(), calendar: calendar, teams: [(name: "CAP 2", plan: p)])
        XCTAssertEqual(script.sections.map(\.title), ["Safety", "Yesterday", "Today's top three", "CAP 2 today", "Shout-outs", "Questions"])
        XCTAssertTrue(script.text.contains("CAP 2 TODAY\n• 3 working"))
    }

    func testTheDayIsReadOffTheScreenshot() {
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 1))!
        func day(_ lines: [String]) -> String? {
            ScheduleScreenshot.scheduleDate(in: lines, now: now, calendar: calendar).map { TeamDayPlan.dayKey($0, calendar: calendar) }
        }
        let schedule = ["Stocking Day 1 Schedule", "Today", "Tomorrow", "Fri 12/4", "Sat 12/5", "Sun 12/6",
                        "Wednesday, Dec 2", "e Robin A Vale", "Stocking 1 TA", "Absent >"]
        XCTAssertEqual(day(schedule), "2026-12-02", "The heading, not the day buttons")
        XCTAssertEqual(day(["Thursday, December 3"]), "2026-12-03")
        XCTAssertEqual(day(["Wed, Dec 2 >"]), "2026-12-02")
        XCTAssertEqual(day(["Friday 12/4"]), "2026-12-04")
        XCTAssertEqual(day(["Dec 30"]), "2026-12-30")
        XCTAssertEqual(day(["Jan 2"]), "2027-01-02", "Early January from December is next year")
        XCTAssertEqual(day(["Saturday, Jan 2"]), "2027-01-02", "Jan 2, 2027 is a Saturday")
        XCTAssertEqual(day(["December 2, 2025"]), "2025-12-02")
        XCTAssertNil(day(["Thursday, Dec 2"]), "Dec 2 isn't a Thursday: you pick the day")
        XCTAssertNil(day(["Fri 12/4", "Sat 12/5"]), "Day buttons alone aren't the day")
        XCTAssertNil(day(["Wednesday, Dec 2", "Thursday, Dec 3"]), "Two headings: you pick the day")
        XCTAssertNil(day(["Roster", "Avery S Hart", "7:00am - 4:00pm"]))
        XCTAssertNil(day(["Feb 30"]))
        XCTAssertNil(day(["Jun 15"]), "Months away: not a schedule you'd be importing")
    }

    func testScreenshotsAreFiledByDay() {
        let wed = calendar.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 9))!
        let thu = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3))!
        let planning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4))!
        func shift(_ name: String) -> ImportedShift { ImportedShift(name: name, start: 420, end: 960) }
        let days = ScheduleScreenshot.days(from: [
            (date: thu, shifts: [shift("Tara Quinn")]),
            (date: wed, shifts: [shift("Ravi Shah"), shift("Lee Park")]),
            (date: nil, shifts: [shift("Lee Park"), shift("Jo Bell")]),     // scrolled down Wednesday's list
            (date: thu, shifts: [shift("TARA QUINN")])
        ], fallback: planning, calendar: calendar)
        XCTAssertEqual(days.map { TeamDayPlan.dayKey($0.day, calendar: calendar) }, ["2026-12-02", "2026-12-03"], "Sorted by day")
        XCTAssertEqual(days[0].shifts.map(\.name), ["Ravi Shah", "Lee Park", "Jo Bell"], "The undated one goes with the one before it, once each")
        XCTAssertEqual(days[1].shifts.map(\.name), ["Tara Quinn"])
        XCTAssertTrue(days.allSatisfy(\.dateRead))

        let undated = ScheduleScreenshot.days(from: [(date: nil, shifts: [shift("Tara Quinn")])], fallback: planning, calendar: calendar)
        XCTAssertEqual(undated.map { TeamDayPlan.dayKey($0.day, calendar: calendar) }, ["2026-12-04"], "No heading: the day being planned")
        XCTAssertFalse(undated[0].dateRead)
    }
}
