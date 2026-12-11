import XCTest
@testable import SecondBrainCore

/// Who can run what: the board itself, what Heads up says from it, Plan the day's preference for
/// people who can run a job, and covering a call-off.
final class CrossTrainingTests: XCTestCase {
    private func person(_ name: String, _ assignment: String = "", job: String = "", start: Int = 14 * 60, end: Int = 23 * 60,
                        calledOff: Bool = false) -> RosterEntry {
        RosterEntry(name: name, start: start, end: end, job: job, assignment: assignment, calledOff: calledOff)
    }

    func testTheBoardIsKeptByNameAndJob() throws {
        var board = CrossTraining()
        XCTAssertTrue(board.isEmpty)
        board.set("Dana Lee", job: "Stocking 2 TA", canRun: true)
        board.set("dana j. lee", job: "Unloader TA", canRun: true)
        board.set("Dana Lee", job: "STOCKING 2 TA (1-000-0000)", canRun: true)
        XCTAssertEqual(board.jobs(for: "Dana Lee"), ["Stocking 2 TA", "Unloader TA"], "Same person, same job: kept once")
        XCTAssertTrue(board.canRun("DANA LEE", job: "unloader ta"))
        XCTAssertFalse(board.canRun("Dana Lee", job: "Stocking 2 TL"))
        XCTAssertFalse(board.canRun("Dana Lee", job: ""))
        XCTAssertTrue(board.knows(job: "Unloader TA"))
        XCTAssertFalse(board.knows(job: "Stocking 2 TL"))
        XCTAssertFalse(board.hasEntry(for: "Luis Ortiz"))

        board.set("Luis Ortiz", job: "Unloader TA", canRun: true)
        XCTAssertEqual(board.names(whoCanRun: "Unloader TA"), ["Dana Lee", "Luis Ortiz"])

        board.set("Dana Lee", job: "Stocking 2 TA", canRun: false)
        board.set("Dana Lee", job: "Unloader TA", canRun: false)
        XCTAssertFalse(board.hasEntry(for: "Dana Lee"), "No jobs left: off the board")
        XCTAssertEqual(board.everyone.map(\.name), ["Luis Ortiz"])

        // It saves and reads back.
        board.setJobs(["Stocking 2 TL", " ", "stocking 2 tl"], for: "Keisha Brown")
        let again = try JSONDecoder().decode(CrossTraining.self, from: JSONEncoder().encode(board))
        XCTAssertEqual(again, board)
        XCTAssertEqual(again.jobs(for: "Keisha Brown"), ["Stocking 2 TL"])
        XCTAssertTrue(try JSONDecoder().decode(CrossTraining.self, from: Data("{}".utf8)).isEmpty)
    }

    func testRestoringABackupKeepsWhatsOnThePhone() {
        let mine = CrossTraining(people: [.init(name: "Dana Lee", jobs: ["Stocking 2 TA"])])
        let theirs = CrossTraining(people: [.init(name: "DANA LEE", jobs: ["Unloader TA"]), .init(name: "Priya Shah", jobs: ["Stocking 2 TL"])])
        let merged = CrossTraining.merged(mine, with: theirs)
        XCTAssertEqual(merged.jobs(for: "Dana Lee"), ["Stocking 2 TA"], "The phone's marks win")
        XCTAssertEqual(merged.jobs(for: "Priya Shah"), ["Stocking 2 TL"], "Someone new is added")
    }

    func testJobsAndPeopleToOffer() {
        let keyTasks = [JobKeyTasks(job: "Stocking 2 TA", tasks: ["Zone"])]
        let older = TeamDayPlan(day: "2026-12-01", team: .cap2, people: [person("Priya J Shah", job: "Unloader TA")])
        let newer = TeamDayPlan(day: "2026-12-02", team: .cap2, people: [person("Priya Shah", job: "STOCKING 2 TA"), person("Dana Lee", job: "Stocking 2 TL")])
        let board = CrossTraining(people: [.init(name: "Luis Ortiz", jobs: ["Freight Processor"])])
        XCTAssertEqual(CrossTraining.jobChoices(keyTasks: keyTasks, plans: [older, newer], skills: board),
                       ["Stocking 2 TA", "Stocking 2 TL", "Unloader TA", "Freight Processor"])
        XCTAssertEqual(CrossTraining.people(in: [newer, older]), ["Dana Lee", "Priya Shah"], "Once each, the latest spelling")
    }

    func testHeadsUpSaysNothingUntilTheBoardHasSomething() {
        let plan = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [
            person("Marcus Lee", "Process", job: "Stocking 2 TL", calledOff: true), person("Dana Lee", "Pull", job: "Unloader TA")
        ])
        XCTAssertEqual(plan.coverageWarnings(keyTasks: []), [], "An empty board says nothing")
        XCTAssertEqual(plan.coverageWarnings(keyTasks: [], skills: CrossTraining(people: [.init(name: "Someone Else", jobs: ["Bakery TA"])])), [],
                       "Nothing marked for these jobs or people, nothing said")
    }

    func testHeadsUpAfterACallOff() {
        var plan = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [
            person("Marcus Lee", "Process / Cleanup", job: "Stocking 2 TL", calledOff: true),
            person("Dana Lee", "Pull", job: "Unloader TA"),
            person("Priya Shah", "Zone", job: "Stocking 2 TA"),
            person("Luis Ortiz", "Bins", job: "Stocking 2 TA")
        ])
        var board = CrossTraining(people: [
            .init(name: "Marcus Lee", jobs: ["Stocking 2 TL"]),
            .init(name: "Priya Shah", jobs: ["Stocking 2 TA"]),
            .init(name: "Dana Lee", jobs: ["Stocking 2 TA"])
        ])
        var texts = plan.coverageWarnings(keyTasks: [], skills: board).map(\.text)
        XCTAssertEqual(texts, ["No one working can run Stocking 2 TL",
                               "Dana Lee is on Unloader TA but isn't marked as able to run it"],
                       "Luis isn't on the board, so nothing is said about him")

        board.set("Priya Shah", job: "Stocking 2 TL", canRun: true)
        board.set("Dana Lee", job: "Unloader TA", canRun: true)
        let warnings = plan.coverageWarnings(keyTasks: [], skills: board)
        XCTAssertEqual(warnings.map(\.text), ["Stocking 2 TL: Marcus Lee called off · Priya Shah can run it"])
        XCTAssertEqual(warnings.first?.kind, .canCover)

        // Someone working has the job: covered.
        plan.people[3].job = "Stocking 2 TL"
        board.set("Luis Ortiz", job: "Stocking 2 TA", canRun: true)
        texts = plan.coverageWarnings(keyTasks: [], skills: board).map(\.text)
        XCTAssertEqual(texts, ["Luis Ortiz is on Stocking 2 TL but isn't marked as able to run it"])

        plan.people[2].job = "Unloader TA"
        texts = plan.coverageWarnings(keyTasks: [], skills: board).map(\.text)
        XCTAssertEqual(texts, ["Not marked as able to run their job: Luis Ortiz (Stocking 2 TL), Priya Shah (Unloader TA)"])
        XCTAssertEqual(plan.summary(keyTasks: [], skills: board).warnings.count, 1)
    }

    func testPlanTheDayPrefersPeopleWhoCanRunTheJob() {
        let keyTasks = [JobKeyTasks(job: "Stocking 2 TL", tasks: ["Process", "Audits"], everyDay: ["Process"])]
        // The TL is on Audits; someone else needs Process, and no one else is a TL.
        let plan = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [
            person("Marcus Lee", "Audits", job: "Stocking 2 TL"),
            person("Ava Chen", "", job: "Stocking 2 TA"),
            person("Priya Shah", "", job: "Stocking 2 TA"),
            person("Zoe Park", "", job: "Stocking 2 TA")
        ])
        // Without the board, the starred task goes to whoever comes first.
        let plain = plan.proposals(keyTasks: keyTasks, history: [])
        XCTAssertEqual(plain.first { $0.pieces.contains("Process") }?.name, "Ava Chen")

        // Priya can run it: she gets it, and it says why.
        var board = CrossTraining(people: [.init(name: "Priya Shah", jobs: ["Stocking 2 TL", "Stocking 2 TA"])])
        var proposals = plan.proposals(keyTasks: keyTasks, history: [], skills: board)
        let priya = proposals.first { $0.name == "Priya Shah" }
        XCTAssertEqual(priya?.pieces, ["Process"])
        XCTAssertEqual(priya?.reasons, ["Covers Process", "Can run Stocking 2 TL"])

        // No one can run it: not someone the board says can't.
        board = CrossTraining(people: [.init(name: "Ava Chen", jobs: ["Stocking 2 TA"])])
        proposals = plan.proposals(keyTasks: keyTasks, history: [], skills: board)
        XCTAssertEqual(proposals.first { $0.pieces.contains("Process") }?.name, "Priya Shah", "Ava is marked for TA only")
    }

    func testCoveringACallOff() {
        let history = [TeamDayPlan(day: "2026-12-02", team: .cap2, people: [person("Luis Ortiz", "Cleanup"), person("Luis Ortiz", "Cleanup")]),
                       TeamDayPlan(day: "2026-12-01", team: .cap2, people: [person("Luis Ortiz", "Cleanup")]),
                       TeamDayPlan(day: "2026-12-04", team: .cap2, people: [person("Dana Lee", "Cleanup")])]
        var plan = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [
            person("Marcus Lee", "Process / Pull / Cleanup", job: "Stocking 2 TL", calledOff: true),
            person("Dana Lee", "Zone", job: "Stocking 2 TA"),
            person("Priya Shah", "Bins / Pull", job: "Stocking 2 TA"),
            person("Luis Ortiz", "Throw truck / Breakdown", job: "Stocking 2 TA"),
            person("Kim Lo", "", job: "Stocking 2 TA", start: 5 * 60, end: 13 * 60)
        ])
        let marcus = plan.people[0].id
        let board = CrossTraining(people: [.init(name: "Priya Shah", jobs: ["Stocking 2 TL"])])
        let suggestions = plan.coverSuggestions(for: marcus, skills: board, history: history)
        XCTAssertEqual(suggestions.map(\.piece), ["Process", "Cleanup"], "Pull is already Priya's")
        XCTAssertEqual(suggestions.map(\.name), ["Priya Shah", "Priya Shah"], "She can run the TL job")
        XCTAssertEqual(suggestions[0].reason, "Can run Stocking 2 TL")

        let plain = plan.coverSuggestions(for: marcus, history: history)
        XCTAssertEqual(plain.map(\.name), ["Dana Lee", "Luis Ortiz"],
                       "No board: the lightest load on at the same time, then who's had Cleanup most (a later day doesn't count)")
        XCTAssertEqual(plain[1].reason, "Had it 3 times lately")
        XCTAssertFalse(plain.contains { $0.name == "Kim Lo" }, "Kim isn't on when Marcus would be")

        // Giving them out.
        for suggestion in plain { plan.give(piece: suggestion.piece, to: [suggestion.personID]) }
        XCTAssertEqual(plan.people[1].assignment, "Zone / Process")
        XCTAssertTrue(plan.coverSuggestions(for: marcus, history: history).isEmpty, "Everything is covered now")
        XCTAssertTrue(plan.coverSuggestions(for: UUID()).isEmpty)
    }

    func testAskingWhoCanRunAJob() {
        let board = CrossTraining(people: [.init(name: "Priya Shah", jobs: ["Stocking 2 TL"]), .init(name: "Marcus Lee", jobs: ["Stocking 2 TL"]),
                                           .init(name: "Dana Lee", jobs: ["Unloader TA"])])
        let plan = TeamDayPlan(day: "2026-12-03", team: .cap2, people: [person("Priya J Shah", "Zone"), person("Marcus Lee", calledOff: true)])
        let teams = [(name: "CAP 2", plan: plan)]
        XCTAssertEqual(PlannerVoice.whoCanRun("stocking 2 tl", skills: board, teams: teams),
                       "Marcus Lee and Priya Shah can run Stocking 2 TL. Working today: Priya Shah.")
        XCTAssertEqual(PlannerVoice.whoCanRun("unloader", skills: board, teams: teams),
                       "Dana Lee can run Unloader TA. Not working today.")
        XCTAssertEqual(PlannerVoice.whoCanRun("Bakery", skills: board, teams: teams),
                       "No one is marked as able to run Bakery yet. Mark it in the Planner under More, Who can run what.")
        XCTAssertEqual(PlannerVoice.whoCanRun(" ", skills: board, teams: teams), "Which job?")
    }

    func testListsReadNaturally() {
        XCTAssertEqual(TeamDayPlan.andList(["Dana Lee"]), "Dana Lee")
        XCTAssertEqual(TeamDayPlan.andList(["Dana Lee", "Luis Ortiz"]), "Dana Lee and Luis Ortiz")
        XCTAssertEqual(TeamDayPlan.orList(["A", "B", "C"]), "A, B or C")
        XCTAssertEqual(TeamDayPlan.orList([]), "")
    }
}
