import XCTest
@testable import SecondBrainCore

final class PlannerToolsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()
    private let h = 60

    private func person(_ name: String, _ assignment: String = "", job: String = "Stocking 2 TA", start: Int = 14 * 60,
                        end: Int = 23 * 60, lunch: Int? = nil, calledOff: Bool = false) -> RosterEntry {
        RosterEntry(name: name, start: start, end: end, lunchStart: lunch, lunchEnd: lunch.map { $0 + 60 },
                    job: job, assignment: assignment, calledOff: calledOff)
    }

    func testCheckingInMarksPiecesDoneOrBehind() {
        var plan = TeamDayPlan(day: "2026-12-04", team: .cap2, people: [person("Tara Quinn", "Throw truck / Pull / Zone"), person("Ravi Shah", "Process")])
        let tara = plan.people[0].id
        plan.checkIn([tara: ["throw truck": .done, "Pull": .behind, "Bins": .done]], at: Date())
        XCTAssertNotNil(plan.checkedInAt)
        XCTAssertEqual(plan.people[0].status(of: "Throw truck"), .done)
        XCTAssertEqual(plan.people[0].status(of: "Pull"), .behind)
        XCTAssertEqual(plan.people[0].status(of: "Zone"), .open)
        XCTAssertEqual(plan.people[0].finished, ["Throw truck"], "Pieces not in the assignment are ignored")
        XCTAssertEqual(plan.people[0].progressText, "1 of 3 done · Pull behind")
        XCTAssertNil(plan.people[1].progressText, "Ravi wasn't checked on")
        XCTAssertEqual(plan.coverageWarnings(keyTasks: []).first?.text, "Behind: Pull (Tara Quinn)")

        // Close-out starts from the check-in; what gets done is no longer behind.
        plan.closeOut(finished: [tara: ["Throw truck", "Pull"]], at: Date())
        XCTAssertEqual(plan.people[0].behind, [])
        XCTAssertEqual(plan.unfinished.map(\.text), ["Process", "Zone"])
        XCTAssertFalse(plan.coverageWarnings(keyTasks: []).contains { $0.kind == .behind }, "Nothing behind after close-out")
        XCTAssertEqual(PieceStatus.open.next, .done)
        XCTAssertEqual(PieceStatus.behind.next, .open)
    }

    func testPlanTheDaySuggestsWithoutTouchingWhatsSet() {
        let keyTasks = [JobKeyTasks(job: "Stocking 2 TA", tasks: ["Throw truck", "Breakdown", "Pull", "Zone", "Bins"], everyDay: ["Throw truck", "Zone"])]
        let history = [
            TeamDayPlan(day: "2026-12-02", team: .cap2, people: [person("Tara Quinn", "Throw truck / Pull"), person("Lee Park", "Zone")]),
            TeamDayPlan(day: "2026-12-03", team: .cap2, people: [person("Tara Quinn", "Throw truck / Pull"), person("Lee Park", "Zone / Bins")])
        ]
        let plan = TeamDayPlan(day: "2026-12-04", team: .cap2, people: [
            person("Tara Quinn"), person("Ravi Shah", "Process"), person("Jo Bell"), person("Kim Lo"), person("Sam Reed", calledOff: true)
        ])
        let proposals = plan.proposals(keyTasks: keyTasks, history: history)
        XCTAssertEqual(proposals.map(\.name), ["Jo Bell", "Kim Lo", "Tara Quinn"], "Ravi has one already; Sam called off")
        let byName = Dictionary(uniqueKeysWithValues: proposals.map { ($0.name, $0) })
        XCTAssertEqual(byName["Tara Quinn"]?.text, "Throw truck / Pull")
        XCTAssertEqual(byName["Tara Quinn"]?.reasons, ["Same as last time"])
        XCTAssertEqual(byName["Jo Bell"]?.text, "Zone", "Zone is starred and nobody had it; Jo and Kim have nothing yet")
        XCTAssertEqual(byName["Jo Bell"]?.reasons, ["Covers Zone"])
        XCTAssertEqual(byName["Kim Lo"]?.text, "Breakdown / Bins", "Two of the job's least-used key tasks")
        XCTAssertTrue(TeamDayPlan(day: "2026-12-04", team: .cap2, people: [person("Ravi Shah", "Process")])
            .proposals(keyTasks: keyTasks, history: history).isEmpty)
    }

    func testTheCoverageTimeline() {
        let plan = TeamDayPlan(day: "2026-12-04", team: .cap2, people: [
            person("Tara Quinn", start: 14 * h, end: 23 * h, lunch: 18 * h),
            person("Ravi Shah", start: 14 * h + 30, end: 23 * h, lunch: 18 * h),
            person("Lee Park", start: 16 * h, end: 24 * h + 30, lunch: 19 * h),
            person("Sam Reed", calledOff: true)
        ])
        let timeline = CoverageTimeline(plan: plan)
        XCTAssertEqual(timeline.start, 14 * h)
        XCTAssertEqual(timeline.end, 25 * h, "Rounded out to the hour")
        XCTAssertEqual(timeline.rows.map(\.name), ["Tara Quinn", "Ravi Shah", "Lee Park"])
        let counts = Dictionary(uniqueKeysWithValues: timeline.hours.map { ($0.minute / 60, $0.onFloor) })
        XCTAssertEqual(counts[14], 1, "Ravi starts at 2:30")
        XCTAssertEqual(counts[16], 3)
        XCTAssertEqual(counts[18], 1, "Two at lunch")
        XCTAssertEqual(counts[23], 1)
        XCTAssertEqual(timeline.thinnest?.minute, 14 * h, "The first thin hour")
    }

    func testDayTemplatesByJob() {
        var source = TeamDayPlan(day: "2026-12-01", team: .cap2, people: [
            person("Tara Quinn", "Throw truck / Pull"), person("Lee Park", "Zone / Bins"),
            person("Ravi Shah", "Process", job: "Stocking 2 TL"), person("Sam Reed", "Mods", calledOff: true)
        ])
        source.blocks = [TeamBlock(start: 14 * h, end: 18 * h, title: "Truck", assignments: [TeamAssignment(personID: source.people[0].id, area: "Dock")]),
                         TeamBlock(start: 18 * h, end: 19 * h, title: "", kind: .lunch)]
        let template = DayTemplate.from(source, name: " Truck day ")
        XCTAssertEqual(template.name, "Truck day")
        XCTAssertEqual(template.blocks.map(\.title), ["Truck", ""])
        XCTAssertEqual(template.jobs.map(\.job), ["Stocking 2 TA", "Stocking 2 TL"])
        XCTAssertEqual(template.jobs[0].assignments, ["Zone / Bins", "Throw truck / Pull"], "In the Planner's order; called-off people left out")
        XCTAssertEqual(template.summary, "2 time blocks · 3 assignments")

        let history = [TeamDayPlan(day: "2026-12-03", team: .cap2, people: [person("Kim Lo", "Zone / Bins")])]
        var today = TeamDayPlan(day: "2026-12-04", team: .cap2, people: [
            person("Jo Bell"), person("Kim Lo"), person("Ravi Shah", job: "Stocking 2 TL"), person("Tara Quinn", "Pull")
        ])
        let result = template.apply(to: &today, history: history, replaceBlocks: false)
        XCTAssertEqual(result.blocks, 2, "No blocks yet, so they're added")
        XCTAssertEqual(result.assignments, 3)
        XCTAssertEqual(today.people.map(\.assignment), ["Throw truck / Pull", "Zone / Bins", "Process", "Pull"],
                       "Kim gets what she had last time; Jo gets the other; Tara keeps hers")
        XCTAssertTrue(today.blocks[0].assignments.isEmpty, "Areas aren't copied by template")

        var withBlocks = today
        withBlocks.blocks = [TeamBlock(start: 0, end: 60, title: "Mine")]
        XCTAssertEqual(template.apply(to: &withBlocks, history: [], replaceBlocks: false).blocks, 0, "Yours are kept unless you replace them")
        XCTAssertEqual(withBlocks.blocks.map(\.title), ["Mine"])

        let saved = try? JSONDecoder().decode(DayTemplate.self, from: JSONEncoder().encode(template))
        XCTAssertEqual(saved, template)
    }

    func testSiriAnswers() {
        var plan = TeamDayPlan(day: "2026-12-04", team: .cap2, people: [
            person("Tara Quinn", "Throw truck / Zone"), person("Lee Park", "Zone"), person("Lee Tran", "Pull"), person("Sam Reed", "Zone", calledOff: true)
        ])
        plan.blocks = [TeamBlock(start: 14 * h, end: 18 * h, title: "Freight", assignments: [TeamAssignment(personID: plan.people[2].id, area: "Dairy")])]
        let teams = [(name: "CAP 2", plan: plan)]
        XCTAssertEqual(PlannerVoice.whoIsOn("zone", teams: teams), "Lee Park and Tara Quinn are on zone.")
        XCTAssertEqual(PlannerVoice.whoIsOn("Dairy", teams: teams, at: 15 * h), "Lee Tran is on Dairy.")
        XCTAssertEqual(PlannerVoice.whoIsOn("Dairy", teams: teams, at: 19 * h), "No one is on Dairy today.")
        XCTAssertEqual(PlannerVoice.people(named: "tara", in: teams).map(\.person.name), ["Tara Quinn"])
        XCTAssertEqual(PlannerVoice.people(named: "Lee", in: teams).map(\.person.name), ["Lee Park", "Lee Tran"], "Two Lees: Siri asks which")
        XCTAssertEqual(PlannerVoice.people(named: "Lee Tran", in: teams).map(\.person.name), ["Lee Tran"])
        XCTAssertTrue(PlannerVoice.people(named: "Sam", in: teams).isEmpty, "Called off")

        let blocks = PlannerNow.blocks(name: "CAP 2", plan: plan, calendar: calendar)
        let three = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 15))!
        let chicago = TimeZone(identifier: "America/Chicago")!
        XCTAssertTrue(PlannerVoice.now(blocks, at: three, timeZone: chicago).hasPrefix("CAP 2: Freight until 6:00"))
        let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 12))!
        XCTAssertTrue(PlannerVoice.now(blocks, at: noon, timeZone: chicago).hasPrefix("Nothing is going on right now. Next: CAP 2 Freight at 2:00"))
    }

    func testProgressAtAGlanceAndGivingATaskToSeveral() {
        var plan = TeamDayPlan(day: "2026-12-04", team: .cap2, people: [
            person("Tara Quinn", "Throw truck / Pull / Zone"), person("Ravi Shah", "Process"), person("Lee Park"),
            person("Sam Reed", "Bins", calledOff: true)
        ])
        XCTAssertEqual(plan.progress, DayProgress(done: 0, behind: 0, total: 4), "Called-off pieces don't count")
        XCTAssertNil(plan.progress.text, "Nothing marked yet")
        plan.checkIn([plan.people[0].id: ["Throw truck": .done, "Pull": .behind]], at: Date())
        XCTAssertEqual(plan.progress.text, "1 of 4 done · 1 behind")
        plan.closeOut(finished: [plan.people[0].id: ["Throw truck", "Pull", "Zone"], plan.people[1].id: ["Process"]], at: Date())
        XCTAssertEqual(plan.progress.text, "All 4 done")

        let ids = plan.people.map(\.id)
        XCTAssertEqual(plan.give(piece: "zone / Cleanup", to: ids), 3, "Tara gets Cleanup, Ravi and Lee get both; Sam called off")
        XCTAssertEqual(plan.people[0].assignment, "Throw truck / Pull / Zone / Cleanup", "Tara had Zone already")
        XCTAssertEqual(plan.people[1].assignment, "Process / zone / Cleanup")
        XCTAssertEqual(plan.people[2].assignment, "zone / Cleanup")
        XCTAssertEqual(plan.people[3].assignment, "Bins")
        XCTAssertEqual(plan.give(piece: "Zone", to: ids), 0, "Everyone has it now")
        XCTAssertEqual(plan.give(piece: " / ", to: ids), 0)
    }

    func testPlansSavedBeforeCheckInsStillOpen() throws {
        let old = #"{"day":"2026-12-01","team":"cap2","people":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Sam Reed","start":840,"end":1380,"finished":["Zone"]}],"blocks":[]}"#
        let decoded = try JSONDecoder().decode(TeamDayPlan.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.people[0].behind, [])
        XCTAssertNil(decoded.checkedInAt)
    }
}
