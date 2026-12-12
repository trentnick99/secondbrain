import XCTest
@testable import SecondBrainCore

/// Share your setup: the file format, what goes in it (and what never does), and adding another
/// coach's setup without duplicates.
final class SetupPackageTests: XCTestCase {
    private var calendar: Calendar { Fixtures.calendar }

    private var stock1: PlannerTeam { PlannerTeam(id: "stock1", name: "Stock 1", note: "Stocking Day 1", hours: .day, area: "Stocking") }
    private var cap2: PlannerTeam { PlannerTeam(id: "cap2", name: "CAP 2", note: "Also called Stock 2", hours: .evening, area: "Stocking") }

    private func samplePackage() -> SetupPackage {
        let template = DayTemplate(name: "Truck day", team: "cap2",
                                   blocks: [DayTemplate.Block(start: 14 * 60, end: 18 * 60, title: "Freight", kind: .work)],
                                   jobs: [DayTemplate.JobAssignments(job: "Stocking 2 TA", assignments: ["Throw truck", "Zone"])])
        let routine = SetupPackage.Routine(title: "Review safety observations", rule: .weekdaysOnly, timeMinutes: 8 * 60,
                                           category: .safety, priority: .high)
        let temps = StandardList(title: "Ice cream", kind: .temperatures,
                                 items: [StandardItem(name: "Ice cream", value: "-10°F or colder"), StandardItem(name: " ")])
        return SetupPackage.make(
            teams: [stock1, cap2],
            jobs: [JobKeyTasks(job: "Stocking 2 TA", tasks: ["Throw truck", "Breakdown", "Zone"], everyDay: ["Zone"])],
            templates: [template], routines: [routine], standards: [temps],
            processSteps: ["freezer-door": "Call maintenance, then log it", "not-a-process": "Skip me", "spill": "  "],
            areas: ["Stocking"], now: Fixtures.now)
    }

    // MARK: The file

    func testTheFileRoundTripsWithAFormatNameAndVersion() throws {
        let package = samplePackage()
        let data = try package.encoded()
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(json.contains("\"format\" : \"coach-spark-setup\""))
        XCTAssertTrue(json.contains("\"version\" : 1"))
        let read = try SetupPackage.read(data)
        XCTAssertEqual(read, package)
        XCTAssertEqual(read.templates.first?.team, "CAP 2", "A template's team is written by name, not an internal id")
        XCTAssertEqual(read.jobs.first?.everyDay, ["Zone"])
        XCTAssertEqual(read.standards.first?.lines.count, 1, "Blank lines are left out")
        XCTAssertEqual(read.processSteps.map(\.process), CoachGuides.all.contains { $0.id == "freezer-door" } ? ["freezer-door"] : [],
                       "Unknown processes and empty steps are left out")
        XCTAssertTrue(SetupPackage.looksLikeSetup(data))
        XCTAssertEqual(SetupPackage.fileName, "Coach Spark setup.coachsetup", "Its own extension, so tapping it opens Coach Spark")
    }

    func testABackupOrOtherFileIsToldApart() {
        let backup = Data(#"{"formatVersion": 2, "tasks": [], "notes": []}"#.utf8)
        XCTAssertThrowsError(try SetupPackage.read(backup)) { XCTAssertEqual($0 as? SetupPackage.ReadError, .isBackup) }
        XCTAssertFalse(SetupPackage.looksLikeSetup(backup))
        XCTAssertThrowsError(try SetupPackage.read(Data(#"{"hello": 1}"#.utf8))) { XCTAssertEqual($0 as? SetupPackage.ReadError, .notASetup) }
        XCTAssertThrowsError(try SetupPackage.read(Data("not json".utf8))) { XCTAssertEqual($0 as? SetupPackage.ReadError, .unreadable) }
        XCTAssertTrue(SetupPackage.ReadError.isBackup.message.contains("Restore from backup"))
    }

    func testANewerFileSkipsWhatItCantReadInsteadOfFailing() throws {
        let json = """
        {"format": "coach-spark-setup", "version": 3, "createdAt": "2026-11-23T16:00:00Z",
         "teams": [{"name": "Produce", "note": "", "hours": "day", "area": "Fresh"},
                   {"name": "Robots", "note": "", "hours": "always", "area": "Fresh"}],
         "jobs": [{"job": "Produce TA", "tasks": ["Cull", "Rotate"], "everyDay": ["Cull"]}],
         "somethingNew": {"x": 1}}
        """
        let package = try SetupPackage.read(Data(json.utf8))
        XCTAssertTrue(package.isNewer)
        XCTAssertEqual(package.teams.map(\.name), ["Produce"], "A team with hours this version doesn't know is skipped")
        XCTAssertEqual(package.jobs.first?.tasks, ["Cull", "Rotate"])
        XCTAssertTrue(package.routines.isEmpty && package.templates.isEmpty)
    }

    func testNothingPersonalGoesInAndNamesAreFlagged() throws {
        let routines = [
            SetupPackage.Routine(title: "Talk with dana about her goals", rule: .weekly(on: [2])),
            SetupPackage.Routine(title: "Zone the steel", rule: .daily),
            SetupPackage.Routine(title: "Follow up", rule: .daily, kind: .followUp)
        ]
        let package = SetupPackage.make(teams: [], jobs: [JobKeyTasks(job: "Unloader TA", tasks: ["Unload with Marcus Lee"])],
                                        templates: [], routines: routines, standards: [], processSteps: [:], now: Fixtures.now)
        XCTAssertEqual(package.routines.map(\.title), ["Talk with dana about her goals", "Zone the steel"],
                       "Follow-ups are never in a setup")
        let json = String(decoding: try package.encoded(), as: UTF8.self)
        for field in ["associate", "notes", "calledOff", "people", "details", "history", "assignment\""] {
            XCTAssertFalse(json.contains(field), "\(field) isn't part of the format")
        }
        let flagged = package.mentions(of: ["Dana Wells", "Marcus Lee", "Al", "Z"], calendar: calendar)
        XCTAssertEqual(flagged["routines-0"], "Dana Wells", "A first name in any capitals counts")
        XCTAssertEqual(flagged["jobs-0"], "Marcus Lee")
        XCTAssertNil(flagged["routines-1"], "Zone the steel names no one (a one-letter name is ignored)")
    }

    func testAPossessiveNameIsStillFlagged() {
        let routines = [SetupPackage.Routine(title: "Check Marcus's zone", rule: .daily),
                        SetupPackage.Routine(title: "Walk Priya\u{2019}s aisles", rule: .daily),
                        SetupPackage.Routine(title: "Check the steel", rule: .daily)]
        let package = SetupPackage.make(teams: [], jobs: [], templates: [], routines: routines, standards: [],
                                        processSteps: [:], now: Fixtures.now)
        let flagged = package.mentions(of: ["Marcus Lee", "Priya Shah"], calendar: calendar)
        XCTAssertEqual(flagged["routines-0"], "Marcus Lee", "A straight apostrophe possessive")
        XCTAssertEqual(flagged["routines-1"], "Priya Shah", "A curly apostrophe possessive")
        XCTAssertNil(flagged["routines-2"])
    }

    func testRulesThatDependOnTheirStartDayAreWrittenOut() {
        let monday = Fixtures.date(2026, 11, 23)
        let weekly = SetupPackage.Routine(title: " Truck plan ", rule: RecurrenceRule(frequency: .weekly), anchor: monday,
                                          timeMinutes: nil, kind: .task, category: .freight, priority: .normal,
                                          department: "", calendar: calendar)
        XCTAssertEqual(weekly.rule.weekdays, [2], "Every week becomes every Monday")
        XCTAssertEqual(weekly.title, "Truck plan")
        let monthly = SetupPackage.Routine(title: "Numbers", rule: .monthly(day: nil), anchor: monday, timeMinutes: 9 * 60,
                                           kind: .task, category: .admin, priority: .normal, department: "", calendar: calendar)
        XCTAssertEqual(monthly.rule.dayOfMonth, 23)
    }

    func testEntriesListEverythingAndKeepingPicksSome() {
        let package = samplePackage()
        let entries = package.entries(calendar: calendar)
        XCTAssertEqual(entries.map(\.title).prefix(5), ["Stock 1", "CAP 2", "Stocking 2 TA", "Truck day", "Review safety observations"])
        XCTAssertEqual(entries.first?.detail, "Days · Stocking")
        XCTAssertEqual(entries[2].detail, "3 key tasks · 1 every day")
        XCTAssertEqual(entries[3].detail, "CAP 2 · 1 time block · 2 assignments")
        XCTAssertTrue(entries[4].detail.hasPrefix("Every weekday at 8"), entries[4].detail)
        XCTAssertTrue(entries[4].detail.hasSuffix("· Safety"))
        let some = package.keeping(["teams-1", "routines-0"])
        XCTAssertEqual(some.teams.map(\.name), ["CAP 2"])
        XCTAssertEqual(some.routines.count, 1)
        XCTAssertTrue(some.jobs.isEmpty && some.templates.isEmpty && some.standards.isEmpty)
    }

    // MARK: Adding one

    func testPreviewShowsWhatsNewAndWhatsAlreadyHere() {
        let package = samplePackage()
        let current = SetupMerge.Current(
            teams: [PlannerTeam(id: "stock1", name: "stock  1")],
            jobs: [JobKeyTasks(job: "STOCKING 2 TA (1-695)", tasks: ["Throw truck", "zone"])],
            templates: [DayTemplate(name: "truck day", team: "cap2", blocks: [], jobs: [])],
            routineTitles: ["review safety observations"],
            standards: [], processSteps: [:])
        let rows = SetupMerge.preview(package, current: current, calendar: calendar)
        let status = Dictionary(uniqueKeysWithValues: rows.map { ($0.entry.title, $0.status) })
        XCTAssertEqual(status["Stock 1"], .alreadyHere, "Capitals and spaces don't matter")
        XCTAssertEqual(status["CAP 2"], .new)
        XCTAssertEqual(status["Stocking 2 TA"], .addsTasks(["Breakdown"]), "Only the missing key task is added to a job you have")
        XCTAssertEqual(status["Truck day"], .alreadyHere, "Same name for the same team")
        XCTAssertEqual(status["Review safety observations"], .alreadyHere)
        XCTAssertEqual(status["Ice cream"], .new)
        XCTAssertEqual(rows.first { $0.entry.title == "Stocking 2 TA" }?.note, "You have this job. Adds Breakdown")
        XCTAssertFalse(rows.first { $0.entry.title == "Stock 1" }!.canAdd)
    }

    func testAddingMergesWithoutDuplicatesAndKeepsWhatsHere() {
        let package = samplePackage()
        let mine = JobKeyTasks(job: "Stocking 2 TA", tasks: ["Throw truck"], everyDay: [])
        let current = SetupMerge.Current(teams: [stock1], jobs: [mine], templates: [], routineTitles: [], standards: [],
                                         processSteps: ["freezer-door": "My own steps"])
        let all = Set(package.entries(calendar: calendar).map(\.id))
        var ids = ["t-new1", "stock1", "t-new2"].makeIterator()
        let result = SetupMerge.apply(package, selected: all, current: current, calendar: calendar,
                                      makeTeamID: { ids.next() ?? "t-x" })

        XCTAssertEqual(result.teams?.map(\.name), ["Stock 1", "CAP 2"], "Stock 1 isn't added twice")
        XCTAssertEqual(result.teams?.last?.id, "t-new1")
        XCTAssertEqual(result.jobs?.count, 1)
        XCTAssertEqual(result.jobs?.first?.id, mine.id, "Your job stays yours")
        XCTAssertEqual(result.jobs?.first?.tasks, ["Throw truck", "Breakdown", "Zone"])
        XCTAssertEqual(result.jobs?.first?.everyDay, ["Zone"], "An every-day task that's added stays every day")
        XCTAssertEqual(result.tasksAddedToJobs, 2)
        XCTAssertEqual(result.templates?.first?.team, "t-new1", "The template finds CAP 2 by name")
        XCTAssertEqual(result.routines.map(\.title), ["Review safety observations"])
        XCTAssertEqual(result.standards?.first?.items.count, 1)
        XCTAssertNil(result.processSteps, "Steps you wrote are never replaced")
        XCTAssertEqual(result.summary, "Added 1 team, 1 template, 1 repeating task and 1 Standards list. 2 key tasks added to jobs you had.")
    }

    func testOnlyTickedThingsAreAddedAndATemplateWithoutItsTeamIsForAnyTeam() {
        let package = samplePackage()
        let result = SetupMerge.apply(package, selected: ["templates-0", "jobs-0"], current: SetupMerge.Current(),
                                      calendar: calendar)
        XCTAssertNil(result.teams, "No team was ticked")
        XCTAssertEqual(result.jobs?.first?.job, "Stocking 2 TA")
        XCTAssertEqual(result.jobs?.first?.everyDay, ["Zone"])
        XCTAssertNil(result.templates?.first?.team, "CAP 2 isn't on this phone, so the template is for any team")
        XCTAssertTrue(result.routines.isEmpty)
        XCTAssertEqual(result.summary, "Added 1 job and 1 template.")

        let again = SetupMerge.apply(package, selected: ["templates-0"], current: SetupMerge.Current(templates: result.templates ?? []),
                                     calendar: calendar)
        XCTAssertTrue(again.isEmpty)
        XCTAssertEqual(again.summary, "Nothing new to add. You already have all of it.")
    }

    func testATemplateWithTheSameNameForAnotherTeamIsNew() {
        let package = samplePackage()   // "Truck day" for CAP 2
        let stockTruckDay = DayTemplate(name: "Truck day", team: "stock1", blocks: [], jobs: [])
        let current = SetupMerge.Current(teams: [stock1, cap2], templates: [stockTruckDay])
        let row = SetupMerge.preview(package, current: current, calendar: calendar).first { $0.entry.part == .templates }
        XCTAssertEqual(row?.status, .new, "Stock 1's truck day is a different template")
        let anyTeam = SetupMerge.Current(templates: [DayTemplate(name: "Truck Day", team: nil, blocks: [], jobs: [])])
        XCTAssertEqual(SetupMerge.preview(package, current: anyTeam, calendar: calendar).first { $0.entry.part == .templates }?.status,
                       .alreadyHere, "A truck day for any team covers it")
    }

    func testARepeatInsideTheSameFileIsAddedOnce() {
        let package = SetupPackage(teams: [SetupPackage.Team(name: "Deli"), SetupPackage.Team(name: "deli ")])
        let rows = SetupMerge.preview(package, current: SetupMerge.Current(), calendar: calendar)
        XCTAssertEqual(rows.map(\.status), [.new, .alreadyHere])
        let result = SetupMerge.apply(package, selected: ["teams-0", "teams-1"], current: SetupMerge.Current(), calendar: calendar)
        XCTAssertEqual(result.teams?.count, 1)
    }
}
