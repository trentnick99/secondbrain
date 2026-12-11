import XCTest

/// Shout-outs: typed in the huddle, checked, and kept in the shout-out log; once the log has some,
/// the huddle points out who on today's team is due one.
extension SecondBrainUITests {
    func testHuddleShoutOutsAreSavedToTheLog() throws {
        tapTool("huddle")
        XCTAssertTrue(app.navigationBars["Huddle"].waitForExistence(timeout: 5))
        let shout = app.descendants(matching: .any).matching(identifier: "huddleShoutOuts").firstMatch
        XCTAssertTrue(scrollTo(shout), "Shout-outs can be typed")
        shout.tap()
        shout.typeText("Tasha - crushed the truck")
        hideKeyboard()

        let save = app.buttons["huddleSaveShoutOuts"].firstMatch
        XCTAssertTrue(scrollTo(save), "Typed shout-outs can be saved to the log")
        if !save.isHittable { app.swipeUp() }
        save.tap()
        let confirm = app.buttons["shoutOutSaveButton"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "They're checked before anything is saved")
        confirm.tap()

        let log = app.buttons["huddleShoutOutLog"].firstMatch
        XCTAssertTrue(scrollTo(log))
        if !log.isHittable { app.swipeUp() }
        log.tap()
        XCTAssertTrue(element(containing: "Crushed the truck").waitForExistence(timeout: 5), "It's in the shout-out log")
        XCTAssertTrue(element(containing: "Tasha Green").exists, "Her full name from today's team is used")
    }

    func testShoutOutLogPointsOutWhoIsDueOne() throws {
        openMoreTool("Shout-outs")
        let add = app.buttons["addShoutOut"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let name = app.descendants(matching: .any).matching(identifier: "shoutOutName").firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Priya")
        let why = app.descendants(matching: .any).matching(identifier: "shoutOutWhy").firstMatch
        why.tap()
        why.typeText("Covered two lunches")
        app.buttons["shoutOutAddSave"].firstMatch.tap()
        XCTAssertTrue(element(containing: "Covered two lunches").waitForExistence(timeout: 5), "It's listed in the log")

        // Back to Home, then the huddle: today's team without a shout-out is suggested; call-offs aren't.
        let back = app.navigationBars["Shout-outs"].buttons["More tools"]
        (back.exists ? back : app.navigationBars.buttons.element(boundBy: 0)).tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        tapTool("huddle")
        let nudges = app.descendants(matching: .any).matching(identifier: "huddleShoutOutNudges").firstMatch
        XCTAssertTrue(scrollTo(nudges), "People working today who are due a shout-out are suggested")
        XCTAssertTrue(app.buttons["Tasha Green"].exists)
        XCTAssertFalse(element(containing: "Rosa Diaz").exists, "Who called off isn't suggested")
    }
}
