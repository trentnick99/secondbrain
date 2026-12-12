import XCTest

/// Your own start-of-shift steps, edited from Settings › Display (the card on Home only shows near
/// the shift's start, so these tests don't depend on the clock).
extension SecondBrainUITests {
    /// Settings › Display › Start-of-shift steps.
    private func openShiftSteps() {
        let settings = app.buttons["settingsButton"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let row = app.buttons["settingsShiftSteps"].firstMatch
        XCTAssertTrue(scrollTo(row, tries: 10), "Start-of-shift steps are in Settings › Display")
        row.tap()
        XCTAssertTrue(app.navigationBars["Start-of-shift steps"].waitForExistence(timeout: 5))
    }

    /// A button by its label (some of these buttons also have an identifier).
    private func button(labeled label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    func testOwnStartOfShiftStepsCanBeAddedAndHidden() throws {
        openShiftSteps()
        XCTAssertTrue(app.buttons["shiftStepRow-team"].waitForExistence(timeout: 5), "Starts with the built-in steps")
        XCTAssertTrue(element(containing: "Walk the floor").exists)

        let field = app.textFields["shiftStepsNewField"].firstMatch
        XCTAssertTrue(scrollTo(field))
        field.tap()
        field.typeText("Count the registers\n")
        hideKeyboard()
        XCTAssertTrue(scrollTo(element(containing: "Count the registers"), up: true), "Your own step is on the list")
        XCTAssertTrue(element(containing: "You tick this one").exists, "Your own steps are ticked by hand")

        let hide = app.buttons["shiftStepVisibility-walk"].firstMatch
        XCTAssertTrue(scrollTo(hide, up: true))
        hide.tap()
        XCTAssertTrue(button(labeled: "Show Walk the floor").waitForExistence(timeout: 5), "A built-in step can be hidden")

        // Leave and come back: the list is kept.
        app.navigationBars["Start-of-shift steps"].buttons.element(boundBy: 0).tap()
        let row = app.buttons["settingsShiftSteps"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(button(labeled: "Show Walk the floor").waitForExistence(timeout: 5))
        XCTAssertTrue(scrollTo(element(containing: "Count the registers")))
    }

    func testStartOfShiftSuggestionsFollowYourAreaAndCanBeUndone() throws {
        app.terminate()
        app.launchArguments = ["-uiTesting", "-sampleData", "-gmRole"]
        app.launch()
        openShiftSteps()

        let suggestion = button(labeled: "Check endcaps and displays")
        XCTAssertTrue(scrollTo(suggestion), "A GM coach gets GM suggestions (this one is only suggested for GM)")
        suggestion.tap()
        XCTAssertTrue(scrollTo(element(containing: "You tick this one"), up: true), "Added with one tap")

        // Going back to the four built-in steps asks first.
        let reset = app.buttons["shiftStepsReset"].firstMatch
        XCTAssertTrue(scrollTo(reset))
        reset.tap()
        let confirm = button(labeled: "Go back to built-in steps")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                             object: element(containing: "You tick this one"))
        wait(for: [gone], timeout: 5)
        XCTAssertTrue(button(labeled: "Check endcaps and displays").exists || scrollTo(button(labeled: "Check endcaps and displays")),
                      "It's suggested again")
    }
}
