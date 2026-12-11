import SwiftData
import XCTest
@testable import SecondBrain
import SecondBrainCore

/// Starter packs, quick follow-ups, the "last talked" glance and note templates, against an
/// in-memory store and a throwaway settings suite.
@MainActor
final class PeopleTests: XCTestCase {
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
        let name = "people-\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        store.removePersistentDomain(forName: name)
        return store
    }

    private func person(_ name: String, role: String = "Team Lead", department: String = "Stocking") -> Associate {
        let person = Associate(name: name, department: department, role: role)
        context.insert(person)
        return person
    }

    // MARK: Starter packs

    func testStarterPackAddsOnlyWhatsMissingAndCanBeUndone() throws {
        let store = try defaults()
        let mine = JobKeyTasks(job: "Stocking 2 TA", tasks: ["Throw truck", "Pull"], everyDay: ["Throw truck"])
        JobKeyTasksStore.save([mine], defaults: store)
        let pack = try XCTUnwrap(StarterPacks.pack(for: "Stocking"))

        let result = StarterPackApplier.apply(jobs: pack.jobs, routines: [], defaults: store, in: context)
        let lists = JobKeyTasksStore.all(defaults: store)
        let cap2 = try XCTUnwrap(JobKeyTasks.list(for: "Stocking 2 TA", in: lists))
        XCTAssertEqual(cap2.id, mine.id, "Your job is kept, not replaced")
        XCTAssertEqual(Array(cap2.tasks.prefix(2)), ["Throw truck", "Pull"])
        XCTAssertEqual(cap2.tasks.filter { $0 == "Pull" }.count, 1, "No duplicates")
        XCTAssertEqual(lists.count, pack.jobs.count)
        XCTAssertEqual(result.addedJobs, pack.jobs.count - 1)
        XCTAssertGreaterThan(result.addedTasks, 0)
        XCTAssertTrue(result.summary.hasPrefix("Added "), result.summary)

        let again = StarterPackApplier.apply(jobs: pack.jobs, routines: [], defaults: store, in: context)
        XCTAssertTrue(again.isEmpty, "Adding the pack twice adds nothing")
        XCTAssertEqual(JobKeyTasksStore.all(defaults: store), lists)

        StarterPackApplier.undoKeyTasks(result, defaults: store)
        XCTAssertEqual(JobKeyTasksStore.all(defaults: store), [mine], "Undo puts your key tasks back")
    }

    func testStarterRoutinesBecomeRecurringTasksOnce() throws {
        let store = try defaults()
        let pack = try XCTUnwrap(StarterPacks.pack(for: "Fresh"))
        let routines = pack.routines(for: .teamLead).filter { $0.area == "Fresh" }.prefix(2)
        XCTAssertEqual(routines.count, 2)

        let result = StarterPackApplier.apply(jobs: [], routines: Array(routines), defaults: store, in: context)
        XCTAssertEqual(result.addedRoutines, 2)
        XCTAssertEqual(result.addedTasks, 0)
        let titles = RecurrenceService.allSeries(in: context).map(\.title)
        for routine in routines { XCTAssertTrue(titles.contains(routine.title), routine.title) }
        XCTAssertTrue(StarterPackApplier.addedRoutineIDs(defaults: store).isSuperset(of: routines.map(\.id)),
                      "Suggested routines shows them as added too")
        XCTAssertFalse(try context.fetch(FetchDescriptor<TaskItem>()).isEmpty, "Occurrences are made ahead")

        let again = StarterPackApplier.apply(jobs: [], routines: Array(routines), defaults: try defaults(), in: context)
        XCTAssertEqual(again.addedRoutines, 0, "A routine with the same title isn't added twice, even without the added list")
        XCTAssertEqual(RecurrenceService.allSeries(in: context).count, 2)
    }

    // MARK: Follow-ups and the glance

    func testQuickFollowUpNeverInventsADate() throws {
        let dana = person("Dana Reyes")
        let task = try XCTUnwrap(FollowUpSaver.save(request: "  Get her a new vest size  ", person: dana, in: context))
        XCTAssertEqual(task.kind, .followUp)
        XCTAssertEqual(task.title, "Get her a new vest size")
        XCTAssertEqual(task.request, "Get her a new vest size")
        XCTAssertNil(task.dueDate, "No date unless you pick one")
        XCTAssertNil(task.reminderDate)
        XCTAssertEqual(task.associate?.id, dana.id)
        XCTAssertEqual(task.department, "Stocking")
        XCTAssertEqual(dana.openFollowUps.count, 1)
        XCTAssertEqual(dana.history.first?.kindRaw, InteractionKind.request.rawValue, "Their request is in the history")
        XCTAssertNil(FollowUpSaver.save(request: "   ", person: dana, in: context), "Nothing to save")
    }

    func testAQuickFollowUpIsNotLoggedAsATalk() throws {
        let keisha = person("Keisha Grant")
        let task = try XCTUnwrap(FollowUpSaver.save(request: "Order her a new box cutter", person: keisha,
                                                    logsTalk: false, in: context))
        XCTAssertEqual(task.associate?.id, keisha.id)
        XCTAssertFalse(keisha.history.contains { $0.kindRaw == InteractionKind.request.rawValue },
                       "No talk is logged for a date she never gave")
        XCTAssertFalse(keisha.glanceLine()?.contains("Talked today") ?? false)
    }

    func testFollowUpWithADayIsDueThatDay() throws {
        let marcus = person("Marcus Lee")
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date()))!
        let task = try XCTUnwrap(FollowUpSaver.save(request: "Show him the new bin labels", person: marcus,
                                                    followUpDate: tomorrow.addingTimeInterval(5 * 3600), in: context))
        XCTAssertEqual(task.dueDate, tomorrow, "Due that day, no time")
        XCTAssertFalse(task.hasDueTime)
        XCTAssertEqual(marcus.glanceLine(), "Talked today · Follow up tomorrow")
    }

    func testQuickDatesOfferYourNextShift() throws {
        let calendar = Calendar.current
        let monday = calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 10))!
        // Works Monday and Thursday only.
        var shifts: [ShiftTime?] = Array(repeating: nil, count: 7)
        shifts[1] = .opening
        shifts[4] = .opening
        let dates = FollowUpSaver.quickDates(now: monday, calendar: calendar, schedule: ShiftSchedule(shifts: shifts))
        XCTAssertEqual(dates.map(\.title).first, "Today")
        XCTAssertTrue(dates.contains { $0.title.hasPrefix("Next shift") && calendar.component(.weekday, from: $0.date) == 5 },
                      "Thursday is the next shift: \(dates.map(\.title))")
        let everyDay = FollowUpSaver.quickDates(now: monday, calendar: calendar, schedule: .unset)
        XCTAssertFalse(everyDay.contains { $0.title.hasPrefix("Next shift") }, "Not shown when it's just tomorrow")
    }

    func testLastTalkedCountsTalksNotNotes() throws {
        let avery = person("Avery Brooks", department: "Fresh")
        TaskActions.logInteraction(.note, "Note: produce set ideas", associate: avery, in: context)
        XCTAssertNil(avery.lastTalkedAt, "A note you wrote isn't a talk")
        XCTAssertNil(avery.glanceLine())
        let threeDaysAgo = Calendar.current.date(byAdding: .day, value: -3, to: Date())!
        TaskActions.logInteraction(.conversation, "Checked in", associate: avery, in: context, date: threeDaysAgo)
        XCTAssertEqual(avery.lastTalkedAt, threeDaysAgo)
        XCTAssertEqual(avery.glanceLine(), "Talked 3 days ago")
    }

    func testTeamLeadListsIncludeTLJobTitles() {
        XCTAssertTrue(person("Kai Moreno", role: "Stocking 2 TL").isTeamLead, "A TL title from a screenshot")
        XCTAssertTrue(person("Jordan Ellis", role: "Team Lead").isTeamLead)
        XCTAssertFalse(person("Tasha Green", role: "Stocking 2 TA").isTeamLead)
        XCTAssertFalse(person("Priya Shah", role: "Cashier").isTeamLead)
    }

    func testHandedOffMatchesFullOrFirstName() throws {
        let jordan = person("Jordan Ellis")
        let task = TaskActions.createTask(title: "Work the steel in aisle 9", associate: nil, in: context)
        task.delegatedTo = "Jordan"
        let done = TaskActions.createTask(title: "Bale cardboard", associate: nil, in: context)
        done.delegatedTo = "Jordan Ellis"
        done.status = .completed
        XCTAssertEqual(jordan.handedOff(in: context).map(\.title), ["Work the steel in aisle 9"])
    }

    // MARK: Note templates

    func testNoteTemplateMakesANoteThatReadsAsUntouched() throws {
        let template = try XCTUnwrap(NoteTemplates.template("visit"))
        let made = NoteTemplateMaker.make(template, in: context)
        XCTAssertEqual(made.note.title, made.draft.title)
        XCTAssertEqual(made.note.type, template.type)
        XCTAssertEqual(made.note.sortedChecklist.map(\.text), template.checklist)
        XCTAssertEqual(made.note.tags, template.tags)
        let items = made.note.sortedChecklist
        XCTAssertTrue(made.draft.isUntouched(title: made.note.title, body: made.note.body, checklist: items.map(\.text), anyDone: false))
        made.note.body += "\nAisle 4 endcap still empty"
        XCTAssertFalse(made.draft.isUntouched(title: made.note.title, body: made.note.body, checklist: items.map(\.text), anyDone: false))
    }

    func testOneOnOneTemplateIsLinkedToThePerson() throws {
        let avery = person("Avery Brooks", department: "Fresh")
        let made = NoteTemplateMaker.make(NoteTemplates.forPerson, person: avery, in: context)
        XCTAssertEqual(made.note.associate?.id, avery.id)
        XCTAssertEqual(made.note.department, "Fresh")
        XCTAssertTrue(made.note.title.hasPrefix("1:1 talking points · Avery · "), made.note.title)
        XCTAssertNil(SensitiveContent.check(made.note.body))
    }
}
