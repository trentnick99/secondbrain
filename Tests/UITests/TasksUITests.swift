import XCTest

/// Undo after completing, and Select for moving several tasks (safety items stay unless you choose).
extension SecondBrainUITests {
    /// Opens Tasks › Today. The chip reads "Today 7" when there's work due.
    private func openTodayTasks() {
        app.tabBars.buttons["Tasks"].tap()
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        today.tap()
    }

    func testCompletingATaskCanBeUndone() throws {
        openTodayTasks()
        let row = element(containing: "Reprint missing shelf labels")
        XCTAssertTrue(scrollTo(row), "The sample task is due today")
        bringAboveBottomBar(row)
        row.swipeRight()
        let complete = app.buttons["Complete"].firstMatch
        if complete.waitForExistence(timeout: 2) && complete.isHittable { complete.tap() }

        let undo = app.buttons["undoToastButton"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "Completing offers Undo")
        undo.tap()
        XCTAssertTrue(scrollTo(element(containing: "Reprint missing shelf labels")), "Undo puts it back on Today")
    }

    func testSelectingSeveralTasksKeepsSafetyItemsUnlessYouChoose() throws {
        openTodayTasks()
        let select = app.buttons["taskSelectButton"].firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        select.tap()
        let all = app.buttons["Select all"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 5))
        all.tap()

        let move = app.buttons["bulkMoveMenu"].firstMatch
        XCTAssertTrue(move.waitForExistence(timeout: 5))
        move.tap()
        let tomorrow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow ·")).firstMatch
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 5), "Each choice shows its date")
        tomorrow.tap()

        let keepSafety = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "keep safety items")).firstMatch
        XCTAssertTrue(keepSafety.waitForExistence(timeout: 5), "It asks, and offers to leave safety items where they are")
        keepSafety.tap()

        XCTAssertTrue(app.buttons["undoToastButton"].firstMatch.waitForExistence(timeout: 5), "Moving several offers Undo")
        XCTAssertTrue(scrollTo(element(containing: "Wet floor by the dairy cooler"), up: true), "The safety item stays on Today")
        let moved = element(containing: "Reprint missing shelf labels")
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: moved)
        waitForExpectations(timeout: 10)
    }
}
