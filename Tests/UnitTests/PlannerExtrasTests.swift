import PDFKit
import XCTest
@testable import SecondBrain
import SecondBrainCore

@MainActor
final class PlannerExtrasTests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        let name = "PlannerExtrasTests.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        store.removePersistentDomain(forName: name)
        return store
    }

    private var calendar: Calendar { .current }

    private func plan(on date: Date, team: PlanTeam = .cap2, assignment: String = "Throw truck", closedOut: Bool = false) -> TeamDayPlan {
        var plan = TeamDayPlan(day: TeamDayPlan.dayKey(date, calendar: calendar), team: team, people: [
            RosterEntry(name: "Tara Quinn", start: 14 * 60, end: 23 * 60, assignment: assignment),
            RosterEntry(name: "Ravi Shah", start: 22 * 60, end: 31 * 60, assignment: "Zone")
        ])
        plan.blocks = [TeamBlock(start: 22 * 60, end: 30 * 60, title: "Overnight zone")]
        if closedOut { plan.closeOut(finished: [:], at: date) }
        return plan
    }

    func testCloseOutReminderComesBeforeTheShiftEnds() throws {
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3))!
        let noon = day.addingTimeInterval(12 * 3600)
        let shiftEnd = day.addingTimeInterval(23 * 3600)
        let open = plan(on: day)
        let reminder = CloseOutReminder.plan(teams: [(name: "CAP 2", plan: open), (name: "Stock 1", plan: plan(on: day, team: .stock1))],
                                             shiftEnd: shiftEnd, now: noon, calendar: calendar)
        XCTAssertEqual(reminder?.fireDate, shiftEnd.addingTimeInterval(-30 * 60))
        XCTAssertEqual(reminder?.title, "Close out CAP 2 and Stock 1?")
        XCTAssertEqual(reminder?.id, "closeout.2026-12-03")

        let noShift = CloseOutReminder.plan(teams: [(name: "CAP 2", plan: open)], shiftEnd: nil, now: noon, calendar: calendar)
        XCTAssertEqual(noShift?.fireDate, day.addingTimeInterval((31 * 60 - 30) * 60), "Without your shift: before the plan's last shift ends")

        XCTAssertNil(CloseOutReminder.plan(teams: [(name: "CAP 2", plan: plan(on: day, closedOut: true))], shiftEnd: shiftEnd, now: noon, calendar: calendar),
                     "Already closed out")
        XCTAssertNil(CloseOutReminder.plan(teams: [(name: "CAP 2", plan: open)], shiftEnd: shiftEnd,
                                           now: shiftEnd.addingTimeInterval(-10 * 60), calendar: calendar), "Too late to remind")
        XCTAssertNil(CloseOutReminder.plan(teams: [(name: "CAP 2", plan: plan(on: day, assignment: "").withoutAssignments)],
                                           shiftEnd: shiftEnd, now: noon, calendar: calendar), "Nothing assigned, nothing to close out")
    }

    func testCheckInReminderAtYourTime() throws {
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3))!
        let noon = day.addingTimeInterval(12 * 3600)
        var open = plan(on: day)
        let reminder = CheckInReminder.plan(teams: [(name: "CAP 2", plan: open)], minute: 18 * 60, now: noon, calendar: calendar)
        XCTAssertEqual(reminder?.fireDate, day.addingTimeInterval(18 * 3600))
        XCTAssertEqual(reminder?.title, "Check in on CAP 2")
        XCTAssertEqual(reminder?.id, "checkin.2026-12-03")
        XCTAssertNil(CheckInReminder.plan(teams: [(name: "CAP 2", plan: open)], minute: 11 * 60, now: noon, calendar: calendar), "Already past")
        open.checkIn([:], at: day.addingTimeInterval(17.5 * 3600))
        XCTAssertNil(CheckInReminder.plan(teams: [(name: "CAP 2", plan: open)], minute: 18 * 60, now: noon, calendar: calendar),
                     "You checked in half an hour before")
        XCTAssertNil(CheckInReminder.plan(teams: [(name: "CAP 2", plan: plan(on: day, closedOut: true))], minute: 18 * 60, now: noon, calendar: calendar))

        let store = try defaults()
        XCTAssertEqual(CheckInReminder.minute(defaults: store), 18 * 60, "6:00 PM until you pick")
        store.set(15 * 60 + 30, forKey: SettingsKey.checkInReminderMinute)
        XCTAssertEqual(CheckInReminder.minute(defaults: store), 15 * 60 + 30)
    }

    func testTemplatesAreStoredAndBackedUp() throws {
        let store = try defaults()
        let template = DayTemplate(name: "Truck day", team: "cap2", blocks: [.init(start: 840, end: 1080, title: "Truck", kind: .work)],
                                   jobs: [.init(job: "Stocking 2 TA", assignments: ["Throw truck"])])
        DayTemplatesStore.save([template], defaults: store)
        XCTAssertEqual(DayTemplatesStore.all(defaults: store), [template])
        DayTemplatesStore.save([], defaults: store)
        XCTAssertNil(store.string(forKey: SettingsKey.dayTemplates))
    }

    func testThePlannerForTheLockScreenAndWatchIncludesLastNight() throws {
        let store = try defaults()
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        TeamPlanStore.save(plan(on: yesterday), defaults: store)
        TeamPlanStore.save(plan(on: today), defaults: store)
        let blocks = PlannerToday.blocks(around: today.addingTimeInterval(3600), calendar: calendar, defaults: store)
        XCTAssertEqual(blocks.count, 2)
        let oneAM = today.addingTimeInterval(3600)
        XCTAssertEqual(PlannerNow.current(blocks, at: oneAM)?.start, yesterday.addingTimeInterval(22 * 3600),
                       "1 AM is still last night's overnight block")
        XCTAssertEqual(PlannerDay.needingCloseOut(on: today, calendar: calendar, defaults: store).map(\.team.name), ["CAP 2"])
    }

    func testThePrintoutIsAReadablePDF() throws {
        var day = plan(on: calendar.startOfDay(for: Date()))
        day.carry([CarryOver(text: "Bins", person: "Jo Bell", fromDay: day.day)])
        let data = PlanPDF.render(plan: day, teamName: "CAP 2", dateTitle: "Thursday, December 3")
        let document = try XCTUnwrap(PDFDocument(data: data))
        XCTAssertEqual(document.pageCount, 1)
        let text = try XCTUnwrap(document.string)
        for expected in ["CAP 2 · Thursday, December 3", "Tara Quinn", "Throw truck", "Overnight zone", "Left from earlier".uppercased(), "Bins (Jo Bell)"] {
            XCTAssertTrue(text.contains(expected), "Missing \(expected) in: \(text)")
        }

        var long = day
        long.people = (0..<60).map { RosterEntry(name: "Person \($0) Name", start: 14 * 60, end: 23 * 60, assignment: "Pull") }
        let longDocument = try XCTUnwrap(PDFDocument(data: PlanPDF.render(plan: long, teamName: "CAP 2", dateTitle: "Thu")))
        XCTAssertGreaterThan(longDocument.pageCount, 1, "A long day runs onto more pages")
    }
}

private extension TeamDayPlan {
    var withoutAssignments: TeamDayPlan {
        var copy = self
        for index in copy.people.indices { copy.people[index].assignment = "" }
        return copy
    }
}
