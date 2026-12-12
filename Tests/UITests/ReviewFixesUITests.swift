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
        // The popover slides in; wait until it can be tapped, and tap again if the first tap was too early.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: discard)
        _ = XCTWaiter().wait(for: [ready], timeout: 3)
        discard.tap()
        if discard.waitForExistence(timeout: 1.5), discard.isHittable { discard.tap() }
        // The sheet slides away, so wait for the field to be gone rather than checking right away.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: captureField)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "Discard closes Capture")
    }
}
