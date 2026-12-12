import XCTest
@testable import SecondBrainCore

/// Left early: kept as a time only, who's still here after it, Heads up, covering the rest of their
/// work, and nothing they didn't finish getting lost at the close-out.
final class LeftEarlyTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()
    private let h = 60

    private func person(_ name: String, _ assignment: String = "", job: String = "", start: Int = 14 * 60, end: Int = 23 * 60,
                        lunch: Int? = nil, calledOff: Bool = false, leftAt: Int? = nil) -> RosterEntry {
        RosterEntry(name: name, start: start, end: end, lunchStart: lunch, lunchEnd: lunch.map { $0 + 60 },
                    job: job, assignment: assignment, calledOff: calledOff, leftAt: leftAt)
    }

    func testLeavingEarlyIsATimeOnlyAndOlderPlansStillOpen() throws {
        // A plan saved before leaving early existed still opens.
        let old = """
        {"day":"2026-12-11","team":"cap2","people":[{"id":"\(UUID().uuidString)","name":"Dana Lee","start":840,"end":1380,"assignment":"Pull"}],"blocks":[]}
        """
        let plan = try JSONDecoder().decode(TeamDayPlan.self, from: Data(old.utf8))
        XCTAssertNil(plan.people[0].leftAt)
        XCTAssertEqual(plan.stillHere().map(\.name), ["Dana Lee"])

        var day = TeamDayPlan(day: "2026-12-11", team: .cap2, people: [person("Dana Lee", "Pull / Zone"), person("Luis Ortiz")])
        let dana = day.people[0].id
        XCTAssertFalse(day.setLeftEarly(dana, at: 23 * h), "The end of the shift isn't early")
        XCTAssertFalse(day.setLeftEarly(dana, at: 24 * h))
        XCTAssertTrue(day.setLeftEarly(dana, at: 19 * h + 30))
        XCTAssertEqual(day.person(dana)?.leftText, "Left 7:30 PM")
        XCTAssertEqual(day.person(dana)?.effectiveEnd, 19 * h + 30)
        XCTAssertTrue(day.shareText(dateTitle: "Fri").contains("Dana Lee 2:00–11:00 PM (left 7:30 pm) — Pull / Zone"))

        // It saves and reads back.
        let again = try JSONDecoder().decode(TeamDayPlan.self, from: JSONEncoder().encode(day))
        XCTAssertEqual(again.person(dana)?.leftAt, 19 * h + 30)

        // Back on the floor clears it.
        XCTAssertTrue(day.setLeftEarly(dana, at: nil))
        XCTAssertNil(day.person(dana)?.leftAt)
        XCTAssertFalse(day.setLeftEarly(dana, at: nil), "Nothing to clear")

        // A call-off wins: marking one clears the time, and someone called off can't leave early.
        day.setLeftEarly(dana, at: 18 * h)
        day.setCalledOff(dana, true)
        XCTAssertNil(day.person(dana)?.leftAt)
        XCTAssertFalse(day.setLeftEarly(dana, at: 18 * h))
        // Even a file with both reads as a call-off.
        var both = person("Keisha Brown", calledOff: true)
        both.leftAt = 18 * h
        XCTAssertNil(both.leftEarlyAt)
        XCTAssertNil(both.leftText)
        XCTAssertEqual(both.effectiveEnd, 23 * h)

        // A time before the shift starts is kept at the start.
        day.setCalledOff(dana, false)
        day.setLeftEarly(dana, at: 10 * h)
        XCTAssertEqual(day.person(dana)?.leftAt, 14 * h)
    }

    func testThePickerStartsAtNowToTheNearestFiveMinutes() throws {
        let day = TeamDayPlan(day: "2026-12-11", team: .stock1, people: [person("Priya Shah", start: 22 * h, end: 31 * h)])
        let id = day.people[0].id
        XCTAssertEqual(day.suggestedLeaveTime(for: id, now: 25 * h + 33), 25 * h + 35)
        XCTAssertEqual(day.suggestedLeaveTime(for: id, now: 25 * h + 32), 25 * h + 30)
        XCTAssertEqual(day.suggestedLeaveTime(for: id, now: 20 * h), 22 * h, "Before the shift: its start")
        XCTAssertEqual(day.suggestedLeaveTime(for: id, now: 40 * h), 31 * h - 5, "After the shift: just before its end")

        // Now, in the plan's minutes: 1:00 AM the next morning is past midnight of the plan's day.
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 1, minute: 0)))
        XCTAssertEqual(day.minute(at: date, calendar: calendar), 25 * h)
    }

    func testTheyStopCountingAfterTheyLeave() throws {
        var day = TeamDayPlan(day: "2026-12-11", team: .cap2, people: [
            person("Dana Lee", "Throw truck", lunch: 18 * h, leftAt: 19 * h + 30),
            person("Luis Ortiz", "Pull", lunch: 18 * h),
            person("Keisha Brown", "Zone", calledOff: true)
        ])
        XCTAssertEqual(day.stillHere(at: 19 * h).map(\.name), ["Dana Lee", "Luis Ortiz"], "Before her time she's still here")
        XCTAssertEqual(day.stillHere(at: 19 * h + 30).map(\.name), ["Luis Ortiz"])
        XCTAssertEqual(day.stillHere().map(\.name), ["Luis Ortiz"], "With no time the day is over")
        XCTAssertEqual(day.goneEarly().map(\.name), ["Dana Lee"])
        XCTAssertEqual(day.working.count, 2, "She still worked today: the close-out asks about her")

        // Time blocks: in the one she left during, not the ones after.
        let freight = TeamBlock(start: 19 * h, end: 20 * h, title: "Freight")
        let zone = TeamBlock(start: 20 * h, end: 23 * h, title: "Zone")
        day.blocks = [freight, zone]
        XCTAssertEqual(day.onShift(during: freight).map(\.name), ["Dana Lee", "Luis Ortiz"])
        XCTAssertEqual(day.onShift(during: zone).map(\.name), ["Luis Ortiz"])

        // Coverage timeline: her bar stops when she left, and she isn't counted after.
        let timeline = CoverageTimeline(plan: day)
        let row = try XCTUnwrap(timeline.rows.first { $0.name == "Dana Lee" })
        XCTAssertEqual(row.end, 19 * h + 30)
        XCTAssertEqual(row.leftAt, 19 * h + 30)
        XCTAssertEqual(row.shiftEnd, 23 * h)
        XCTAssertEqual(timeline.end, 23 * h, "The day still runs to the end of the shifts")
        XCTAssertEqual(timeline.hours.first { $0.minute == 19 * h }?.onFloor, 2)
        XCTAssertEqual(timeline.hours.first { $0.minute == 20 * h }?.onFloor, 1)

        // Lock Screen and Watch: with blocks, she drops off the later ones.
        let blocks = PlannerNow.blocks(name: "CAP 2", plan: day, calendar: calendar)
        XCTAssertEqual(blocks.map(\.lines), [["Dana L.: Throw truck", "Luis O.: Pull"], ["Luis O.: Pull"]])
        // Without blocks, the shift is split where she left.
        day.blocks = []
        let shift = PlannerNow.blocks(name: "CAP 2", plan: day, calendar: calendar)
        XCTAssertEqual(shift.count, 2)
        XCTAssertEqual(shift.map(\.lines), [["Dana L.: Throw truck", "Luis O.: Pull"], ["Luis O.: Pull"]])
        XCTAssertEqual(shift[1].start, shift[0].end)

        // Siri: she isn't on anything after she left.
        let teams = [(name: "CAP 2", plan: day)]
        XCTAssertEqual(PlannerVoice.whoIsOn("Throw truck", teams: teams, at: 19 * h), "Dana Lee is on Throw truck.")
        XCTAssertEqual(PlannerVoice.whoIsOn("Throw truck", teams: teams, at: 20 * h), "No one is on Throw truck today.")

        // Plan the day doesn't plan for her.
        day.people[0].assignment = ""
        let keyTasks = [JobKeyTasks(job: "Stocking 2 TA", tasks: ["Zone"], everyDay: ["Zone"])]
        XCTAssertFalse(day.proposals(keyTasks: keyTasks, history: []).contains { $0.name == "Dana Lee" })
    }

    func testHeadsUpOnceTheirTimePasses() {
        let keyTasks = [JobKeyTasks(job: "Stocking 2 TA", tasks: ["Zone", "Pull"], everyDay: ["Zone"])]
        let day = TeamDayPlan(day: "2026-12-11", team: .cap2, people: [
            person("Dana Lee", "Zone", job: "Stocking 2 TA", leftAt: 19 * h + 30),
            person("Luis Ortiz", "Pull", job: "Stocking 2 TA"),
            person("Priya Shah", "Process", job: "Stocking 2 TL")
        ])
        let before = day.coverageWarnings(keyTasks: keyTasks, at: 19 * h)
        XCTAssertFalse(before.contains { $0.kind == .uncovered }, "Dana is still on Zone until 7:30")
        let after = day.coverageWarnings(keyTasks: keyTasks, at: 20 * h)
        XCTAssertTrue(after.contains { $0.text == "No one on Zone" }, "\(after.map(\.text))")
        XCTAssertTrue(day.coverageWarnings(keyTasks: keyTasks).contains { $0.text == "No one on Zone" }, "No time: the day is over")

        // Who can run what names who left early, like a call-off.
        let board = CrossTraining(people: [.init(name: "Priya Shah", jobs: ["Stocking 2 TL", "Stocking 2 TA"]),
                                           .init(name: "Luis Ortiz", jobs: ["Stocking 2 TA"])])
        let solo = TeamDayPlan(day: "2026-12-11", team: .cap2, people: [
            person("Dana Lee", "Zone", job: "Unloader TA", leftAt: 19 * h + 30),
            person("Priya Shah", "Process", job: "Stocking 2 TL")
        ])
        XCTAssertTrue(solo.coverageWarnings(keyTasks: [], skills: board, at: 19 * h).isEmpty, "\(solo.coverageWarnings(keyTasks: [], skills: board, at: 19 * h).map(\.text))")
        var unloader = board
        unloader.set("Priya Shah", job: "Unloader TA", canRun: true)
        XCTAssertTrue(solo.coverageWarnings(keyTasks: [], skills: unloader, at: 20 * h)
                        .contains { $0.text == "Unloader TA: Dana Lee left early · Priya Shah can run it" })
    }

    func testCoveringTheRestOfTheirWork() throws {
        var day = TeamDayPlan(day: "2026-12-11", team: .cap2, people: [
            person("Dana Lee", "Throw truck / Breakdown / Pull / Bins", job: "Stocking 2 TA", leftAt: 19 * h + 30),
            person("Luis Ortiz", "Pull", job: "Stocking 2 TA", start: 14 * h, end: 19 * h),
            person("Keisha Brown", "Process", job: "Stocking 2 TL", start: 16 * h, end: 25 * h),
            person("Marcus Lee", "Zone", job: "Stocking 2 TA", start: 14 * h, end: 23 * h, leftAt: 18 * h)
        ])
        let dana = day.people[0].id
        day.people[0].setStatus(.done, for: "Throw truck")

        let suggestions = day.coverSuggestions(for: dana)
        XCTAssertEqual(suggestions.map(\.piece), ["Breakdown", "Bins"],
                       "Not what she finished, and not Pull, which Luis has")
        XCTAssertTrue(suggestions.allSatisfy { $0.name == "Keisha Brown" },
                      "Keisha is on for the rest of Dana's shift; Luis's shift ends first and Marcus left before her")
        XCTAssertEqual(day.coverCandidates(for: dana).map(\.name), ["Luis Ortiz", "Keisha Brown"])

        // A call-off still covers their whole assignment, with no one who left early.
        var calledOff = day
        calledOff.setCalledOff(dana, true)
        calledOff.people[0].finished = []
        XCTAssertEqual(calledOff.coverSuggestions(for: dana).map(\.piece), ["Throw truck", "Breakdown", "Bins"])
        XCTAssertFalse(calledOff.coverCandidates(for: dana).contains { $0.name == "Marcus Lee" })
    }

    func testWhatTheyDidntFinishIsNeverLost() throws {
        var day = TeamDayPlan(day: "2026-12-11", team: .cap2, people: [
            person("Dana Lee", "Throw truck / Breakdown / Bins", job: "Stocking 2 TA", leftAt: 19 * h + 30),
            person("Keisha Brown", "Process", job: "Stocking 2 TL")
        ])
        let dana = day.people[0].id, keisha = day.people[1].id
        day.people[0].setStatus(.done, for: "Throw truck")
        day.people[0].setStatus(.behind, for: "Breakdown")
        XCTAssertEqual(day.peopleToTrack.map(\.name), ["Dana Lee", "Keisha Brown"], "Check-in and close-out still ask about her")
        XCTAssertEqual(day.unfinished.map(\.text), ["Breakdown", "Bins", "Process"], "Nothing taken over yet: all still hers")
        XCTAssertEqual(day.progress, DayProgress(done: 1, behind: 1, total: 4))

        // Keisha takes Breakdown: it's hers now, counted once, and Dana's behind mark goes with it.
        day.handOver("Breakdown", from: dana, to: keisha)
        XCTAssertEqual(day.handedOff(day.person(dana)!), ["Breakdown"])
        XCTAssertEqual(day.trackedPieces(for: day.person(dana)!), ["Throw truck", "Bins"])
        XCTAssertEqual(day.progress, DayProgress(done: 1, behind: 0, total: 4))
        XCTAssertTrue(day.behindNow.isEmpty)
        XCTAssertEqual(day.unfinished.map { "\($0.text) (\($0.person))" }, ["Bins (Dana Lee)", "Process (Keisha Brown)", "Breakdown (Keisha Brown)"])

        // Close out: Keisha finished Breakdown, nobody did Bins. Bins carries, under Dana.
        day.closeOut(finished: [dana: ["Throw truck"], keisha: ["Breakdown", "Process"]], at: Date())
        XCTAssertEqual(day.unfinished.map { "\($0.text) (\($0.person))" }, ["Bins (Dana Lee)"])

        // Back on the floor: her pieces are hers again (and Keisha keeps what she was given).
        day.setLeftEarly(dana, at: nil)
        XCTAssertEqual(day.trackedPieces(for: day.person(dana)!), ["Throw truck", "Breakdown", "Bins"])
    }

    func testSomeoneElsesPieceWithTheSameNameDoesNotTakeTheirs() throws {
        // Marcus and Tasha both have "Pull" — each their own. Marcus leaves with his Pull behind.
        var day = TeamDayPlan(day: "2026-12-11", team: .cap2, people: [
            person("Marcus Lee", "Process / Pull / Cleanup", job: "Stocking 2 TL", leftAt: 19 * h),
            person("Tasha Green", "Throw truck / Pull", job: "Stocking 2 TA")
        ])
        let marcus = day.people[0].id, tasha = day.people[1].id
        day.people[0].setStatus(.behind, for: "Pull")
        XCTAssertTrue(day.handedOff(day.person(marcus)!).isEmpty, "Nothing was handed over")
        XCTAssertEqual(day.trackedPieces(for: day.person(marcus)!), ["Process", "Pull", "Cleanup"], "His Pull is still his")
        XCTAssertEqual(day.behindNow.map(\.piece), ["Pull"])
        day.closeOut(finished: [marcus: ["Process"], tasha: ["Throw truck", "Pull"]], at: Date())
        XCTAssertEqual(day.unfinished.map { "\($0.text) (\($0.person))" }, ["Pull (Marcus Lee)", "Cleanup (Marcus Lee)"],
                       "His unfinished Pull carries over instead of vanishing")
    }
}
