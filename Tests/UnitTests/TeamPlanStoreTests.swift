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

    /// Draws a schedule like a phone screenshot, then reads it with Vision and the parser.
    func testAScheduleScreenshotIsReadIntoNamesAndTimes() async throws {
        let lines = ["Stocking 1", "Maria Lopez", "10:00 PM - 7:00 AM", "Jay Patel", "11:00 PM - 8:00 AM"]
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1170, height: 1200), format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1170, height: 1200))
            for (index, line) in lines.enumerated() {
                let font = UIFont.systemFont(ofSize: index % 2 == 1 || index == 0 ? 56 : 48, weight: index % 2 == 1 ? .semibold : .regular)
                (line as NSString).draw(at: CGPoint(x: 60, y: 80 + CGFloat(index) * 140),
                                        withAttributes: [.font: font, .foregroundColor: UIColor.black])
            }
        }
        let read = await TextRecognizer.lines(in: image)
        let shifts = ScheduleScreenshot.parse(lines: read, team: .stock1)
        XCTAssertEqual(shifts.map(\.name), ["Maria Lopez", "Jay Patel"], "Read: \(read)")
        XCTAssertEqual(shifts.first?.start, 22 * 60)
        XCTAssertEqual(shifts.first?.end, 31 * 60)
    }
}
