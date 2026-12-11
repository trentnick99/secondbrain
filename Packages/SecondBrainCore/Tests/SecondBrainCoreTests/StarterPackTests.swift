import XCTest
@testable import SecondBrainCore

final class StarterPackTests: XCTestCase {
    func testEveryPackHasJobsTasksAndRoutines() {
        XCTAssertGreaterThanOrEqual(StarterPacks.all.count, 6)
        for pack in StarterPacks.all {
            XCTAssertFalse(pack.jobs.isEmpty, pack.title)
            XCTAssertFalse(pack.summary.isEmpty, pack.title)
            XCTAssertFalse(pack.routines(for: .coach).isEmpty, "\(pack.title) has routines")
            XCTAssertFalse(pack.routines(for: .teamLead).isEmpty, "\(pack.title) has routines for team leads")
            XCTAssertTrue(pack.routines(for: .storeManager).allSatisfy { $0.area == pack.area },
                          "A store manager browsing gets just the area's routines")
            for job in pack.jobs {
                XCTAssertGreaterThanOrEqual(job.tasks.count, 3, job.job)
                for star in job.everyDay {
                    XCTAssertTrue(job.tasks.contains(star), "\(job.job): every-day \(star) is one of its tasks")
                }
            }
            XCTAssertTrue(pack.jobs.contains { StoreRole.infer(from: $0.job) == .teamLead }, "\(pack.title) has a TL job")
        }
    }

    func testTheCommonAreasAreCovered() {
        for area in ["Stocking", "Overnight", "Food", "Fresh", StoreAreas.generalMerchandise, "Front End", "Digital (OPD)"] {
            XCTAssertNotNil(StarterPacks.pack(for: area), area)
        }
        XCTAssertEqual(StarterPacks.pack(for: "Food")?.title, "Food & Consumables")
        XCTAssertEqual(StarterPacks.pack(for: "Digital (OPD)")?.title, "Digital & Pickup")
    }

    func testJobsBelongToTheirAreaAndTeams() {
        for pack in StarterPacks.all {
            XCTAssertTrue(StoreAreas.all.contains(pack.area), pack.area)
            let teamIDs = Set(PlannerTeam.catalog(for: pack.area).map(\.id))
            for job in pack.jobs {
                XCTAssertEqual(StoreAreas.area(forTitle: job.job), pack.area,
                               "\(job.job) reads as \(pack.area), the way screenshot imports file it")
                if let team = job.team {
                    XCTAssertTrue(teamIDs.contains(team), "\(job.job)'s team \(team) is one of \(pack.area)'s Planner teams")
                    XCTAssertNotNil(job.teamName)
                }
                let expected: StoreRole = job.job.hasSuffix(" TL") ? .teamLead : .associate
                XCTAssertEqual(StoreRole.infer(from: job.job), expected, "\(job.job) groups with \(expected.pluralTitle)")
                XCTAssertFalse(job.job.contains("("), "Key tasks by job drops anything in brackets")
            }
        }
        XCTAssertEqual(StarterPacks.pack(for: "Stocking")?.jobs.first { $0.job == "Stocking 2 TA" }?.teamName, "CAP 2")
    }

    func testNoDuplicatesAnywhere() {
        let areas = StarterPacks.all.map(\.area)
        XCTAssertEqual(areas.count, Set(areas).count)
        let jobs = StarterPacks.all.flatMap(\.jobs).map(\.id)
        XCTAssertEqual(jobs.count, Set(jobs).count, "Each job is in one pack only")
        for job in StarterPacks.all.flatMap(\.jobs) {
            let keys = job.tasks.map(StarterPacks.normalizedTask)
            XCTAssertEqual(keys.count, Set(keys).count, "\(job.job) lists each task once")
        }
        for pack in StarterPacks.all {
            let ids = pack.routines(for: .coach).map(\.id)
            XCTAssertEqual(ids.count, Set(ids).count, pack.title)
        }
    }

    func testTasksAreShortGenericAndSafeToKeep() {
        let plain = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: " &-,.:'"))
        for pack in StarterPacks.all {
            for text in [pack.title, pack.summary] + pack.jobs.flatMap({ [$0.job] + $0.tasks }) {
                XCTAssertNil(SensitiveContent.check(text), "\(text) needs no privacy nudge")
                XCTAssertTrue(text.unicodeScalars.allSatisfy(plain.contains), "\(text) is plain words, no codes or symbols")
            }
            for task in pack.jobs.flatMap(\.tasks) {
                XCTAssertFalse(task.contains("/"), "\(task): assignments are joined with slashes")
                XCTAssertLessThanOrEqual(task.count, 24, "\(task) fits on a chip")
            }
        }
    }

    func testPacksForARole() {
        XCTAssertEqual(StarterPacks.packs(for: UserRole(role: .coach, areas: ["Food"])).map(\.area), ["Food"])
        XCTAssertEqual(StarterPacks.packs(for: UserRole(role: .teamLead, areas: ["Stocking", "Seasonal", "Electronics"])).map(\.area),
                       ["Stocking", StoreAreas.generalMerchandise], "Departments roll up to their area, once")
        XCTAssertEqual(StarterPacks.packs(for: UserRole(role: .storeManager)).count, StarterPacks.all.count)
        XCTAssertTrue(StarterPacks.packs(for: nil).isEmpty)
        XCTAssertTrue(StarterPacks.packs(for: UserRole(role: .coach, areas: ["Asset Protection"])).isEmpty)
        XCTAssertEqual(StarterPacks.pack(for: "Dairy")?.area, "Food")
    }

    func testMergingAddsOnlyWhatsMissing() throws {
        let stocking = try XCTUnwrap(StarterPacks.pack(for: "Stocking"))
        let mine = [JobKeyTasks(job: "STOCKING 2  TA", tasks: ["throw  TRUCK", "Pull", "Price changes"], everyDay: ["Pull"])]
        XCTAssertEqual(StarterPacks.missingTasks(try XCTUnwrap(stocking.jobs.first { $0.job == "Stocking 2 TA" }), in: mine),
                       ["Breakdown", "Zone", "Bins", "Bale cardboard"])

        let merge = StarterPacks.merging(stocking.jobs, into: mine)
        let cap2 = try XCTUnwrap(JobKeyTasks.list(for: "Stocking 2 TA", in: merge.lists))
        XCTAssertEqual(cap2.job, "STOCKING 2  TA", "Your spelling of the job is kept")
        XCTAssertEqual(cap2.id, mine[0].id)
        XCTAssertEqual(cap2.tasks, ["throw  TRUCK", "Pull", "Price changes", "Breakdown", "Zone", "Bins", "Bale cardboard"],
                       "Your tasks and order stay; only missing ones are added")
        XCTAssertEqual(cap2.everyDay, ["Pull", "Zone"], "Stars come only with tasks the pack added")
        XCTAssertEqual(merge.addedJobs, 3)
        XCTAssertEqual(merge.addedTasks, 4 + stocking.jobs.filter { $0.job != "Stocking 2 TA" }.map(\.tasks.count).reduce(0, +))
        XCTAssertEqual(merge.lists.count, 4)
        XCTAssertEqual(JobKeyTasks.list(for: "Unloader TA", in: merge.lists)?.everyDay, ["Unload truck"])

        let again = StarterPacks.merging(stocking.jobs, into: merge.lists)
        XCTAssertEqual(again.addedTasks, 0, "Running it twice adds nothing")
        XCTAssertEqual(again.addedJobs, 0)
        XCTAssertEqual(again.lists, merge.lists)
    }

    func testMergingOnlyWhatYouPicked() throws {
        let fresh = try XCTUnwrap(StarterPacks.pack(for: "Fresh"))
        let produce = try XCTUnwrap(fresh.jobs.first { $0.job == "Produce TA" })
        let picked = produce.keeping(["cull and rotate", "Wet rack"])
        XCTAssertEqual(picked.tasks, ["Cull and rotate", "Wet rack"])
        let merge = StarterPacks.merging([picked, fresh.jobs[1].keeping([])], into: [])
        XCTAssertEqual(merge.lists.map(\.job), ["Produce TA"], "A job with nothing picked isn't added empty")
        XCTAssertEqual(merge.lists.first?.everyDay, ["Cull and rotate"])
        XCTAssertEqual(merge.addedTasks, 2)
    }

    func testMergingTidiesSlashesAndBlanks() {
        let odd = StarterJob(job: "Mods crew", tasks: ["Price change / signs", "  ", "price change - signs", "Mods"])
        let merge = StarterPacks.merging([odd], into: [])
        XCTAssertEqual(merge.lists.first?.tasks, ["Price change - signs", "Mods"])
    }

    func testRoutinesAlreadyAddedAreLeftOut() throws {
        let food = try XCTUnwrap(StarterPacks.pack(for: "Food")).routines(for: .coach)
        XCTAssertTrue(food.contains { $0.id == "food.dates" })
        let missing = StarterPacks.missingRoutines(food, existingTitles: ["  date CODE checks and rotation "],
                                                   addedIDs: ["coach.huddle"])
        XCTAssertFalse(missing.contains { $0.id == "food.dates" }, "Same title as a recurring task you have")
        XCTAssertFalse(missing.contains { $0.id == "coach.huddle" }, "Added from Suggested routines")
        XCTAssertEqual(missing.count, food.count - 2)
    }
}

final class RenamedRoutineTests: XCTestCase {
    func testARoutineAddedUnderItsOldIDIsNotOfferedAgain() {
        XCTAssertEqual(RolePlaybook.currentIDs(["stock.vizpick", "stock.other"]), ["stock.picklist", "stock.other"])
        let routine = RoutineSuggestion(id: "stock.picklist", title: "Pick list and topstock progress check",
                                        recurrence: .daily, category: .freight, area: nil)
        let missing = StarterPacks.missingRoutines([routine], existingTitles: [],
                                                   addedIDs: RolePlaybook.currentIDs(["stock.vizpick"]))
        XCTAssertTrue(missing.isEmpty)
    }
}
