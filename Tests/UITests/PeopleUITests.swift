import XCTest

/// Getting another coach or team lead started, and people on a busy shift: a starter pack for your
/// area, and a quick follow-up from a person's page with the "last talked" glance.
extension SecondBrainUITests {
    func testStarterPackAddsKeyTasksForYourArea() throws {
        app.terminate()
        app.launchArguments = ["-uiTesting", "-sampleData", "-gmRole"]
        app.launch()

        let settings = app.buttons["settingsButton"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        let role = app.buttons["roleSettingsRow"].firstMatch
        XCTAssertTrue(scrollTo(role, tries: 8), "Your role is in Settings")
        role.tap()
        let link = app.buttons["starterPackLink"].firstMatch
        XCTAssertTrue(scrollTo(link, tries: 12), "The starter pack is on Your role")
        link.tap()

        XCTAssertTrue(app.buttons["starterTask-GM TA-Work freight"].firstMatch.waitForExistence(timeout: 5),
                      "A GM coach sees the GM pack")
        XCTAssertEqual(app.buttons["starterTask-GM TA-Work freight"].firstMatch.value as? String, "Selected",
                       "Key tasks start ticked")
        let clearance = app.buttons["starterTask-Seasonal TA-Clearance"].firstMatch
        XCTAssertTrue(scrollTo(clearance), "Each key task has a checkbox")
        clearance.tap()
        XCTAssertEqual(clearance.value as? String, "Not selected", "Untick what doesn't fit")

        let add = app.buttons["starterPackAdd"].firstMatch
        XCTAssertTrue(scrollTo(add, tries: 10))
        add.tap()
        let confirm = app.buttons["starterPackConfirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "It asks first")
        confirm.tap()
        let result = app.descendants(matching: .any)["starterPackResult"].firstMatch
        // iOS 26 shows the question as a popover; if the first tap landed while it was still animating, tap again.
        if !result.waitForExistence(timeout: 4), confirm.exists, confirm.isHittable { confirm.tap() }
        XCTAssertTrue(scrollTo(result), "Says what was added")
        XCTAssertTrue(scrollTo(app.buttons["starterTask-Seasonal TA-Features"].firstMatch, up: true, tries: 10))
        XCTAssertEqual(app.buttons["starterTask-Seasonal TA-Features"].firstMatch.value as? String, "Already added",
                       "What you added shows as added, so it can't be added twice")
        XCTAssertEqual(app.buttons["starterTask-Seasonal TA-Clearance"].firstMatch.value as? String, "Not selected",
                       "What you unticked wasn't added")
    }

    func testQuickFollowUpFromAPersonsPage() throws {
        app.tabBars.buttons["Associates"].tap()
        let people = app.buttons["People"].firstMatch
        XCTAssertTrue(people.waitForExistence(timeout: 5))
        people.tap()
        XCTAssertTrue(scrollTo(element(containing: "Talked 2 days ago")), "Each person shows when you last talked")

        let priya = element(containing: "Priya Shah")
        XCTAssertTrue(scrollTo(priya))
        priya.tap()
        let field = app.descendants(matching: .any).matching(identifier: "quickFollowUpField").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "A quick follow-up is right on her page")
        field.tap()
        field.typeText("Bring her the new vest sizes")
        hideKeyboard()
        let add = app.buttons["quickFollowUpAdd"].firstMatch
        XCTAssertTrue(scrollTo(add))
        add.tap()

        XCTAssertTrue(scrollTo(element(containing: "Bring her the new vest sizes")), "It's in her open follow-ups")
        XCTAssertFalse(element(containing: "Talked today").exists, "Typing what you owe someone isn't logged as a talk")
    }
}
