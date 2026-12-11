import SwiftData
import UIKit
import XCTest
@testable import SecondBrain
import SecondBrainCore

/// Team day plans: kept two weeks, in backups, removed by Delete all data, and a schedule screenshot
/// read on the device all the way to names and times.
@MainActor
final class TeamPlanStoreTests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "team-\(UUID())"))
    }

    private let now = Date(timeIntervalSince1970: 1_796_000_000)   // a fixed day in 2026

    func testPlansAreKeptTwoWeeksAndEmptyOnesAreRemoved() throws {
        let store = try defaults()
        let cal = Calendar.current
        let today = TeamDayPlan.dayKey(now, calendar: cal)
        let old = TeamDayPlan.dayKey(try XCTUnwrap(cal.date(byAdding: .day, value: -20, to: now)), calendar: cal)
        let person = RosterEntry(name: "Rosa Diaz", start: 14 * 60, end: 23 * 60)
        TeamPlanStore.save(TeamDayPlan(day: old, team: .cap2, people: [person]), defaults: store, now: now)
        TeamPlanStore.save(TeamDayPlan(day: today, team: .cap2, people: [person]), defaults: store, now: now)
        XCTAssertEqual(TeamPlanStore.all(defaults: store).map(\.day), [today], "A plan from 20 days ago is gone")
        XCTAssertEqual(TeamPlanStore.plan(day: today, team: .cap2, defaults: store).people.first?.name, "Rosa Diaz")
        XCTAssertTrue(TeamPlanStore.plan(day: today, team: .stock1, defaults: store).isEmpty, "Stock 1 is separate")

        TeamPlanStore.save(TeamDayPlan(day: today, team: .cap2), defaults: store, now: now)
        XCTAssertTrue(TeamPlanStore.all(defaults: store).isEmpty, "Clearing a day removes it")
    }

    func testPlansAreInBackupsAndDeleteAllRemovesThem() throws {
        let context = ModelContext(try PersistenceController.makeInMemory())
        let source = try defaults()
        let day = TeamDayPlan.dayKey(Date(), calendar: .current)
        TeamPlanStore.save(TeamDayPlan(day: day, team: .stock1, people: [RosterEntry(name: "Kai Moreno", start: 22 * 60, end: 31 * 60)]),
                           defaults: source)
        let data = try BackupService.makeBackup(from: context, defaults: source)

        let target = try defaults()
        _ = try BackupService.restore(data, into: ModelContext(try PersistenceController.makeInMemory()), defaults: target)
        XCTAssertEqual(TeamPlanStore.plan(day: day, team: .stock1, defaults: target).people.map(\.name), ["Kai Moreno"])

        BackupService.deleteEverything(in: context, defaults: target, backupsFolder: nil, photosFolder: nil)
        XCTAssertTrue(TeamPlanStore.all(defaults: target).isEmpty)
    }

    func testKeyTasksByJobAreInBackupsMergeByJobAndDeleteAllRemovesThem() throws {
        let context = ModelContext(try PersistenceController.makeInMemory())
        let source = try defaults()
        JobKeyTasksStore.save([JobKeyTasks(job: "Stocking 2 TA", tasks: ["Throw truck", "Pull"]),
                               JobKeyTasks(job: "Unloader TA", tasks: ["Unload truck"])], defaults: source)
        let data = try BackupService.makeBackup(from: context, defaults: source)

        let target = try defaults()
        JobKeyTasksStore.save([JobKeyTasks(job: "STOCKING 2 TA", tasks: ["Zone"])], defaults: target)
        _ = try BackupService.restore(data, into: ModelContext(try PersistenceController.makeInMemory()), defaults: target)
        let restored = JobKeyTasksStore.all(defaults: target)
        XCTAssertEqual(restored.map(\.job), ["STOCKING 2 TA", "Unloader TA"], "A job the phone has is kept; a new one is added")
        XCTAssertEqual(restored.first?.tasks, ["Zone"])

        BackupService.deleteEverything(in: context, defaults: target, backupsFolder: nil, photosFolder: nil)
        XCTAssertTrue(JobKeyTasksStore.all(defaults: target).isEmpty)
    }

    func testWhoCanRunWhatIsInBackupsMergesByPersonAndDeleteAllRemovesIt() throws {
        let context = ModelContext(try PersistenceController.makeInMemory())
        let source = try defaults()
        var board = CrossTraining()
        board.set("Dana Lee", job: "Unloader TA", canRun: true)
        board.set("Priya Shah", job: "Stocking 2 TL", canRun: true)
        CrossTrainingStore.save(board, defaults: source)
        XCTAssertEqual(CrossTrainingStore.load(defaults: source), board)
        let data = try BackupService.makeBackup(from: context, defaults: source)

        let target = try defaults()
        CrossTrainingStore.save(CrossTraining(people: [.init(name: "DANA J LEE", jobs: ["Stocking 2 TA"])]), defaults: target)
        _ = try BackupService.restore(data, into: ModelContext(try PersistenceController.makeInMemory()), defaults: target)
        let restored = CrossTrainingStore.load(defaults: target)
        XCTAssertEqual(restored.jobs(for: "Dana Lee"), ["Stocking 2 TA"], "Someone the phone has is kept as is")
        XCTAssertTrue(restored.canRun("Priya Shah", job: "Stocking 2 TL"), "Someone new is added")

        CrossTrainingStore.save(CrossTraining(), defaults: source)
        XCTAssertNil(source.string(forKey: SettingsKey.crossTraining), "An empty board isn't kept")

        BackupService.deleteEverything(in: context, defaults: target, backupsFolder: nil, photosFolder: nil)
        XCTAssertTrue(CrossTrainingStore.load(defaults: target).isEmpty)
    }

    func testPlannerTeamsFollowTheRoleUntilYouChangeThem() throws {
        let store = try defaults()
        XCTAssertEqual(PlannerTeamsStore.teams(defaults: store).map(\.name), ["Stock 1", "CAP 2"])
        store.set(RoleStorage.encode(UserRole(role: .coach, areas: [StoreAreas.generalMerchandise])), forKey: SettingsKey.userRole)
        XCTAssertEqual(PlannerTeamsStore.teams(defaults: store).first?.name, "Seasonal", "A GM coach gets GM teams")
        XCTAssertFalse(PlannerTeamsStore.isCustom(defaults: store))

        var mine = PlannerTeamsStore.teams(defaults: store)
        mine.append(PlannerTeam(id: PlannerTeam.newID(), name: "Mods crew"))
        PlannerTeamsStore.save(mine, defaults: store)
        store.set(RoleStorage.encode(UserRole(role: .coach, areas: ["Fresh"])), forKey: SettingsKey.userRole)
        XCTAssertEqual(PlannerTeamsStore.teams(defaults: store).last?.name, "Mods crew", "Your own teams stay when the role changes")
        PlannerTeamsStore.reset(defaults: store)
        XCTAssertEqual(PlannerTeamsStore.teams(defaults: store).first?.name, "Produce", "Back to the role's teams")
    }

    func testScreenshotPeopleGoToAssociatesWithTheirArea() throws {
        let context = ModelContext(try PersistenceController.makeInMemory())
        let result = PlannerAssociates.add(people: [(name: "Robin A Vale", job: "Produce TA"), (name: "Sky Moss", job: "GM TL"),
                                                    (name: "Quinn Hale", job: nil)], area: "Fresh", in: context)
        XCTAssertEqual(result.add.count, 3)
        let everyone = TaskActions.associates(in: context).sorted { $0.name < $1.name }
        XCTAssertEqual(everyone.map(\.department), ["Fresh", "Fresh", StoreAreas.generalMerchandise])
        XCTAssertEqual(everyone.map(\.storeRole), [nil, .associate, .teamLead])
    }

    func testAnImportCanAddNewNamesToAssociates() throws {
        let context = ModelContext(try PersistenceController.makeInMemory())
        let avery = Associate(name: "Avery Stone")
        context.insert(avery)
        try context.save()
        let entries = [RosterEntry(name: "Avery J Stone", start: 420, end: 960, job: "Stocking 1 TA"),
                       RosterEntry(name: "Casey Lin", start: 420, end: 960, job: "Stocking 1 TL")]
        let first = PlannerAssociates.add(entries, in: context)
        XCTAssertEqual(first.add.count, 1)
        XCTAssertEqual(PlannerAssociates.summary(first), "1 new in Associates · 1 already there")
        let everyone = TaskActions.associates(in: context)
        XCTAssertEqual(everyone.map(\.name), ["Avery Stone", "Casey Lin"], "Avery isn't added twice")
        XCTAssertEqual(everyone.map(\.role), ["Stocking 1 TA", "Stocking 1 TL"])
        XCTAssertEqual(PlannerAssociates.add(entries, in: context).add.count, 0, "Importing again adds no one")
    }

    /// Draws a schedule laid out like the store's Schedule screen (a green status dot, the name, the
    /// shift time in a right-hand column between the name and the job title), then reads it with
    /// Vision and the parser. Names are made up.
    func testAScheduleScreenshotIsReadIntoNamesAndTimes() async throws {
        // Someone absent first (no shift time), and the last time drawn level with the job title.
        let people = [("Avery J Stone", "7:00am - 3:00pm", "Stocking 1 TA", CGFloat(26)),
                      ("Blake R Moreno", "7:00am - 4:00pm", "Stocking 1 TL", CGFloat(26)),
                      ("Casey Lin", "7:00am - 4:00pm", "Stocking 1 TA", CGFloat(56))]
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1186, height: 1400), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1186, height: 1400))
            let header = UIFont.systemFont(ofSize: 52, weight: .bold)
            ("Stocking Day 1 Schedule" as NSString).draw(at: CGPoint(x: 90, y: 60), withAttributes: [.font: header, .foregroundColor: UIColor.black])
            // The day buttons above the date heading.
            for (index, chip) in ["Today", "Tomorrow", "Fri 12/4", "Sat 12/5"].enumerated() {
                (chip as NSString).draw(at: CGPoint(x: 60 + CGFloat(index) * 250, y: 128),
                                        withAttributes: [.font: UIFont.systemFont(ofSize: 30), .foregroundColor: UIColor.darkGray])
            }
            ("Wednesday, Dec 2" as NSString).draw(at: CGPoint(x: 90, y: 180), withAttributes: [.font: header, .foregroundColor: UIColor.black])
            UIColor.systemRed.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 110, y: 334, width: 22, height: 22))
            ("Robin A Vale" as NSString).draw(at: CGPoint(x: 150, y: 320),
                                              withAttributes: [.font: UIFont.systemFont(ofSize: 40, weight: .bold), .foregroundColor: UIColor.black])
            ("Stocking 1 TA" as NSString).draw(at: CGPoint(x: 150, y: 376),
                                               withAttributes: [.font: UIFont.systemFont(ofSize: 36), .foregroundColor: UIColor.darkGray])
            ("Absent" as NSString).draw(at: CGPoint(x: 870, y: 346),
                                        withAttributes: [.font: UIFont.systemFont(ofSize: 38), .foregroundColor: UIColor.systemRed])
            for (index, person) in people.enumerated() {
                let top = 480 + CGFloat(index) * 160
                UIColor.systemGreen.setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: 110, y: top + 14, width: 22, height: 22))
                (person.0 as NSString).draw(at: CGPoint(x: 150, y: top),
                                            withAttributes: [.font: UIFont.systemFont(ofSize: 40, weight: .bold), .foregroundColor: UIColor.black])
                (person.2 as NSString).draw(at: CGPoint(x: 150, y: top + 56),
                                            withAttributes: [.font: UIFont.systemFont(ofSize: 36), .foregroundColor: UIColor.darkGray])
                (person.1 as NSString).draw(at: CGPoint(x: 735, y: top + person.3),
                                            withAttributes: [.font: UIFont.systemFont(ofSize: 38), .foregroundColor: UIColor.black])
            }
        }
        let read = await TextRecognizer.lines(in: image)
        let shifts = ScheduleScreenshot.parse(lines: read, team: .stock1)
        XCTAssertEqual(shifts.map(\.name), people.map(\.0), "Robin is absent and isn't given Avery's time. Read: \(read)")
        XCTAssertEqual(shifts.map(\.start), [7 * 60, 7 * 60, 7 * 60])
        XCTAssertEqual(shifts.map(\.end), [15 * 60, 16 * 60, 16 * 60])
        XCTAssertEqual(shifts.map(\.job), people.map(\.2), "Read: \(read)")
        var chicago = Calendar(identifier: .gregorian)
        chicago.timeZone = TimeZone(identifier: "America/Chicago")!
        let now = chicago.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 1))!
        let day = ScheduleScreenshot.scheduleDate(in: read, now: now, calendar: chicago)
        XCTAssertEqual(day.map { TeamDayPlan.dayKey($0, calendar: chicago) }, "2026-12-02", "The heading, not the day buttons. Read: \(read)")
        let everyone = ScheduleScreenshot.people(lines: read)
        XCTAssertEqual(everyone.map(\.name), ["Robin A Vale"] + people.map(\.0), "For Associates, Robin is in too. Read: \(read)")
        XCTAssertEqual(everyone.map(\.job), ["Stocking 1 TA"] + people.map(\.2))
    }
}
