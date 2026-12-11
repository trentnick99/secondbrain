import XCTest

extension SecondBrainUITests {
    func testCaptureAsksBeforeDiscardingTypedText() throws {
        tapTool("capture")
        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Check the bale room")
        app.buttons["Cancel"].firstMatch.tap()
        // iOS 26 shows the question as a popover from the button: "Keep editing" is tapping outside it,
        // so the test checks for Discard, which is always there.
        let discard = app.buttons["Discard"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 3), "Cancel asks first when something's typed")
        discard.tap()
        XCTAssertFalse(captureField.waitForExistence(timeout: 2), "Discard closes Capture")
    }
}
