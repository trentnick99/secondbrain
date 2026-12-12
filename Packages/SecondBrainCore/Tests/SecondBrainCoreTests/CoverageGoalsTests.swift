import XCTest
@testable import SecondBrainCore

/// Coverage goals: simple minimums per job and team, by weekday. They warn in Heads up, the week and
/// the cover sheet, and never change anyone's assignment.
final class CoverageGoalsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()
    private let h = 60
    // 2026-12-07 is a Monday; 2026-12-11 is a Friday; 2026-12-12 a Saturday.
    private let monday = "2026-12-07", tuesday = "2026-12-08", friday = "2026-12-11"

    private func person(_ name: String, job: String, _ assignment: String = "", calledOff: Bool = false, leftAt: Int? = nil) -> RosterEntry {
        RosterEntry(name: name, start: 14 * 60, end: 23 * 60, job: job, assignment: assignment, calledOff: calledOff, leftAt: leftAt)
    }

    func testGoalsReadNaturallyAndApplyOnTheirDays() throws {
        let tl = CoverageGoal(job: " Stocking 2 TL ", minimum: 0)
        XCTAssertEqual(tl.job, "Stocking 2 TL")
        XCTAssertEqual(tl.minimum, 1, "At least 1")
        XCTAssertTrue(tl.isEveryDay)
        XCTAssertEqual(tl.text, "Stocking 2 TL: at least 1 every day")

        let truck = CoverageGoal(job: "Unloader TA", minimum: 3, weekdays: [6, 2, 4, 4, 9])
        XCTAssertEqual(truck.weekdays, [2, 4, 6], "Sorted, once each, only real days")
        XCTAssertEqual(truck.text, "Unloader TA: at least 3 on Mon, Wed, Fri")
        XCTAssertTrue(truck.applies(toDay: monday, calendar: calendar))
        XCTAssertFalse(truck.applies(toDay: tuesday, calendar: calendar))
        XCTAssertTrue(truck.applies(toDay: friday, calendar: calendar))

        XCTAssertEqual(CoverageGoal(job: "CAP", weekdays: [1, 2, 3, 4, 5, 6, 7]).weekdays, [], "All seven is every day")
        XCTAssertEqual(CoverageGoal(job: "CAP", weekdays: [2, 3, 4, 5, 6]).text, "CAP: at least 1 weekdays")
        XCTAssertEqual(CoverageGoal(job: "CAP", weekdays: [7, 1]).daysText, "weekends")
        XCTAssertEqual(CoverageGoal(job: "CAP", weekdays: [1, 2]).daysText, "Mon, Sun", "Monday first")

        // Read leniently: no id, no days.
        let read = try JSONDecoder().decode(CoverageGoal.self, from: Data(#"{"job":"Unloader TA","minimum":2}"#.utf8))
        XCTAssertEqual(read.text, "Unloader TA: at least 2 every day")
    }

    func testHeadsUpWarnsWhenAJobIsBelowItsGoal() {
        let goals = [CoverageGoal(job: "Stocking 2 TL"), CoverageGoal(job: "STOCKING 2 TA (1-000)", minimum: 3)]
        var day = TeamDayPlan(day: friday, team: .cap2, people: [
            person("Marcus Lee", job: "Stocking 2 TL", leftAt: 19 * h + 30),
            person("Tasha Green", job: "Stocking 2 TA"),
            person("Dev Kumar", job: "Stocking 2 TA"),
            person("Rosa Diaz", job: "Stocking 2 TA", calledOff: true)
        ])
        XCTAssertEqual(day.goalShortfalls(goals, at: 19 * h, calendar: calendar).map(\.text),
                       ["STOCKING 2 TA (1-000): 2 of 3 working"], "Rosa called off; Marcus is still here until 7:30")
        let later = day.coverageWarnings(keyTasks: [], goals: goals, at: 20 * h, calendar: calendar)
        XCTAssertEqual(later.filter { $0.kind == .belowGoal }.map(\.text),
                       ["Stocking 2 TL: 0 of 1 working", "STOCKING 2 TA (1-000): 2 of 3 working"])

        // Two goals for the same job on a day: the higher one counts, said once.
        let both = goals + [CoverageGoal(job: "Stocking 2 TL", minimum: 2, weekdays: [6])]
        XCTAssertEqual(day.goalShortfalls(both, at: 19 * h, calendar: calendar).map(\.text),
                       ["Stocking 2 TL: 1 of 2 working", "STOCKING 2 TA (1-000): 2 of 3 working"])
        XCTAssertEqual(day.goalShortfalls(both, at: 19 * h, calendar: calendar).count, 2)

        // A goal for other days says nothing today.
        XCTAssertTrue(day.goalShortfalls([CoverageGoal(job: "Unloader TA", weekdays: [2])], calendar: calendar).isEmpty)
        // Nothing for a day with no one on it yet, or once it's closed out.
        XCTAssertTrue(TeamDayPlan(day: friday, team: .cap2).coverageWarnings(keyTasks: [], goals: goals).isEmpty)
        day.closeOut(finished: [:], at: Date())
        XCTAssertFalse(day.coverageWarnings(keyTasks: [], goals: goals, calendar: calendar).contains { $0.kind == .belowGoal })

        // Goals only warn: nobody's assignment changes.
        XCTAssertTrue(day.people.allSatisfy { $0.assignment.isEmpty })
    }

    func testTheWeekShowsDaysBelowAGoalBeforeTheyCome() throws {
        let teams = [PlannerTeam(id: "cap2", name: "CAP 2"), PlannerTeam(id: "stock1", name: "Stock 1")]
        var goals = CoverageGoals()
        goals.setGoals([CoverageGoal(job: "Unloader TA", minimum: 3, weekdays: [2, 4, 6])], for: "cap2")
        let plans = [
            TeamDayPlan(day: monday, team: .cap2, people: [person("Dana Lee", job: "Unloader TA"), person("Luis Ortiz", job: "Unloader TA"),
                                                         person("Priya Shah", job: "Unloader TA", calledOff: true)]),
            TeamDayPlan(day: tuesday, team: .cap2, people: [person("Dana Lee", job: "Unloader TA")]),
            TeamDayPlan(day: monday, team: .stock1, people: [person("Keisha Brown", job: "Unloader TA")])
        ]
        let start = try XCTUnwrap(TeamDayPlan.date(fromKey: monday, calendar: calendar))
        let week = WeekOverview.build(teams: teams, plans: plans, start: start, days: 3, calendar: calendar, goals: goals)
        XCTAssertEqual(week[0].cells[0].goalGaps.map(\.shortText), ["Unloader TA 2 of 3"], "Monday is a truck day")
        XCTAssertTrue(week[0].cells[1].goalGaps.isEmpty, "Stock 1 has no goals")
        XCTAssertTrue(week[1].cells[0].goalGaps.isEmpty, "Tuesday isn't a truck day")
        XCTAssertTrue(week[2].cells[0].goalGaps.isEmpty, "Wednesday isn't planned yet: nothing to say")
        XCTAssertTrue(WeekOverview.build(teams: teams, plans: plans, start: start, days: 1, calendar: calendar)[0].cells[0].goalGaps.isEmpty)
    }

    func testTheCoverSheetSaysWhenLosingSomeoneMissesAGoal() {
        let goals = [CoverageGoal(job: "Stocking 2 TL"), CoverageGoal(job: "Stocking 2 TA", minimum: 3)]
        var day = TeamDayPlan(day: friday, team: .cap2, people: [
            person("Marcus Lee", job: "Stocking 2 TL"),
            person("Keisha Brown", job: "Stocking 2 TL"),
            person("Tasha Green", job: "Stocking 2 TA"),
            person("Dev Kumar", job: "Stocking 2 TA")
        ])
        let marcus = day.people[0].id, keisha = day.people[1].id, tasha = day.people[2].id
        day.setCalledOff(marcus, true)
        XCTAssertNil(day.goalShortfall(afterLosing: marcus, goals: goals, calendar: calendar), "Keisha still covers the TL goal")
        day.setLeftEarly(keisha, at: 19 * h)
        XCTAssertEqual(day.goalShortfall(afterLosing: keisha, goals: goals, calendar: calendar)?.text, "Stocking 2 TL: 0 of 1 working")
        // Already short, and shorter now: still said.
        day.setCalledOff(tasha, true)
        XCTAssertEqual(day.goalShortfall(afterLosing: tasha, goals: goals, calendar: calendar)?.text, "Stocking 2 TA: 1 of 3 working")
        XCTAssertNil(day.goalShortfall(afterLosing: tasha, goals: [], calendar: calendar))
    }

    func testGoalsAreKeptPerTeamAndRestoringKeepsWhatsOnThePhone() throws {
        var mine = CoverageGoals()
        XCTAssertTrue(mine.isEmpty)
        mine.setGoals([CoverageGoal(job: "Stocking 2 TL"), CoverageGoal(job: "  ")], for: "cap2")
        XCTAssertEqual(mine.goals(for: "cap2").map(\.job), ["Stocking 2 TL"], "A goal with no job isn't kept")
        XCTAssertTrue(mine.goals(for: "stock1").isEmpty)

        let again = try JSONDecoder().decode(CoverageGoals.self, from: JSONEncoder().encode(mine))
        XCTAssertEqual(again, mine)
        XCTAssertTrue(try JSONDecoder().decode(CoverageGoals.self, from: Data("{}".utf8)).isEmpty)

        var theirs = CoverageGoals()
        theirs.setGoals([CoverageGoal(job: "stocking 2 tl", minimum: 4), CoverageGoal(job: "Unloader TA", minimum: 3, weekdays: [2, 4, 6])], for: "cap2")
        theirs.setGoals([CoverageGoal(job: "Freight Processor")], for: "stock1")
        let merged = CoverageGoals.merged(mine, with: theirs)
        XCTAssertEqual(merged.goals(for: "cap2").map(\.text),
                       ["Stocking 2 TL: at least 1 every day", "Unloader TA: at least 3 on Mon, Wed, Fri"],
                       "The phone's goal for a job and days wins; a new one is added")
        XCTAssertEqual(merged.goals(for: "stock1").map(\.job), ["Freight Processor"])

        mine.setGoals([], for: "cap2")
        XCTAssertTrue(mine.isEmpty, "No goals takes the team off")
    }
}
