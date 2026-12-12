import SwiftData
import XCTest
@testable import SecondBrain
import SecondBrainCore

/// Share your setup (built from the stores, added back into them), a setup file picked by mistake
/// in Restore, and the Shortcuts actions for tasks.
@MainActor
final class PlatformTests: XCTestCase {
    var container: ModelContainer!
    var context: ModelContext!

    override func setUp() async throws {
        container = PersistenceController.makeInMemory()
        context = ModelContext(container)
        DataChange.handlers = []
    }

    override func tearDown() async throws {
        context = nil
        container = nil
    }

    private func defaults() throws -> UserDefaults {
        let name = "PlatformTests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        store.removePersistentDomain(forName: name)
        return store
    }

    /// A stocking coach's setup: two teams, a job, a template, Standards and store steps, plus
    /// people and a day plan that must never leave the phone.
    private func fillSource(_ store: UserDefaults, in context: ModelContext) {
        PlannerTeamsStore.save([PlannerTeam(id: "stock1", name: "Stock 1", hours: .day, area: "Stocking"),
                                PlannerTeam(id: "t-truck", name: "Truck crew", hours: .evening, area: "Stocking")], defaults: store)
        JobKeyTasksStore.save([JobKeyTasks(job: "Unloader TA", tasks: ["Unload", "Sort", "Zone"], everyDay: ["Unload"])], defaults: store)
        DayTemplatesStore.save([DayTemplate(name: "Truck day", team: "t-truck",
                                            blocks: [DayTemplate.Block(start: 14 * 60, end: 18 * 60, title: "Freight", kind: .work)],
                                            jobs: [DayTemplate.JobAssignments(job: "Unloader TA", assignments: ["Unload"])])],
                               defaults: store)
        store.set(JSONStorage.encode([StandardList(title: "Ice cream", kind: .temperatures,
                                                   items: [StandardItem(name: "Ice cream", value: "-10°F or colder")])]),
                  forKey: SettingsKey.standardLists)
        store.set(JSONStorage.encode(["freezer-door": "Call maintenance, then log it"]), forKey: SettingsKey.askStoreSteps)
        TeamPlanStore.save(TeamDayPlan(day: TeamDayPlan.dayKey(Date(), calendar: .current), team: PlanTeam(rawValue: "stock1"),
                                       people: [RosterEntry(name: "Rosa Diaz", start: 7 * 60, end: 16 * 60, assignment: "Unload")]),
                           defaults: store)

        let dana = Associate(name: "Dana Wells")
        context.insert(dana)
        RecurrenceService.createSeries(title: "Walk the backroom", details: "Bring the scanner", rule: .weekdaysOnly, anchor: Date(),
                                       timeMinutes: 8 * 60, kind: .task, category: .freight, priority: .high, quadrant: nil,
                                       associate: nil, department: "", in: context)
        RecurrenceService.createSeries(title: "One-on-one", details: "", rule: .weekly(on: [3]), anchor: Date(), timeMinutes: nil,
                                       kind: .task, category: .people, priority: .normal, quadrant: nil, associate: dana,
                                       department: "", in: context)
        RecurrenceService.createSeries(title: "Ask Rosa about training", details: "", rule: .daily, anchor: Date(), timeMinutes: nil,
                                       kind: .task, category: .people, priority: .normal, quadrant: nil, associate: nil,
                                       department: "", in: context)
        let stopped = RecurrenceService.createSeries(title: "Old routine", details: "", rule: .daily, anchor: Date(), timeMinutes: nil,
                                                     kind: .task, category: .general, priority: .normal, quadrant: nil,
                                                     associate: nil, department: "", in: context)
        RecurrenceService.discontinue(stopped, in: context)
    }

    func testTheSetupFileHasTheSetupAndNothingPersonal() throws {
        let store = try defaults()
        fillSource(store, in: context)
        let package = SetupSharing.makePackage(in: context, defaults: store)

        XCTAssertEqual(package.teams.map(\.name), ["Stock 1", "Truck crew"])
        XCTAssertEqual(package.jobs.first?.everyDay, ["Unload"])
        XCTAssertEqual(package.templates.first?.team, "Truck crew")
        XCTAssertEqual(Set(package.routines.map(\.title)), ["Walk the backroom", "Ask Rosa about training"],
                       "A routine linked to a person, and a stopped one, stay off the file")
        XCTAssertEqual(package.standards.first?.lines.first?.value, "-10°F or colder")
        XCTAssertEqual(package.processSteps.first?.process, "freezer-door")

        let json = String(decoding: try package.encoded(), as: UTF8.self)
        XCTAssertFalse(json.contains("Dana"), "Associates are never in a setup")
        XCTAssertFalse(json.contains("Rosa Diaz"), "Who's working on a day is never in a setup")
        XCTAssertFalse(json.contains("Bring the scanner"), "Task details aren't shared")

        let names = SetupSharing.peopleNames(in: context, defaults: store)
        XCTAssertEqual(names, ["Dana Wells", "Rosa Diaz"])
        let flagged = package.mentions(of: names)
        let rosa = package.entries().first { $0.title == "Ask Rosa about training" }
        XCTAssertEqual(flagged[try XCTUnwrap(rosa).id], "Rosa Diaz", "A routine naming someone starts unticked")
        XCTAssertEqual(flagged.count, 1)

        let url = try SetupSharing.writeFile(package)
        XCTAssertEqual(url.lastPathComponent, "Coach Spark setup.coachsetup")
        XCTAssertEqual(try SetupPackage.read(Data(contentsOf: url)), package)
    }

    func testAddingASetupMergesIntoTheStoresWithoutDuplicates() throws {
        let source = try defaults()
        fillSource(source, in: context)
        let package = SetupSharing.makePackage(in: context, defaults: source)

        // Another coach's phone, with a job and a routine of their own.
        let other = ModelContext(PersistenceController.makeInMemory())
        let target = try defaults()
        let theirJob = JobKeyTasks(job: "UNLOADER TA", tasks: ["Unload"])
        JobKeyTasksStore.save([theirJob], defaults: target)
        RecurrenceService.createSeries(title: "walk the backroom", details: "", rule: .daily, anchor: Date(), timeMinutes: nil,
                                       kind: .task, category: .general, priority: .normal, quadrant: nil, associate: nil,
                                       department: "", in: other)
        let rows = SetupMerge.preview(package, current: SetupSharing.current(in: other, defaults: target))
        XCTAssertEqual(rows.first { $0.entry.title == "Walk the backroom" }?.status, .alreadyHere)
        XCTAssertEqual(rows.first { $0.entry.part == .jobs }?.status, .addsTasks(["Sort", "Zone"]))

        let everything = Set(rows.filter(\.canAdd).map(\.id))
        let result = SetupSharing.add(package, selected: everything, in: other, defaults: target)

        XCTAssertTrue(PlannerTeamsStore.isCustom(defaults: target))
        XCTAssertTrue(PlannerTeamsStore.teams(defaults: target).contains { $0.name == "Truck crew" })
        let jobs = JobKeyTasksStore.all(defaults: target)
        XCTAssertEqual(jobs.count, 1)
        XCTAssertEqual(jobs.first?.id, theirJob.id, "Their job is kept and only gets what it's missing")
        XCTAssertEqual(jobs.first?.tasks, ["Unload", "Sort", "Zone"])
        let template = try XCTUnwrap(DayTemplatesStore.all(defaults: target).first)
        let truckCrew = try XCTUnwrap(PlannerTeamsStore.teams(defaults: target).first { $0.name == "Truck crew" })
        XCTAssertEqual(template.team, truckCrew.id, "The template is for their copy of Truck crew")
        XCTAssertEqual(StandardListStorage.decode(target.string(forKey: SettingsKey.standardLists) ?? "").map(\.title), ["Ice cream"])
        XCTAssertEqual(AskStepsStorage.decode(target.string(forKey: SettingsKey.askStoreSteps) ?? "")["freezer-door"],
                       "Call maintenance, then log it")
        let titles = RecurrenceService.allSeries(in: other).map(\.title)
        XCTAssertEqual(titles.filter { $0.lowercased() == "walk the backroom" }.count, 1, "No duplicate routine")
        XCTAssertTrue(titles.contains("Ask Rosa about training"))
        XCTAssertTrue(TeamPlanStore.all(defaults: target).isEmpty, "No day plans come along")
        XCTAssertTrue(TaskActions.associates(in: other).isEmpty, "No people come along")
        XCTAssertTrue(result.summary.hasPrefix("Added"), result.summary)

        // The same file again adds nothing.
        let again = SetupSharing.add(package, selected: Set(package.entries().map(\.id)), in: other, defaults: target)
        XCTAssertTrue(again.isEmpty, again.summary)
        XCTAssertEqual(RecurrenceService.allSeries(in: other).count, titles.count)
    }

    func testRestoringASetupFileSaysWhereToAddIt() throws {
        let data = try SetupPackage(teams: [SetupPackage.Team(name: "Deli")]).encoded()
        XCTAssertThrowsError(try BackupService.restore(data, into: context, defaults: try defaults())) { error in
            XCTAssertEqual(error as? BackupError, .setupFile)
            XCTAssertTrue(BackupService.restoreFailureMessage(error).contains("Share your setup"))
        }
        let backup = try BackupService.makeBackup(from: context, defaults: try defaults())
        XCTAssertThrowsError(try SetupPackage.read(backup)) { XCTAssertEqual($0 as? SetupPackage.ReadError, .isBackup) }
    }

    func testShortcutsMarkDoneMoveToNextShiftAndAddToInbox() throws {
        let now = Date()
        let task = TaskActions.createTask(title: "Price change audit", due: now, in: context)
        XCTAssertEqual(TaskShortcuts.markDone(task.id, in: context), "Marked “Price change audit” done.")
        XCTAssertEqual(task.status, .completed)
        XCTAssertEqual(TaskShortcuts.markDone(task.id, in: context), "“Price change audit” is already done.")
        XCTAssertEqual(TaskShortcuts.markDone(UUID(), in: context), "I couldn't find that task.")

        let move = TaskActions.createTask(title: "Check the baler", due: now, in: context)
        let reply = TaskShortcuts.moveToNextShift(move.id, in: context, now: now)
        XCTAssertTrue(reply.hasPrefix("Moved “Check the baler” to "), reply)
        XCTAssertEqual(Calendar.current.startOfDay(for: try XCTUnwrap(move.dueDate)),
                       Calendar.current.startOfDay(for: AppSettings.nextShiftDay(after: now)))
        XCTAssertTrue(move.isOpen)

        XCTAssertEqual(TaskShortcuts.addToInbox("  order more pallet wrap tomorrow ", in: context),
                       "Added “order more pallet wrap tomorrow” to your Inbox.")
        let inbox = try XCTUnwrap(TaskActions.allTasks(in: context).first { $0.title == "order more pallet wrap tomorrow" })
        XCTAssertEqual(inbox.status, .inbox)
        XCTAssertNil(inbox.dueDate, "Nothing is read into it, not even “tomorrow”")
        XCTAssertEqual(TaskShortcuts.addToInbox("   ", in: context), "I didn't catch anything to add.")
    }
}
