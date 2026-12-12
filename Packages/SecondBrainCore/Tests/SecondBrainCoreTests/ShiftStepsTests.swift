import XCTest
@testable import SecondBrainCore

/// Your own start-of-shift steps: renaming, hiding, reordering and adding steps, suggestions by
/// area, what a widget or the Watch shows, and lists saved before (or without) any changes.
final class ShiftStepsTests: XCTestCase {
    typealias List = ShiftStart.StepList

    func testNoSavedListIsTheFourBuiltInSteps() {
        XCTAssertEqual(List.decode(""), .standard)
        XCTAssertEqual(List.decode("not json"), .standard)
        XCTAssertEqual(List.standard.entries.map(\.id), ["team", "topThree", "huddle", "walk"])
        XCTAssertTrue(List.standard.isStandard)
        let items = ShiftStart.items(.init(), list: List.decode(""))
        XCTAssertEqual(items.map(\.title), ["Plan who's on what", "Pick today's top 3", "Hold the huddle", "Walk the floor"])
        XCTAssertEqual(items, ShiftStart.items(.init()), "Same as before steps could be changed")
    }

    func testRenamingKeepsTheStepTickingItself() {
        var list = List.standard
        list.rename("huddle", to: "  Team talk ")
        let items = ShiftStart.items(.init(marked: [.huddle]), list: list)
        XCTAssertEqual(items[2].title, "Team talk")
        XCTAssertTrue(items[2].done, "A renamed built-in step still ticks itself")
        XCTAssertTrue(list.entries[2].isRenamed)

        list.rename("huddle", to: "")
        XCTAssertEqual(list.entries[2].title, "Hold the huddle", "An empty name puts the built-in name back")
        XCTAssertFalse(list.entries[2].isRenamed)
        list.rename("huddle", to: "Hold the huddle")
        XCTAssertEqual(list.entries[2].name, "", "Typing the built-in name back isn't a rename")
    }

    func testHiddenStepsAreLeftOutButCanComeBack() {
        var list = List.standard
        XCTAssertTrue(list.setHidden("walk", true))
        XCTAssertTrue(list.setHidden("topThree", true))
        let items = ShiftStart.items(.init(), list: list)
        XCTAssertEqual(items.map(\.id), ["team", "huddle"])
        XCTAssertEqual(list.entries.count, 4, "Hidden built-in steps stay on the list")
        XCTAssertFalse(list.isStandard)
        XCTAssertTrue(list.setHidden("walk", false))
        XCTAssertEqual(ShiftStart.items(.init(), list: list).map(\.id), ["team", "huddle", "walk"])
    }

    func testStepsCanBeReordered() {
        var list = List.standard
        list.move(fromOffsets: IndexSet(integer: 3), toOffset: 0)
        XCTAssertEqual(list.entries.map(\.id), ["walk", "team", "topThree", "huddle"])
        list.move(fromOffsets: IndexSet(integer: 0), toOffset: 4)
        XCTAssertEqual(list.entries.map(\.id), ["team", "topThree", "huddle", "walk"])
        list.move(fromOffsets: IndexSet([0, 1]), toOffset: 3)
        XCTAssertEqual(list.entries.map(\.id), ["huddle", "team", "topThree", "walk"])
        list.move(fromOffsets: IndexSet(integer: 9), toOffset: 0)
        XCTAssertEqual(list.entries.map(\.id), ["huddle", "team", "topThree", "walk"], "Out of range does nothing")
    }

    func testYourOwnStepsAreTickedByHand() {
        var list = List.standard
        XCTAssertEqual(list.add("Check temp logs", id: "temps"), .added)
        XCTAssertEqual(list.add("  check TEMP logs ", id: "again"), .duplicate)
        XCTAssertEqual(list.add("   "), .empty)
        XCTAssertEqual(list.add("hold the huddle"), .duplicate, "Already a built-in step")
        list.move(fromOffsets: IndexSet(integer: 4), toOffset: 1)

        let fresh = ShiftStart.items(.init(working: 4, assigned: 4, hasTopThree: true), list: list)
        XCTAssertEqual(fresh.map(\.id), ["team", "temps", "topThree", "huddle", "walk"])
        XCTAssertTrue(fresh[1].isCustom)
        XCTAssertFalse(fresh[1].done, "Your own steps never tick themselves")
        XCTAssertTrue(fresh[1].canTick)
        XCTAssertTrue(fresh[0].auto, "Everyone has an assignment: the app ticked it")
        XCTAssertFalse(fresh[0].canTick)
        XCTAssertTrue(fresh[2].auto)
        XCTAssertFalse(fresh[3].auto, "The huddle is recorded, so it can be unticked")

        XCTAssertEqual(list.add("  Check\n the   baler ", id: "baler"), .added)
        XCTAssertEqual(list.entries.last?.title, "Check the baler", "One line, extra spaces squeezed")
        list.rename("baler", to: String(repeating: "a", count: 80))
        XCTAssertEqual(list.entries.last?.title.count, ShiftStart.maxTitleLength, "Long names are cut to fit a widget")
        list.rename("baler", to: "   ")
        XCTAssertEqual(list.entries.last?.title.count, ShiftStart.maxTitleLength, "Your own step never goes blank")
        list.remove("baler")

        let ticked = ShiftStart.items(.init(ticked: ["temps"]), list: list)
        XCTAssertTrue(ticked[1].done)
        list.remove("temps")
        list.remove("huddle")
        XCTAssertEqual(list.entries.map(\.id), ["team", "topThree", "huddle", "walk"], "Built-in steps are never deleted")
    }

    func testTheListStopsAtEightSteps() {
        var list = List.standard
        for n in 1...4 { XCTAssertEqual(list.add("Step \(n)"), .added) }
        XCTAssertTrue(list.isFull)
        XCTAssertEqual(list.add("One too many"), .full)
        XCTAssertTrue(list.setHidden("walk", true))
        XCTAssertEqual(list.add("Count the registers"), .added, "Hiding a step makes room")
        XCTAssertFalse(list.setHidden("walk", false), "No room to show it again")
        XCTAssertTrue(list.entries.first { $0.id == "walk" }?.hidden ?? false)
        XCTAssertFalse(list.setHidden(list.entries.last!.id, true), "Your own steps are deleted, not hidden")
    }

    func testDayStateTicksBuiltInAndOwnStepsAndReadsOldDays() throws {
        var state = ShiftStart.DayState(day: "2026-11-23")
        state.set("huddle", done: true)
        state.set("temps", done: true)
        XCTAssertEqual(state.marked, [.huddle])
        XCTAssertEqual(state.ticked, ["temps"])
        XCTAssertTrue(state.isMarked("temps"))
        state.set("temps", done: false)
        XCTAssertFalse(state.isMarked("temps"))

        let old = #"{"day":"2026-11-23","marked":["walk"],"hidden":false}"#
        let decoded = try JSONDecoder().decode(ShiftStart.DayState.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.marked, [.walk])
        XCTAssertEqual(decoded.ticked, [], "A day saved before your own steps reads as nothing ticked")
        let round = try JSONDecoder().decode(ShiftStart.DayState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(round, state)
    }

    func testSavedListsAreMadeWholeAndRoundTrip() {
        var list = List.standard
        list.add("Check temp logs", id: "temps")
        list.rename("team", to: "Plan the team")
        list.setHidden("walk", true)
        XCTAssertEqual(List.decode(list.encoded()), list)

        // A broken list: a missing built-in step, a repeated one, a blank step and an unknown step.
        let json = #"{"entries":[{"id":"walk","builtIn":"walk","name":"","hidden":false},"#
            + #"{"id":"walk","builtIn":"walk","name":"Again","hidden":false},"#
            + #"{"id":"x","name":"   "},{"id":"later","builtIn":"someday","name":""},"#
            + #"{"id":"huddle","name":"Not built in"},{"id":"temps","name":"Check temp logs","hidden":true}]}"#
        let fixed = List.decode(json)
        XCTAssertEqual(fixed.entries.map(\.id), ["walk", "own-huddle", "temps", "team", "topThree", "huddle"])
        XCTAssertFalse(fixed.entries.first { $0.id == "temps" }?.hidden ?? true, "Your own steps are never hidden")
    }

    func testSuggestionsFollowYourArea() {
        let fresh = ShiftStart.suggestions(for: UserRole(role: .coach, areas: ["Fresh"]))
        XCTAssertEqual(Array(fresh.prefix(3)), ["Check temp logs", "Check dates and rotate", "Walk the cases and displays"])
        XCTAssertTrue(fresh.contains("Check exits and aisles are clear"), "Then a few for anyone")

        let frontEnd = ShiftStart.suggestions(for: UserRole(role: .teamLead, areas: ["Front End"]))
        XCTAssertEqual(frontEnd.first, "Count the registers")
        XCTAssertEqual(frontEnd.filter { $0 == "Plan breaks and lunches" }.count, 1, "No repeats")

        let produce = ShiftStart.suggestions(for: UserRole(role: .coach, areas: ["Produce"]))
        XCTAssertEqual(produce.first, "Check temp logs", "A department counts as its area")
        let stocking = ShiftStart.suggestions(for: UserRole(role: .coach, areas: ["Stocking", "Seasonal"]))
        XCTAssertEqual(stocking.first, "Check what's on the truck")
        XCTAssertTrue(stocking.contains("Check endcaps and displays"), "Other areas you cover come next")
        XCTAssertEqual(ShiftStart.suggestions(for: UserRole(role: .storeManager)).first, "Meet with your coaches")

        let none = ShiftStart.suggestions(for: nil)
        XCTAssertEqual(none, ShiftStart.generalSuggestions)

        var list = List.standard
        list.add("check temp LOGS")
        XCTAssertFalse(ShiftStart.suggestions(for: UserRole(role: .coach, areas: ["Fresh"]), excluding: list).contains("Check temp logs"),
                       "Steps already on your list aren't suggested")
        XCTAssertLessThanOrEqual(ShiftStart.suggestions(for: UserRole(role: .coach, areas: StoreAreas.all)).count, 6)
        for (_, names) in ShiftStart.areaSuggestions { XCTAssertTrue(names.allSatisfy { $0.count <= 32 }, "\(names)") }
    }

    func testABackupAddsYourStepsWithoutChangingThePhones() {
        var theirs = List.standard
        theirs.add("Check temp logs", id: "temps")
        theirs.add("Count the registers", id: "registers")
        theirs.setHidden("walk", true)
        XCTAssertEqual(List.merged(nil, with: theirs), theirs, "A phone with no list takes the backup's")

        var mine = List.standard
        mine.rename("team", to: "Plan the team")
        mine.add("Count the registers", id: "mine-registers")
        let merged = List.merged(mine, with: theirs)
        XCTAssertEqual(merged.entries.map(\.title),
                       ["Plan the team", "Pick today's top 3", "Hold the huddle", "Walk the floor", "Count the registers", "Check temp logs"])
        XCTAssertFalse(merged.entries.first { $0.id == "walk" }?.hidden ?? true, "The phone's choices win")
        XCTAssertEqual(List.merged(merged, with: theirs), merged, "Restoring twice adds nothing")
    }

    func testProgressAndGlanceForWidgetsAndTheWatch() {
        var list = List.standard
        list.add("Check temp logs", id: "temps")
        let items = ShiftStart.items(.init(hasTopThree: true, marked: [.huddle]), list: list)
        let progress = ShiftStart.progress(items)
        XCTAssertEqual(progress.line, "2 of 5 done · Next: Plan who's on what")
        XCTAssertEqual(progress.next?.id, "team")
        XCTAssertEqual(ShiftStart.progress([]).line, "No steps on your list")
        let all = ShiftStart.items(.init(working: 2, assigned: 2, hasTopThree: true, marked: [.huddle, .walk]))
        XCTAssertEqual(ShiftStart.progress(all).line, "All 4 done")

        XCTAssertEqual(ShiftStart.glance(items, limit: 5).shown.map(\.id), items.map(\.id))
        let three = ShiftStart.glance(items, limit: 3)
        XCTAssertEqual(three.shown.map(\.id), ["team", "walk", "temps"], "Steps still to do come first")
        XCTAssertEqual(three.more, 2)
        let four = ShiftStart.glance(items, limit: 4)
        XCTAssertEqual(four.shown.map(\.id), ["team", "topThree", "walk", "temps"], "Then done ones, in your order")
        XCTAssertEqual(four.more, 1)
    }

    func testTheNextShiftAndWhenTheStepsShow() {
        let today = (start: Fixtures.date(2026, 11, 23, 22), end: Fixtures.date(2026, 11, 24, 7))
        let tomorrow = (start: Fixtures.date(2026, 11, 24, 22), end: Fixtures.date(2026, 11, 25, 7))
        let shown = ShiftStart.showing(today)
        XCTAssertEqual(shown.opens, Fixtures.date(2026, 11, 23, 21))
        XCTAssertEqual(shown.closes, Fixtures.date(2026, 11, 24, 1))
        XCTAssertEqual(ShiftStart.nextShift(after: Fixtures.date(2026, 11, 23, 10), windows: [tomorrow, today])?.start, today.start)
        XCTAssertEqual(ShiftStart.nextShift(after: Fixtures.date(2026, 11, 23, 21, 30), windows: [today, tomorrow])?.start,
                       tomorrow.start, "Once today's steps are showing, the next one is tomorrow's")
        XCTAssertNil(ShiftStart.nextShift(after: Fixtures.date(2026, 11, 26), windows: [today, tomorrow]))
        let short = (start: Fixtures.date(2026, 11, 23, 7), end: Fixtures.date(2026, 11, 23, 9))
        XCTAssertEqual(ShiftStart.showing(short).closes, short.end, "Never past the end of the shift")
    }
}
