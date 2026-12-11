import XCTest
@testable import SecondBrain

/// Opening something from outside (a notification, widget or Siri) never throws away typed work.
@MainActor
final class NavigationTests: XCTestCase {
    func testAnOutsideRouteWaitsWhileASheetHasUnsavedWork() {
        let router = AppRouter()
        router.open(.capture(nil))
        router.unsavedWork.insert("capture")
        let id = UUID()

        router.open(.task(id))
        XCTAssertEqual(router.sheet, .capture, "Quick Capture stays open with its text")
        XCTAssertEqual(router.heldRoute, .task(id), "The task waits")

        router.sheet = nil          // the person saves or discards and the sheet closes
        router.sheetDidDismiss()
        XCTAssertEqual(router.sheet, .task(id), "Then the task opens")
        XCTAssertNil(router.heldRoute)
        XCTAssertTrue(router.unsavedWork.isEmpty)
    }

    func testRoutesStillReplaceASheetWithNothingUnsaved() {
        let router = AppRouter()
        router.open(.huddle)
        let id = UUID()
        router.open(.task(id))
        XCTAssertEqual(router.sheet, .task(id))
        XCTAssertNil(router.heldRoute)
    }

    func testNotNowDropsWhatWasWaiting() {
        let router = AppRouter()
        router.open(.importNotes(nil))
        router.unsavedWork.insert("importNotes")
        router.open(.settings)
        XCTAssertEqual(router.heldRoute, .settings)
        router.heldRoute = nil      // "Not now" on the banner
        router.sheet = nil
        router.sheetDidDismiss()
        XCTAssertNil(router.sheet, "Nothing opens after closing")
    }

    func testEveryRouteHasAWaitingTitle() {
        let routes: [Route] = [.tab(.planner), .capture(nil), .task(UUID()), .shift, .planner, .weeklyReview, .settings,
                               .overdue, .storeTerms(nil), .seasonPlanner, .role, .routines, .importNotes(nil),
                               .standards(nil), .floorWalk, .huddle, .timeline]
        for route in routes { XCTAssertFalse(route.waitingTitle.isEmpty) }
        XCTAssertEqual(Route.planner.waitingTitle, "My day and week")
    }
}
