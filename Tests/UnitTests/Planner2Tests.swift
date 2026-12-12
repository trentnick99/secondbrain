import SwiftData
import XCTest
@testable import SecondBrain
import SecondBrainCore

/// Left early and coverage goals, as the app keeps them: saved with the day's plan, in backups,
/// merged on restore, and removed by Delete all data.
@MainActor
final class Planner2Tests: XCTestCase {
    private func defaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: "planner2-\(UUID())"))
    }

    func testLeftEarlyIsSavedWithThePlanAndTheLockScreenDropsThem() throws {
        let store = try defaults()
        let cal = Calendar.current
        let now = Date()
        let day = TeamDayPlan.dayKey(now, calendar: cal)
        var plan = TeamDayPlan(day: day, team: .cap2, people: [
            RosterEntry(name: "Dana Lee", start: 14 * 60, end: 23 * 60, assignment: "Throw truck"),
            RosterEntry(name: "Luis Ortiz", start: 14 * 60, end: 23 * 60, assignment: "Pull")
        ])
        XCTAssertTrue(plan.setLeftEarly(plan.people[0].id, at: 19 * 60 + 30))
        TeamPlanStore.save(plan, defaults: store, now: now)

        let saved = TeamPlanStore.plan(day: day, team: .cap2, defaults: store)
        XCTAssertEqual(saved.people.first { $0.name == "Dana Lee" }?.leftText, "Left 7:30 PM")

        // With no time blocks, the Lock Screen and Watch get the shift split where she left.
        let blocks = PlannerToday.blocks(around: now, defaults: store).filter { $0.team == "CAP 2" }
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks.last?.lines, ["Luis O.: Pull"])
    }

    func testCoverageGoalsAreInBackupsMergePerTeamAndDeleteAllRemovesThem() throws {
        let context = ModelContext(try PersistenceController.makeInMemory())
        let source = try defaults()
        CoverageGoalsStore.save([CoverageGoal(job: "Stocking 2 TL"),
                                 CoverageGoal(job: "Unloader TA", minimum: 3, weekdays: [2, 4, 6])], for: "cap2", defaults: source)
        CoverageGoalsStore.save([CoverageGoal(job: "Freight Processor")], for: "stock1", defaults: source)
        XCTAssertEqual(CoverageGoalsStore.goals(for: "cap2", defaults: source).count, 2)
        let data = try BackupService.makeBackup(from: context, defaults: source)

        let target = try defaults()
        CoverageGoalsStore.save([CoverageGoal(job: "STOCKING 2 TL", minimum: 2)], for: "cap2", defaults: target)
        _ = try BackupService.restore(data, into: ModelContext(try PersistenceController.makeInMemory()), defaults: target)
        let restored = CoverageGoalsStore.load(defaults: target)
        XCTAssertEqual(restored.goals(for: "cap2").map(\.text),
                       ["STOCKING 2 TL: at least 2 every day", "Unloader TA: at least 3 on Mon, Wed, Fri"],
                       "The phone's goal is kept; a new one is added")
        XCTAssertEqual(restored.goals(for: "stock1").map(\.job), ["Freight Processor"])

        // Saving one team leaves the others alone; no goals at all isn't kept.
        CoverageGoalsStore.save([], for: "stock1", defaults: target)
        XCTAssertEqual(CoverageGoalsStore.goals(for: "cap2", defaults: target).count, 2)
        CoverageGoalsStore.save(CoverageGoals(), defaults: source)
        XCTAssertNil(source.string(forKey: SettingsKey.coverageGoals))

        BackupService.deleteEverything(in: context, defaults: target, backupsFolder: nil, photosFolder: nil)
        XCTAssertTrue(CoverageGoalsStore.load(defaults: target).isEmpty)
    }
}
