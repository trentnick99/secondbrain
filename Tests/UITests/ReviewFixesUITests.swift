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
        // The sheet slides away, so wait for the field to be gone rather than checking right away.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: captureField)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "Discard closes Capture")
    }
}
