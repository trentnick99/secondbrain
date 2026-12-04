import XCTest
@testable import SecondBrainCore

final class PlannerTeamsTests: XCTestCase {
    func testTeamsFollowTheRole() {
        XCTAssertEqual(PlannerTeam.defaults(for: nil).map(\.name), ["Stock 1", "CAP 2"], "No role yet: Stock 1 and CAP 2")
        XCTAssertEqual(PlannerTeam.defaults(for: UserRole(role: .coach, areas: ["Stocking"])).map(\.id), ["stock1", "cap2"])

        let gm = PlannerTeam.defaults(for: UserRole(role: .coach, areas: [StoreAreas.generalMerchandise]))
        XCTAssertEqual(gm.map(\.name), ["Seasonal", "Electronics", "Toys", "Home", "Hardware", "Sporting Goods",
                                         "Lawn & Garden", "Crafts & Stationery"])
        XCTAssertTrue(gm.allSatisfy { $0.area == StoreAreas.generalMerchandise })
        XCTAssertEqual(UserRole(role: .coach, areas: [StoreAreas.generalMerchandise]).title, "GM Coach")

        let two = PlannerTeam.defaults(for: UserRole(role: .coach, areas: ["Fresh", "Stocking", "Seasonal"]))
        XCTAssertEqual(two.map(\.name), ["Produce", "Meat & Seafood", "Deli", "Bakery", "Stock 1", "CAP 2"],
                       "Each area in order; an extra department doesn't add a team")

        let manager = PlannerTeam.defaults(for: UserRole(role: .storeManager))
        XCTAssertEqual(manager.prefix(3).map(\.name), ["Stock 1", "CAP 2", "Overnight"])
        XCTAssertTrue(manager.contains { $0.name == "GM" })
        XCTAssertEqual(Set(manager.map(\.id)).count, manager.count, "Ids are unique")

        XCTAssertEqual(PlannerTeam.defaults(for: UserRole(role: .coach, areas: ["Seasonal"])).map(\.id), ["stock1", "cap2"],
                       "Nothing matches: Stock 1 and CAP 2")
    }

    func testBuiltInTeamsAndOldPlans() throws {
        XCTAssertEqual(PlanTeam.stock1.title, "Stock 1")
        XCTAssertEqual(PlanTeam.cap2.subtitle, "Also called Stock 2")
        XCTAssertEqual(PlanTeam(rawValue: "produce").title, "Produce")
        XCTAssertEqual(PlanTeam(rawValue: "t-12345678").title, "t-12345678")
        XCTAssertEqual(PlannerTeam.builtIn("overnight")?.hours, .overnight)
        XCTAssertEqual(PlannerTeam.builtIn("area-fresh")?.name, "Fresh")
        XCTAssertTrue(PlannerTeam.newID().hasPrefix("t-"))

        // Plans saved when the team was a fixed choice still open.
        let old = #"{"day":"2026-12-01","team":"cap2","people":[],"blocks":[]}"#
        let decoded = try JSONDecoder().decode(TeamDayPlan.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.team, .cap2)
        XCTAssertEqual(decoded.key, "2026-12-01|cap2")
        let json = String(decoding: try JSONEncoder().encode(TeamDayPlan(day: "2026-12-01", team: PlanTeam(rawValue: "toys"))), as: UTF8.self)
        XCTAssertTrue(json.contains(#""team":"toys""#), json)
        XCTAssertTrue(TeamDayPlan(day: "2026-12-01", team: .cap2).shareText(dateTitle: "Tue", teamName: "Evening crew").hasPrefix("Evening crew · Tue"))
    }

    func testTimesWithoutAMPMFollowTheTeamsHours() {
        func shift(_ line: String, _ hours: TeamHours?) -> (Int, Int)? {
            ScheduleScreenshot.parse(lines: ["Robin Vale", line], hours: hours).first.map { ($0.start, $0.end) }
        }
        XCTAssertEqual(shift("6:00 - 3:00", .day).map { [$0.0, $0.1] }, [6 * 60, 15 * 60])
        XCTAssertEqual(shift("2:00 - 11:00", .evening).map { [$0.0, $0.1] }, [14 * 60, 23 * 60])
        XCTAssertEqual(shift("10:00 - 7:00", .overnight).map { [$0.0, $0.1] }, [22 * 60, 31 * 60], "10 PM to 7 AM")
        XCTAssertEqual(shift("12:00 - 9:00", .overnight).map { [$0.0, $0.1] }, [24 * 60, 33 * 60], "Midnight to 9 AM")
        XCTAssertEqual(shift("9:00 - 6:00", .varies).map { [$0.0, $0.1] }, [9 * 60, 18 * 60])
        XCTAssertEqual(shift("6:00 - 3:00", nil).map { [$0.0, $0.1] }, [18 * 60, 27 * 60], "Unknown: 6 reads as evening, as before")
        // The team's own hours are used when none are given.
        XCTAssertEqual(ScheduleScreenshot.parse(lines: ["Robin Vale", "10:00 - 7:00"], team: PlanTeam(rawValue: "overnight")).first?.start,
                       22 * 60)
    }

    func testAreasFromJobTitles() {
        XCTAssertEqual(StoreAreas.area(forTitle: "Stocking 1 TA"), "Stocking")
        XCTAssertEqual(StoreAreas.area(forTitle: "CAP 2 TL"), "Stocking")
        XCTAssertEqual(StoreAreas.area(forTitle: "Overnight Stocking TA"), "Overnight")
        XCTAssertEqual(StoreAreas.area(forTitle: "Produce TA"), "Fresh")
        XCTAssertEqual(StoreAreas.area(forTitle: "GM TL"), StoreAreas.generalMerchandise)
        XCTAssertEqual(StoreAreas.area(forTitle: "Electronics TA"), StoreAreas.generalMerchandise)
        XCTAssertEqual(StoreAreas.area(forTitle: "Cashier"), "Front End")
        XCTAssertEqual(StoreAreas.area(forTitle: "AP Associate"), "Asset Protection")
        XCTAssertEqual(StoreAreas.area(forTitle: "Personal Shopper"), "Digital (OPD)")
        XCTAssertNil(StoreAreas.area(forTitle: "Team Lead"))
        XCTAssertNil(StoreAreas.area(forTitle: ""))
        XCTAssertEqual(StoreAreas.area(for: "Toys"), StoreAreas.generalMerchandise)
        XCTAssertTrue(UserRole(role: .coach, areas: [StoreAreas.generalMerchandise]).covers("Electronics"))
        XCTAssertFalse(UserRole(role: .coach, areas: ["Stocking"]).covers("Electronics"))
    }

    /// Everyone on a Schedule screen, laid out like the real one, with made-up names.
    func testEveryoneOnAScreenshotWithTheirTitles() {
        let lines = ["Fresh Day Schedule", "Today", "Tomorrow", "Wednesday, Dec 2",
                     "e Robin A Vale", "Produce TA", "Absent >",
                     "• Morgan E Quill", "5:00am - 2:00pm >", "Bakery TA",
                     "• Jordan D Fenn", "Deli TL 6:00am - 3:00pm >",
                     "• Sky Q Moss 6:00am - 3:00pm >", "Fresh Coach",
                     "o Parker L Dune", "Meat ta", "Not scheduled >",
                     "o Reese Bloom", "Cashier", "Not scheduled",
                     "• Morgan E Quill", "Produce TA"]
        let people = ScheduleScreenshot.people(lines: lines)
        XCTAssertEqual(people.map(\.name), ["Robin A Vale", "Morgan E Quill", "Jordan D Fenn", "Sky Q Moss", "Parker L Dune", "Reese Bloom"],
                       "With or without a shift, each once")
        XCTAssertEqual(people.map(\.job), ["Produce TA", "Bakery TA", "Deli TL", "Fresh Coach", "Meat ta", "Cashier"])

        let roster = ["Roster", "ASH", "Avery S Hart", "GM TA", "7:00am - 4:00pm", "Message",
                      "DQF", "Devon Q Fox", "ELECTRONICS TL", "Message", "Search name"]
        XCTAssertEqual(ScheduleScreenshot.people(lines: roster).map(\.job), ["GM TA", "Electronics TL"])
    }
}
