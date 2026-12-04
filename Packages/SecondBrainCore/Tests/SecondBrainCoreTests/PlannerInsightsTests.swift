import XCTest
@testable import SecondBrainCore

final class PlannerInsightsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()
    private let h = 60

    private func person(_ name: String, _ assignment: String = "", job: String = "", start: Int = 14 * 60, end: Int = 23 * 60,
                        lunch: Int? = nil, calledOff: Bool = false) -> RosterEntry {
        RosterEntry(name: name, start: start, end: end, lunchStart: lunch, lunchEnd: lunch.map { $0 + 60 },
                    job: job, assignment: assignment, calledOff: calledOff)
    }

    func testUsualPiecesAndLastAssignment() {
        let plans = [
            TeamDayPlan(day: "2026-11-30", team: .cap2, people: [person("Tara J Quinn", "Throw truck / Pull")]),
            TeamDayPlan(day: "2026-12-01", team: .cap2, people: [person("Tara Quinn", "Pull / Zone")]),
            TeamDayPlan(day: "2026-12-02", team: .cap2, people: [person("TARA QUINN", "Process", calledOff: true)]),
            TeamDayPlan(day: "2026-12-05", team: .cap2, people: [person("Tara Quinn", "Bins")])
        ]
        XCTAssertEqual(TeamDayPlan.usualPieces(for: "Tara Quinn", in: plans, before: "2026-12-04"), ["Pull", "Zone", "Throw truck"],
                       "Most often first, then most recent; called-off days and later days left out")
        let last = TeamDayPlan.lastAssignment(for: "Tara Quinn", in: plans, before: "2026-12-04")
        XCTAssertEqual(last?.text, "Pull / Zone")
        XCTAssertEqual(last?.day, "2026-12-01")
        XCTAssertNil(TeamDayPlan.lastAssignment(for: "Lee Park", in: plans, before: "2026-12-04"))

        let today = TeamDayPlan(day: "2026-12-04", team: .cap2, people: [person("Tara Quinn"), person("Lee Park"), person("Ravi Shah", "Zone")])
        let usual = today.usualAssignments(from: plans + [TeamDayPlan(day: "2026-12-03", team: .stock1, people: [person("Lee Park", "Mods")])])
        XCTAssertEqual(usual.count, 1, "Only Tara: Lee's last one was on another team, Ravi already has one")
        XCTAssertEqual(usual[today.people[0].id], "Pull / Zone")
    }

    func testRepeatingADay() {
        let thursday = TeamDayPlan(day: "2026-11-26", team: .cap2, people: [
            person("Tara Quinn", "Throw truck"), person("Ravi Shah", "Process", lunch: 18 * 60), person("Sam Reed", "Zone", calledOff: true)
        ])
        var blocks = thursday
        blocks.blocks = [TeamBlock(start: 14 * h, end: 18 * h, title: "Freight", assignments: [
            TeamAssignment(personID: thursday.people[0].id, area: "Aisles 1–6")
        ])]

        var today = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [person("Tara Quinn"), person("Jo Bell", "Pull")])
        let result = today.copy(from: blocks, people: true, assignments: true, blocks: true)
        XCTAssertEqual(result.people, 1, "Ravi is added; Tara is here already; Sam called off")
        XCTAssertEqual(result.assignments, 2, "Tara's and Ravi's")
        XCTAssertEqual(today.people.map(\.name), ["Tara Quinn", "Jo Bell", "Ravi Shah"])
        XCTAssertEqual(today.people.map(\.assignment), ["Throw truck", "Pull", "Process"], "Jo's own assignment is kept")
        XCTAssertEqual(today.people[2].lunchStart, 18 * h)
        XCTAssertEqual(today.blocks.count, 1)
        XCTAssertEqual(today.area(for: today.people[0].id, in: today.blocks[0]), "Aisles 1–6", "Areas follow the name")

        var assignmentsOnly = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [person("Ravi Shah")])
        let only = assignmentsOnly.copy(from: thursday, people: false, assignments: true, blocks: false)
        XCTAssertEqual(only.people, 0)
        XCTAssertEqual(assignmentsOnly.people.map(\.name), ["Ravi Shah"])
        XCTAssertEqual(assignmentsOnly.people[0].assignment, "Process")
    }

    func testCoverageWarnings() {
        let keyTasks = [JobKeyTasks(job: "Stocking 2 TA", tasks: ["Throw truck", "Pull", "Zone", "Bins"], everyDay: ["Throw truck", "Zone"]),
                        JobKeyTasks(job: "Unloader", tasks: ["Unload"], everyDay: ["Unload"])]
        var plan = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [
            person("Tara Quinn", "Throw truck / Pull", job: "Stocking 2 TA", lunch: 18 * h),
            person("Ravi Shah", "", job: "Stocking 2 TA", lunch: 18 * h),
            person("Lee Park", "Process", job: "stocking 2 ta", lunch: 18 * h),
            person("Jo Bell", "Bins", lunch: 19 * h),
            person("Sam Reed", "", job: "Unloader", calledOff: true)
        ])
        plan.blocks = [TeamBlock(start: 14 * h, end: 18 * h, title: "Freight")]
        plan.carry([CarryOver(text: "Cleanup", person: "Kim Lo", fromDay: "2026-12-02")])
        let texts = plan.coverageWarnings(keyTasks: keyTasks).map(\.text)
        XCTAssertEqual(texts, [
            "No one on Zone",
            "Freight 2:00–6:00 PM: Ravi Shah with nothing to do",
            "6:00–7:00 PM: 3 of 4 at lunch at once",
            "1 left from earlier to hand out"
        ], "Unload isn't needed: the unloader called off")

        plan.blocks[0].assignments = [TeamAssignment(personID: plan.people[1].id, area: "Zone")]
        XCTAssertFalse(plan.coverageWarnings(keyTasks: keyTasks).map(\.text).contains("No one on Zone"), "An area covers it too")

        XCTAssertEqual(TeamDayPlan(day: "2026-12-03", team: .cap2, blocks: [TeamBlock(start: 0, end: 60, title: "x")])
            .coverageWarnings(keyTasks: []).map(\.text), ["No one is working yet"])
        XCTAssertTrue(TeamDayPlan(day: "2026-12-03", team: .cap2).coverageWarnings(keyTasks: []).isEmpty, "An empty day says nothing")

        let summary = plan.summary(keyTasks: keyTasks)
        XCTAssertEqual(summary.working, 4)
        XCTAssertEqual(summary.calledOff, 1)
        XCTAssertEqual(summary.carried, 1)
        XCTAssertTrue(summary.planned)
    }

    func testTheWeekShowsShortDays() {
        let teams = PlannerTeam.defaults(for: nil)
        func day(_ key: String, _ count: Int, _ team: PlanTeam = .cap2) -> TeamDayPlan {
            TeamDayPlan(day: key, team: team, people: (0..<count).map { person("P\($0) Name") })
        }
        let plans = [day("2026-11-27", 6), day("2026-11-28", 6), day("2026-11-29", 5), day("2026-12-03", 6), day("2026-12-04", 4),
                     day("2026-12-04", 9, .stock1)]
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3))!
        let week = WeekOverview.build(teams: teams, plans: plans, start: start, calendar: calendar)
        XCTAssertEqual(week.count, 7)
        XCTAssertEqual(week.map(\.key).prefix(2), ["2026-12-03", "2026-12-04"])
        let friday = week[1].cells
        XCTAssertEqual(friday.map(\.name), ["Stock 1", "CAP 2"])
        XCTAssertEqual(friday.map(\.working), [9, 4])
        XCTAssertEqual(friday.map(\.isShort), [false, true], "4 against CAP 2's usual 6")
        XCTAssertFalse(week[2].cells[1].planned, "Saturday isn't imported yet")
        XCTAssertEqual(WeekOverview.typical([5, 6, 6, 4]), 5)
    }

    func testPlannerNowForTheLockScreen() {
        var plan = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [
            person("Tara Quinn", "Throw truck"), person("Ravi Shah", "Process", lunch: 18 * h), person("Lee", "")
        ])
        let none = PlannerNow.blocks(name: "CAP 2", plan: plan, calendar: calendar)
        XCTAssertEqual(none.count, 1, "No blocks: the whole shift")
        XCTAssertEqual(none[0].lines, ["Lee: no assignment yet", "Ravi S.: Process", "Tara Q.: Throw truck"])

        plan.blocks = [
            TeamBlock(start: 14 * h, end: 18 * h, title: "Freight", assignments: [TeamAssignment(personID: plan.people[0].id, area: "Dairy")]),
            TeamBlock(start: 18 * h, end: 19 * h, title: "Lunches", kind: .lunch),
            TeamBlock(start: 22 * h, end: 25 * h, title: "Zone")
        ]
        let blocks = PlannerNow.blocks(name: "CAP 2", plan: plan, calendar: calendar)
        XCTAssertEqual(blocks.map(\.title), ["Freight", "Lunches", "Zone"])
        XCTAssertEqual(blocks[0].lines, ["Lee", "Ravi S.: Process", "Tara Q.: Dairy"], "An area, else the day's assignment")
        XCTAssertEqual(blocks[1].lines, ["Ravi S."], "Whoever's lunch falls in it")
        let five = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 17))!
        XCTAssertEqual(PlannerNow.current(blocks, at: five)?.title, "Freight")
        XCTAssertEqual(PlannerNow.next(blocks, after: five)?.title, "Lunches")
        let midnightThirty = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 0, minute: 30))!
        XCTAssertEqual(PlannerNow.current(blocks, at: midnightThirty)?.title, "Zone", "Past midnight is still the same plan")
        XCTAssertEqual(PlannerNow.shortName("Hasan Ali K Morrow"), "Hasan M.")
    }

    func testKeyTaskListsSavedBeforeEveryDayStillOpen() throws {
        let old = #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","job":"Stocking 2 TA","tasks":["Pull"]}]"#
        let lists = try JSONDecoder().decode([JobKeyTasks].self, from: Data(old.utf8))
        XCTAssertEqual(lists[0].everyDay, [])
        XCTAssertFalse(lists[0].isEveryDay("Pull"))
    }
}
