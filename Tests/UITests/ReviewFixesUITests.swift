import XCTest

extension SecondBrainUITests {
    func testCaptureAsksBeforeDiscardingTypedText() throws {
        tapTool("capture")
        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Check the bale room")
        app.buttons["Cancel"].firstMatch.tap()
        let keep = app.buttons["Keep editing"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 3), "Cancel asks first when something's typed")
        keep.tap()
        XCTAssertTrue((captureField.value as? String)?.contains("Check the bale room") == true, "The text is still there")

        app.buttons["Cancel"].firstMatch.tap()
        let discard = app.buttons["Discard"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 3))
        discard.tap()
        XCTAssertFalse(captureField.waitForExistence(timeout: 2), "Discard closes Capture")
    }
}
