import XCTest

/// The Planner on a busy shift: who can run what, covering a call-off, giving one task to several
/// people, and closing out in one tap.
extension SecondBrainUITests {
    func testWhoCanRunWhatHelpsCoverACallOff() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()

        // Mark Marcus as able to run the TL job.
        let more = app.buttons["teamMore"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let board = app.buttons["Who can run what"].firstMatch
        XCTAssertTrue(board.waitForExistence(timeout: 5))
        board.tap()
        let marcusTL = app.buttons["canRun-Marcus Lee-Stocking 2 TL"].firstMatch
        XCTAssertTrue(scrollTo(marcusTL), "Each person's jobs to tap")
        marcusTL.tap()
        XCTAssertEqual(marcusTL.value as? String, "Marked")
        app.buttons["canRunDone"].firstMatch.tap()

        // Marcus calls off: his work is offered to the others.
        let marcus = app.descendants(matching: .any)["teamPerson-Marcus Lee"].firstMatch
        XCTAssertTrue(scrollTo(marcus))
        marcus.swipeRight()
        let callOff = app.buttons["Call-off"].firstMatch
        let give = app.buttons["coverGive"].firstMatch
        // A full swipe marks it right away; only tap the button if the sheet didn't come up.
        if !give.waitForExistence(timeout: 2), callOff.exists, callOff.isHittable { callOff.tap() }
        XCTAssertTrue(give.waitForExistence(timeout: 5), "Who can pick up Marcus's work")
        XCTAssertTrue(app.descendants(matching: .any)["coverPiece-Process"].exists, "No one else has Process")
        XCTAssertFalse(app.descendants(matching: .any)["coverPiece-Pull"].exists, "Pull is Tasha's and Dev's already")
        give.tap()

        XCTAssertTrue(scrollTo(element(containing: "No one working can run Stocking 2 TL"), up: true),
                      "Heads up: no one else is marked for the TL job")
    }

    func testGivingOneTaskToSeveralAndClosingOutInOneTap() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()
        XCTAssertTrue(element(containing: "No one on Zone").waitForExistence(timeout: 5))

        let more = app.buttons["teamMore"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let several = app.buttons["Give a task to several…"].firstMatch
        XCTAssertTrue(several.waitForExistence(timeout: 5))
        several.tap()
        let zone = app.buttons["giveSeveralChip-Zone"].firstMatch
        XCTAssertTrue(zone.waitForExistence(timeout: 5), "The team's key tasks to pick from")
        zone.tap()
        app.buttons["giveSeveralEveryone"].firstMatch.tap()
        let apply = app.buttons["giveSeveralApply"].firstMatch
        XCTAssertEqual(apply.label, "Give to 3", "Everyone working; Rosa called off")
        apply.tap()
        // The toast can come and go on a slow simulator; the Heads up line going away is what lasts.
        _ = element(containing: "Gave Zone to 3 people").waitForExistence(timeout: 3)
        XCTAssertFalse(element(containing: "No one on Zone").waitForExistence(timeout: 2), "Zone is covered now")

        let closeOut = app.buttons["teamCloseOut"].firstMatch
        XCTAssertTrue(scrollTo(closeOut))
        closeOut.tap()
        let everyone = app.buttons["closeOutEveryone"].firstMatch
        XCTAssertTrue(everyone.waitForExistence(timeout: 5))
        everyone.tap()
        app.buttons["closeOutSave"].firstMatch.tap()
        let closed = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "everything got done")).firstMatch
        XCTAssertTrue(scrollTo(closed), "Closed out with everything done")
    }
}
