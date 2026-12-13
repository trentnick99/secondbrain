import XCTest
@testable import SecondBrainCore

/// Reading a daily schedule screenshot (name on one line, shift time on the next) and planning
/// Stock 1 and CAP 2 in time blocks. All names are fictional.
final class ScheduleScreenshotTests: XCTestCase {
    /// The text reader read the first row's "pm" as "pт" (a Cyrillic letter), so its time was missed and
    /// the top person's name went to the next person's time: the first person was dropped.
    func testATimeReadWithLookAlikeLettersStillCounts() {
        let lines = ["12:55 1", "8= 0/3", "9:04:...", "Stocking Day 2 Schedule", "Today", "Tomorrow", "Tue 12/15",
                     "Wed 12/16", "Thu", "Sunday, Dec 13", "• Dana B Whitfield", "2:00pт –11:00pт >", "Stocking 2 TA",
                     "• Marco D Reyes Jr", "2:00pm - 9:00pm >", "Stocking 2 TA",
                     "• Kim Oduya", "2:00рm - 11:00рm", "Stocking 2 TA"]
        let shifts = ScheduleScreenshot.parse(lines: lines, team: .cap2, jobs: ["Stocking 2 TA"])
        XCTAssertEqual(shifts.map(\.name), ["Dana B Whitfield", "Marco D Reyes Jr", "Kim Oduya"])
        XCTAssertEqual(shifts.map(\.start), [840, 840, 840])
        XCTAssertEqual(shifts.map(\.end), [1380, 1260, 1380])
        XCTAssertEqual(ScheduleScreenshot.latinLookalikes("Dana"), "Dana", "Plain text is left alone")
    }

    func testNameThenTimeOvernightWithAMealAndNoise() {
        let lines = ["Stocking 1", "Wed, Dec 2", "ML", "Maria Lopez", "Stocker", "10:00 PM - 7:00 AM",
                     "Meal 2:00 AM - 3:00 AM", "8.0 hrs", "Jay Patel", "10:00p – 7:00a", "Sam Rivera", "11:00 PM - 8:00 AM",
                     "Total hours 24"]
        let shifts = ScheduleScreenshot.parse(lines: lines, team: .stock1)
        XCTAssertEqual(shifts.map(\.name), ["Maria Lopez", "Jay Patel", "Sam Rivera"])
        XCTAssertEqual(shifts[0].start, 22 * 60)
        XCTAssertEqual(shifts[0].end, 31 * 60, "7:00 AM the next morning")
        XCTAssertEqual(shifts[0].lunchStart, 26 * 60, "2:00 AM meal, the next morning")
        XCTAssertEqual(shifts[0].lunchEnd, 27 * 60)
        XCTAssertEqual(shifts[2].start, 23 * 60)
        XCTAssertTrue(shifts.allSatisfy { $0.note == nil }, "Nothing was guessed")
    }

    /// The store's Schedule screen: a status dot, the name, the shift time in a column to the right
    /// (read between the name and the job title), and the job title. Names are made up.
    func testTheScheduleScreenWithDotsAndJobTitles() {
        let lines = ["9:16", "Stocking Day 1 Schedule", "Today", "Tomorrow", "Fri 12/4", "Sat 12/5", "Wednesday, Dec 2",
                     "o Avery J Stone", "7:00am - 3:00pm", ">", "Stocking 1 TA",
                     "• Blake R Moreno", "7:00am - 4:00pm", "Stocking 1 TA",
                     "e Casey Lin", "Stocking 1 TL", "7:00am - 4:00pm >",
                     "Hasan Ali K Morrow", "7:00am - 4:00pm", "Stocking 1 TA"]
        let shifts = ScheduleScreenshot.parse(lines: lines, team: .stock1)
        XCTAssertEqual(shifts.map(\.name), ["Avery J Stone", "Blake R Moreno", "Casey Lin", "Hasan Ali K Morrow"])
        XCTAssertEqual(shifts[0].start, 7 * 60)
        XCTAssertEqual(shifts[0].end, 15 * 60)
        XCTAssertEqual(shifts[1].end, 16 * 60)
        XCTAssertTrue(shifts.allSatisfy { $0.note == nil })
    }

    /// The store's Roster screen: avatar initials, the name, the job title, the shift time, a Message button.
    func testTheRosterScreenWithInitialsAndButtons() {
        let lines = ["Roster", "Stocking Day 1", "Today's roster (10)", "Weekly schedule", "9 Clocked In", "0 Tardy",
                     "0 Absent", "Search associates by name",
                     "ASH", "Avery S Hart", "STOCKING 1 TA", "7:00am - 4:00pm", "Message",
                     "DQF", "Devon Q Fox", "STOCKING 1 TA", "7:00am -  4:00pm", "Message"]
        let shifts = ScheduleScreenshot.parse(lines: lines, team: .stock1)
        XCTAssertEqual(shifts.map(\.name), ["Avery S Hart", "Devon Q Fox"])
        XCTAssertEqual(shifts.map(\.start), [7 * 60, 7 * 60])
    }

    func testStockOneTimesWithoutAMPMAreDaytime() {
        let shifts = ScheduleScreenshot.parse(lines: ["Avery Stone", "7:00 - 4:00", "Blake Moreno", "5:00 - 2:00"], team: .stock1)
        XCTAssertEqual(shifts.map(\.start), [7 * 60, 5 * 60])
        XCTAssertEqual(shifts.map(\.end), [16 * 60, 14 * 60])
        XCTAssertTrue(shifts.allSatisfy { $0.note?.contains("AM/PM guessed") == true })
    }

    func testPiecesKeepAColumnTimeBetweenTheNameAndTheJobTitle() {
        // Vision boxes, origin at the bottom-left. The time is centered between the two left lines.
        let boxes = [TextBox(text: "Stocking 1 TA", x: 0.12, y: 0.555, width: 0.2, height: 0.02),
                     TextBox(text: "7:00am - 3:00pm", x: 0.62, y: 0.566, width: 0.23, height: 0.02),
                     TextBox(text: "Avery J Stone", x: 0.12, y: 0.578, width: 0.2, height: 0.02),
                     TextBox(text: "2:00p - 11:00p", x: 0.6, y: 0.4005, width: 0.2, height: 0.02),
                     TextBox(text: "Blake Moreno", x: 0.05, y: 0.4, width: 0.2, height: 0.02)]
        XCTAssertEqual(RecognizedText.pieces(from: boxes),
                       ["Avery J Stone", "7:00am - 3:00pm", "Stocking 1 TA", "Blake Moreno", "2:00p - 11:00p"])
        XCTAssertEqual(ScheduleScreenshot.parse(lines: RecognizedText.pieces(from: boxes)).map(\.name), ["Avery J Stone", "Blake Moreno"])
    }

    func testAfternoonTimesWithoutAMPMAreGuessedAndSaySo() {
        let shifts = ScheduleScreenshot.parse(lines: ["CAP 2", "Ava Chen", "2:00 - 11:00", "Leo Brooks", "11:00 - 8:00",
                                                      "Nia Ford", "4:00 - 1:00"], team: .cap2)
        XCTAssertEqual(shifts.map(\.name), ["Ava Chen", "Leo Brooks", "Nia Ford"])
        XCTAssertEqual(shifts[0].start, 14 * 60)
        XCTAssertEqual(shifts[0].end, 23 * 60)
        XCTAssertEqual(shifts[1].start, 11 * 60, "11 starts in the morning")
        XCTAssertEqual(shifts[1].end, 20 * 60)
        XCTAssertEqual(shifts[2].end, 25 * 60, "Past midnight")
        XCTAssertTrue(shifts.allSatisfy { $0.note?.contains("AM/PM guessed") == true })
    }

    func testOtherLayoutsAndFormats() {
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["Maria Lopez 2:00p-11:00p"]).first,
                       ImportedShift(name: "Maria Lopez", start: 14 * 60, end: 23 * 60))
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["LOPEZ, MARIA", "2:00 PM - 11:00 PM"]).first?.name, "Maria Lopez")
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["Ava Chen", "14:00 – 23:00"]).first?.start, 14 * 60)
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["Ava Chen", "2 PM to 11 PM"]).first?.end, 23 * 60)
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["Jay Patel", "10-7am"]).first?.start, 22 * 60, "10 before 7 AM is 10 PM")
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["Jay Patel", "2-11pm"]).first?.start, 14 * 60)
    }

    func testNothingIsMadeUp() {
        XCTAssertTrue(ScheduleScreenshot.parse(lines: ["Today", "Schedule", "Total hours 32", "OFF", "Night Crew"]).isEmpty)
        let noName = ScheduleScreenshot.parse(lines: ["2:00 PM - 11:00 PM"])
        XCTAssertEqual(noName.first?.name, "")
        XCTAssertEqual(noName.first?.note, "Name not found — type it in")
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["Ava Chen", "2:00 PM - 11:00 PM", "Ava Chen", "3:00 PM - 11:00 PM"]).count, 1,
                       "Someone listed twice is added once")
    }

    func testJobTitlesGoWithTheRightPerson() {
        let schedule = ["Stocking Day 1 Schedule", "o Avery J Stone", "7:00am - 3:00pm", ">", "Stocking 1 TA",
                        "e Casey Lin", "Stocking 1 TL", "7:00am - 4:00pm >",
                        "Hasan Ali K Morrow", "7:00am - 4:00pm"]
        let shifts = ScheduleScreenshot.parse(lines: schedule, team: .stock1)
        XCTAssertEqual(shifts.map(\.job), ["Stocking 1 TA", "Stocking 1 TL", nil], "Under the time, or between the name and the time")

        let roster = ["Roster", "ASH", "Avery S Hart", "STOCKING 1 TA", "7:00am - 4:00pm", "Message",
                      "DQF", "Devon Q Fox", "UNLOADER TL", "7:00am -  4:00pm", "Message"]
        let fromRoster = ScheduleScreenshot.parse(lines: roster, team: .stock1)
        XCTAssertEqual(fromRoster.map(\.job), ["Stocking 1 TA", "Unloader TL"], "Capitals are tidied")
        XCTAssertEqual(fromRoster.map(\.name), ["Avery S Hart", "Devon Q Fox"])
        XCTAssertEqual(fromRoster[1].entry.job, "Unloader TL")
    }

    /// The Schedule screen as Vision can read it: someone absent at the top with no time, the time
    /// read on the job title's line or the name's line, and people not scheduled at the bottom.
    /// Names are made up.
    func testAbsentPeopleAndTimesReadBesideTheJobTitle() {
        let lines = ["Stocking Day 1 Schedule", "Today", "Tomorrow", "Fri 12/4", "Wednesday, Dec 2",
                     "e Robin A Vale", "Stocking 1 TA", "Absent >",
                     "• Morgan E Quill", "7:00am - 4:00pm >", "Stocking 1 TA",
                     "• Jordan D Fenn", "Stocking 1 TA 7:00am - 4:00pm >",
                     "• Riley Ash", "Stocking 1 TL 7:00am - 4:00pm",
                     "• Sky Q Moss 7:00am - 3:00pm >", "Stocking 1 TA",
                     "• Quinn Hale", "7:00am - 3:00pm Stocking 1 TL",
                     "o Parker L Dune", "Stocking 1 ta", "Not scheduled >",
                     "o Reese J Bloom", "Stocking 1 ta", "Not scheduled"]
        let shifts = ScheduleScreenshot.parse(lines: lines, team: .stock1)
        XCTAssertEqual(shifts.map(\.name), ["Morgan E Quill", "Jordan D Fenn", "Riley Ash", "Sky Q Moss", "Quinn Hale"],
                       "Someone absent isn't given the next person's time, and no one is missed")
        XCTAssertEqual(shifts.map(\.job), ["Stocking 1 TA", "Stocking 1 TA", "Stocking 1 TL", "Stocking 1 TA", "Stocking 1 TL"])
        XCTAssertEqual(shifts.map(\.end), [16 * 60, 16 * 60, 16 * 60, 15 * 60, 15 * 60])
        XCTAssertTrue(shifts.allSatisfy { $0.note == nil })
    }

    func testYourOwnJobsAreRecognized() {
        let lines = ["Tara Quinn", "2:00 PM - 11:00 PM", "Stocking 2 TA (1-000-0000)", "Ravi Shah", "2:00 PM - 11:00 PM", "Freight Processor"]
        let shifts = ScheduleScreenshot.parse(lines: lines, team: .cap2, jobs: ["Freight processor"])
        XCTAssertEqual(shifts.map(\.job), ["Stocking 2 TA", "Freight processor"], "The code in brackets is dropped; your spelling is kept")
        XCTAssertNil(ScheduleScreenshot.jobTitle("Stocking Day 1 Schedule", jobs: []))
        XCTAssertNil(ScheduleScreenshot.jobTitle("Total 24", jobs: []))
    }
}

final class TeamPlanTests: XCTestCase {
    private let maria = RosterEntry(name: "Maria Lopez", start: 14 * 60, end: 23 * 60, lunchStart: 18 * 60, lunchEnd: 19 * 60)
    private let jay = RosterEntry(name: "Jay Patel", start: 16 * 60, end: 23 * 60)

    private func plan() -> TeamDayPlan {
        var p = TeamDayPlan(day: "2026-12-02", team: .cap2, people: [jay, maria])
        p.blocks = [
            TeamBlock(start: 18 * 60, end: 19 * 60, title: "Freight", assignments: [TeamAssignment(personID: jay.id, area: "Dairy")]),
            TeamBlock(start: 14 * 60, end: 16 * 60, title: "Work freight", assignments: [TeamAssignment(personID: maria.id, area: "Aisles 1–6")])
        ]
        return p
    }

    func testWhoIsOnShiftAndUnassigned() {
        let p = plan()
        let early = p.orderedBlocks[0]
        XCTAssertEqual(early.title, "Work freight", "Blocks are in time order")
        XCTAssertEqual(p.onShift(during: early).map(\.name), ["Maria Lopez"], "Jay starts at 4")
        XCTAssertTrue(p.unassigned(in: early).isEmpty)
        let lunchHour = p.orderedBlocks[1]
        XCTAssertEqual(p.onShift(during: lunchHour).map(\.name), ["Jay Patel"], "Maria is at lunch for the whole block")
        let lunches = TeamBlock(start: 18 * 60, end: 19 * 60, title: "", kind: .lunch)
        XCTAssertEqual(p.onShift(during: lunches).count, 2, "A lunch block lists everyone working then")
        XCTAssertEqual(lunches.displayTitle, "Lunches")
    }

    func testALunchBlockTakesItsPeopleOffTheFloor() {
        var p = plan()
        let lunch = TeamBlock(start: 19 * 60, end: 20 * 60, title: "", kind: .lunch, assignments: [TeamAssignment(personID: jay.id, area: "")])
        let work = TeamBlock(start: 19 * 60, end: 20 * 60, title: "Zone")
        p.blocks += [lunch, work]
        XCTAssertEqual(p.people(in: lunch).map(\.name), ["Jay Patel"], "Only who was picked")
        XCTAssertEqual(p.unassigned(in: work).map(\.name), ["Maria Lopez"], "Jay is at lunch, so he isn't missing an area")
        XCTAssertTrue(p.shareText(dateTitle: "Wed").contains("7:00–8:00 PM · Lunches\n  Jay Patel"))
    }

    func testOvernightTimesAndPlacing() {
        let p = TeamDayPlan(day: "2026-12-02", team: .stock1, people: [RosterEntry(name: "Sam Rivera", start: 22 * 60, end: 31 * 60)])
        XCTAssertEqual(p.placing(clockMinutes: 3 * 60), 27 * 60, "3 AM is the morning after the shift starts")
        XCTAssertEqual(p.placing(clockMinutes: 21 * 60), 21 * 60, "A 9 PM huddle is the same evening")
        XCTAssertEqual(PlanTime.range(22 * 60, 26 * 60), "10:00 PM–2:00 AM")
        XCTAssertEqual(PlanTime.range(14 * 60, 16 * 60), "2:00–4:00 PM")
        XCTAssertEqual(PlanTime.text(27 * 60 + 30), "3:30 AM")
    }

    func testImportUpdatesKnownNamesAndAddsNewOnes() {
        var p = plan()
        let result = p.merge([RosterEntry(name: "maria  lopez", start: 15 * 60, end: 23 * 60),
                              RosterEntry(name: "Nia Ford", start: 14 * 60, end: 22 * 60)])
        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.updated, 1)
        XCTAssertEqual(p.people.first { $0.name == "Maria Lopez" }?.start, 15 * 60)
        XCTAssertEqual(p.people.count, 3)
    }

    func testCopyingBlocksKeepsAreasForPeopleWorkingToday() {
        let yesterday = plan()
        let ava = RosterEntry(name: "Ava Chen", start: 14 * 60, end: 23 * 60)
        let today = TeamDayPlan(day: "2026-12-03", team: .cap2,
                                people: [RosterEntry(name: "Maria Lopez", start: 14 * 60, end: 23 * 60), ava])
        let copied = today.withBlocks(from: yesterday)
        XCTAssertEqual(copied.blocks.count, 2)
        let first = copied.orderedBlocks[0]
        XCTAssertEqual(copied.area(for: copied.people[0].id, in: first), "Aisles 1–6", "Maria keeps her area")
        XCTAssertEqual(copied.unassigned(in: first).map(\.name), ["Ava Chen"], "Ava is new today")
        XCTAssertTrue(copied.orderedBlocks[1].assignments.isEmpty, "Jay isn't working today")
    }

    func testRemovingSomeoneClearsTheirAreas() {
        var p = plan()
        p.remove(personID: jay.id)
        XCTAssertEqual(p.people.count, 1)
        XCTAssertTrue(p.blocks.allSatisfy { $0.assignments.allSatisfy { $0.personID != self.jay.id } })
    }

    func testShareText() {
        let text = plan().shareText(dateTitle: "Wed, Dec 2")
        XCTAssertTrue(text.hasPrefix("CAP 2 · Wed, Dec 2"))
        XCTAssertTrue(text.contains("• Maria Lopez 2:00–11:00 PM (lunch 6:00–7:00 pm)"))
        XCTAssertTrue(text.contains("2:00–4:00 PM · Work freight\n  Maria Lopez: Aisles 1–6"))
        XCTAssertTrue(text.contains("6:00–7:00 PM · Freight\n  Jay Patel: Dairy"))
    }

    func testAnAssignmentCoversWorkBlocksWithoutAnArea() {
        var p = plan()
        let index = p.people.firstIndex { $0.id == jay.id }!
        p.people[index].assignment = "THROW TRUCK/BREAKDOWN/ PULL"
        let freight = p.orderedBlocks.last!
        let huddle = TeamBlock(start: 16 * 60, end: 16 * 60 + 15, title: "Huddle", kind: .huddle)
        let late = TeamBlock(start: 20 * 60, end: 21 * 60, title: "Zone")
        p.blocks += [huddle, late]

        XCTAssertEqual(p.person(jay.id)?.assignmentText, "THROW TRUCK / BREAKDOWN / PULL")
        XCTAssertEqual(p.area(for: jay.id, in: freight), "Dairy", "A block's own area comes first")
        XCTAssertNil(p.dayAssignment(for: jay.id, in: freight))
        XCTAssertEqual(p.dayAssignment(for: jay.id, in: late), "THROW TRUCK / BREAKDOWN / PULL")
        XCTAssertEqual(p.unassigned(in: late).map(\.name), ["Maria Lopez"], "Jay's assignment covers him")
        XCTAssertNil(p.dayAssignment(for: jay.id, in: huddle), "Huddles don't use the day's assignment")
        XCTAssertTrue(p.shareText(dateTitle: "Wed").contains("• Jay Patel 4:00–11:00 PM — THROW TRUCK / BREAKDOWN / PULL"))
        XCTAssertTrue(p.shareText(dateTitle: "Wed").contains("8:00–9:00 PM · Zone\n  Jay Patel: THROW TRUCK / BREAKDOWN / PULL"))
    }

    func testAssignmentPiecesToggleAndSuggest() {
        XCTAssertEqual(RosterEntry.toggling("Pull", in: "Throw truck / Breakdown"), "Throw truck / Breakdown / Pull")
        XCTAssertEqual(RosterEntry.toggling("breakdown", in: "Throw truck / Breakdown / Pull"), "Throw truck / Pull")
        XCTAssertEqual(RosterEntry.toggling("Pull", in: ""), "Pull")
        XCTAssertTrue(RosterEntry.contains("PULL", in: "GM/BREAKDOWN/PULL"))
        XCTAssertNil(RosterEntry(name: "A", start: 0, end: 60, assignment: " / ").assignmentText)

        var p = plan()
        p.people[0].assignment = "GM/BREAKDOWN/PULL"
        p.people[1].assignment = "Process / Pull / Cleanup"
        let suggestions = TeamDayPlan.assignmentSuggestions(from: [p], limit: 8)
        XCTAssertEqual(suggestions.first, "Pull", "The most used piece comes first")
        XCTAssertTrue(suggestions.contains("Breakdown"), "Typed in capitals, offered in a tidy form")
        XCTAssertTrue(suggestions.contains("GM"), "Short pieces like GM stay as typed")
        XCTAssertTrue(suggestions.contains("Throw truck"), "Common ones fill the rest")
        XCTAssertEqual(suggestions.count, 8)
        XCTAssertEqual(Set(suggestions.map { $0.lowercased() }).count, suggestions.count, "No repeats")
    }

    func testCalledOffPeopleLeaveTheBlocksButKeepTheirAreas() {
        var p = plan()
        let index = p.people.firstIndex { $0.id == jay.id }!
        p.people[index].calledOff = true
        let freight = p.orderedBlocks.last!
        XCTAssertEqual(p.working.map(\.name), ["Maria Lopez"])
        XCTAssertEqual(p.calledOffPeople.map(\.name), ["Jay Patel"])
        XCTAssertEqual(p.orderedPeople.last?.name, "Jay Patel", "Called off goes to the bottom")
        XCTAssertTrue(p.onShift(during: freight).isEmpty)
        XCTAssertTrue(p.unassigned(in: freight).isEmpty, "Not counted as missing an area")
        XCTAssertEqual(p.area(for: jay.id, in: freight), "Dairy", "The area is kept in case they come in after all")
        let text = p.shareText(dateTitle: "Wed")
        XCTAssertTrue(text.contains("Called off: Jay Patel"))
        XCTAssertFalse(text.contains("• Jay Patel"))
        XCTAssertFalse(text.contains("Jay Patel: Dairy"))

        p.people[index].calledOff = false
        XCTAssertEqual(p.onShift(during: freight).map(\.name), ["Jay Patel"], "Turning it off brings them back")
    }

    func testImportMatchesANameWithAMiddleInitial() {
        var p = plan()
        p.people[1].assignment = "Pull"
        let result = p.merge([RosterEntry(name: "MARIA J. LOPEZ", start: 16 * 60, end: 23 * 60)])
        XCTAssertEqual(result.added, 0, "The Roster screen's Maria J. Lopez is the Maria Lopez already on the day")
        XCTAssertEqual(result.updated, 1)
        XCTAssertEqual(p.people.count, 2)
        XCTAssertEqual(p.people.first { $0.name == "Maria Lopez" }?.start, 16 * 60)
        XCTAssertEqual(p.people.first { $0.name == "Maria Lopez" }?.assignment, "Pull", "Her assignment stays")
    }

    func testImportKeepsAssignmentsAndCallOffs() {
        var p = plan()
        p.people[0].assignment = "Pull"
        p.people[0].calledOff = true
        let name = p.people[0].name
        p.merge([RosterEntry(name: name.uppercased(), start: 15 * 60, end: 23 * 60)])
        XCTAssertEqual(p.people[0].start, 15 * 60)
        XCTAssertEqual(p.people[0].assignment, "Pull")
        XCTAssertTrue(p.people[0].calledOff)
    }

    func testPlansSavedBeforeAssignmentsStillOpen() throws {
        let old = #"{"day":"2026-12-01","team":"cap2","people":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Sam Reed","start":840,"end":1380}],"blocks":[]}"#
        let decoded = try JSONDecoder().decode(TeamDayPlan.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.people.first?.assignment, "")
        XCTAssertEqual(decoded.people.first?.calledOff, false)
        XCTAssertEqual(decoded.people.first?.job, "")
        var changed = decoded
        changed.people[0].job = "Stocking 2 TA"
        changed.people[0].assignment = "Zone"
        changed.people[0].calledOff = true
        let again = try JSONDecoder().decode(TeamDayPlan.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(again, changed)
    }

    func testKeyTasksByJob() {
        var lists = [JobKeyTasks(job: "Stocking 2 TA", tasks: ["Throw truck", "Breakdown"])]
        XCTAssertEqual(JobKeyTasks.list(for: "STOCKING 2  TA (1-000-0000)", in: lists)?.tasks, ["Throw truck", "Breakdown"])
        XCTAssertNil(JobKeyTasks.list(for: "", in: lists))
        XCTAssertNil(JobKeyTasks.list(for: "Stocking 1 TA", in: lists))

        XCTAssertEqual(JobKeyTasks.adding(" Pull ", to: lists[0].tasks), ["Throw truck", "Breakdown", "Pull"])
        XCTAssertEqual(JobKeyTasks.adding("breakdown", to: lists[0].tasks), ["Throw truck", "Breakdown"], "No repeats")
        XCTAssertEqual(JobKeyTasks.adding("  ", to: []), [])
        XCTAssertEqual(JobKeyTasks.adding("Bins/Totes", to: []), ["Bins-Totes"], "A slash would split the assignment")

        let added = JobKeyTasks.addingJob("Unloader", to: lists)
        XCTAssertEqual(added.lists.count, 2)
        let again = JobKeyTasks.addingJob("stocking 2 ta", to: added.lists)
        XCTAssertEqual(again.lists.count, 2, "Same job, no second list")
        XCTAssertEqual(again.id, lists[0].id)
        lists = added.lists

        var plan = plan()
        plan.people[0].job = "Stocking 2 TA"
        plan.people[1].job = "Freight Processor"
        XCTAssertEqual(JobKeyTasks.jobsWithoutLists(in: [plan], lists: lists), ["Freight Processor"])

        let theirs = [JobKeyTasks(job: "STOCKING 2 TA", tasks: ["Other"]), JobKeyTasks(job: "Zoner", tasks: ["Zone"])]
        let merged = JobKeyTasks.merged(lists, with: theirs)
        XCTAssertEqual(merged.map(\.job), ["Stocking 2 TA", "Unloader", "Zoner"])
        XCTAssertEqual(merged[0].tasks, ["Throw truck", "Breakdown"], "The phone's list wins")
    }

    func testImportFillsAnEmptyJobButKeepsYours() {
        var p = plan()
        p.people[0].job = "Stocking 2 TL"
        let first = p.people[0].name, second = p.people[1].name
        p.merge([RosterEntry(name: first, start: 14 * 60, end: 23 * 60, job: "Stocking 2 TA"),
                 RosterEntry(name: second, start: 14 * 60, end: 23 * 60, job: "Stocking 2 TA")])
        XCTAssertEqual(p.people[0].job, "Stocking 2 TL", "Yours is kept")
        XCTAssertEqual(p.people[1].job, "Stocking 2 TA", "An empty one is filled")
    }

    func testImportedPeopleForTheAssociatesList() {
        let existingID = UUID(), filledID = UUID()
        let existing = [AssociateMatch.Existing(id: existingID, name: "Avery Stone", role: ""),
                        AssociateMatch.Existing(id: filledID, name: "Blake Moreno", role: "Team lead")]
        let entries = [RosterEntry(name: "Avery J. Stone", start: 420, end: 960, job: "Stocking 1 TA"),
                       RosterEntry(name: "BLAKE R MORENO", start: 420, end: 960, job: "Stocking 1 TA"),
                       RosterEntry(name: "Casey Lin", start: 420, end: 960, job: "Stocking 1 TL"),
                       RosterEntry(name: "casey lin", start: 420, end: 960),
                       RosterEntry(name: "Devon W.", start: 420, end: 960)]
        let plan = AssociateMatch.plan(entries, existing: existing)
        XCTAssertEqual(plan.add, [AssociateMatch.NewAssociate(name: "Casey Lin", role: "Stocking 1 TL", department: "Stocking"),
                                  AssociateMatch.NewAssociate(name: "Devon W.", role: "")], "New names once each, job as the role")
        XCTAssertEqual(plan.fillRole, [existingID: "Stocking 1 TA"], "An empty role is filled; one you set is kept")
        XCTAssertEqual(plan.alreadyThere, 2, "A middle initial or capitals don't make a second person")
        XCTAssertEqual(AssociateMatch.key("Devon W."), "devon w", "A first name and initial stays as it is")
    }

    func testAreaComesFromTheTitleOrTheTeam() {
        let existing = [AssociateMatch.Existing(id: UUID(), name: "Robin Vale", role: "", department: ""),
                        AssociateMatch.Existing(id: UUID(), name: "Sky Moss", role: "Cashier", department: "Front End")]
        let plan = AssociateMatch.plan(people: [(name: "Robin A Vale", job: "Produce TA"), (name: "Sky Moss", job: "Bakery TL"),
                                                (name: "Quinn Hale", job: nil), (name: "Parker Dune", job: "Electronics TA")],
                                       existing: existing, area: "Fresh")
        XCTAssertEqual(plan.fillRole.values.sorted(), ["Produce TA"], "A role you set is kept")
        XCTAssertEqual(plan.fillDepartment.values.sorted(), ["Fresh"], "An empty area is filled")
        XCTAssertEqual(plan.add.map(\.department), ["Fresh", StoreAreas.generalMerchandise],
                       "No title: the area imported for; a title that says: its own area")
    }
}

/// The text reader sometimes reads a letter in a name as a look-alike digit (a "B" initial as "8").
final class ScreenshotNameRepairTests: XCTestCase {
    func testAMiddleInitialReadAsADigitIsStillAName() {
        // The first person under the date heading had "B" read as "8" and came through with no name.
        let lines = ["Stocking Day 2 Schedule", "Today", "Tomorrow", "Mon 12/14", "Tue 12/15", "Wed",
                     "Sunday, Dec 13",
                     "Dana 8 Whitfield", "2:00pm - 11:00pm", "Stocking 2 TA",
                     "Marcus D Lee Jr", "2:00pm - 9:00pm", "Stocking 2 TA",
                     "Priya Sha5h", "2:00pm - 11:00pm", "Stocking 2 TA",
                     "Luis Ortega", "Not scheduled", "Replen ta 1"]
        let shifts = ScheduleScreenshot.parse(lines: lines, team: .cap2)
        XCTAssertEqual(shifts.map(\.name), ["Dana B Whitfield", "Marcus D Lee Jr", "Priya Shash"])
        XCTAssertTrue(shifts.allSatisfy { $0.note == nil }, "Nobody is left without a name")
        XCTAssertEqual(shifts.first?.job, "Stocking 2 TA")
    }

    func testNumbersThatArentNamesStayOut() {
        XCTAssertNil(ScheduleScreenshot.nameLine("Mon 12/14"))
        XCTAssertNil(ScheduleScreenshot.nameLine("Aisle 5"), "One word with a number isn't a name")
        XCTAssertNil(ScheduleScreenshot.nameLine("Sunday, Dec 13"))
        XCTAssertNil(ScheduleScreenshot.nameLine("Team 2 Lead 4"))
        XCTAssertNil(ScheduleScreenshot.nameLine("8:58"))
        XCTAssertEqual(ScheduleScreenshot.nameLine("Dana 8 Whitfield"), "Dana B Whitfield")
        XCTAssertEqual(ScheduleScreenshot.nameLine("Keisha J0nes"), "Keisha Jones")
        XCTAssertEqual(ScheduleScreenshot.nameLine("Dana B Whitfield"), "Dana B Whitfield", "A real name is untouched")
    }

    func testRosterImportRepairsTheSameWay() {
        let people = ScheduleScreenshot.people(lines: ["Dana 8 Whitfield", "Stocking 2 TA"], jobs: [])
        XCTAssertEqual(people.map(\.name), ["Dana B Whitfield"])
    }
}
