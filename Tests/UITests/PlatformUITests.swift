import XCTest

/// Share your setup: Settings lists what would go in the file (the sample job and routine), each
/// with a checkbox, says what's never included, and offers the share button and adding a setup.
extension SecondBrainUITests {
    func testShareYourSetupListsWhatGoesInTheFile() throws {
        let settings = app.buttons["settingsButton"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))

        let row = app.buttons["shareSetupRow"].firstMatch
        XCTAssertTrue(scrollTo(row, tries: 12), "Share your setup is in Settings")
        if !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.navigationBars["Share your setup"].waitForExistence(timeout: 5))

        let job = app.buttons["shareSetupItem-Stocking 2 TA"].firstMatch
        XCTAssertTrue(scrollTo(job), "The sample job's key tasks can be shared")
        XCTAssertTrue(job.isSelected, "It starts ticked")
        job.tap()
        XCTAssertFalse(job.isSelected, "Tapping unticks it")
        job.tap()
        XCTAssertTrue(app.buttons["shareSetupItem-Review safety observations"].firstMatch.exists
                      || scrollTo(app.buttons["shareSetupItem-Review safety observations"].firstMatch),
                      "The sample repeating task can be shared")

        XCTAssertTrue(scrollTo(app.buttons["shareSetupButton"].firstMatch), "The file can be shared")
        XCTAssertTrue(scrollTo(element(containing: "Never included")), "It says what never goes in the file")
        XCTAssertTrue(scrollTo(app.buttons["importSetupButton"].firstMatch), "A setup from someone else can be added")
    }
}
