import XCTest

/// The Planner: coverage goals warn in Heads up and the week, and someone leaving early gets the rest
/// of their work offered to the others (with the goal it misses said at the top), then undone.
extension SecondBrainUITests {
    /// Adds a coverage goal for the team from More › Coverage goals.
    private func addCoverageGoal(chip: String? = nil, typed: String? = nil) {
        let add = app.buttons["goalAdd"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        if let chip {
            let button = app.buttons["goalJobChip-\(chip)"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5), "Your jobs to pick from")
            button.tap()
        }
        if let typed {
            let job = app.textFields["goalJob"].firstMatch
            XCTAssertTrue(job.waitForExistence(timeout: 5))
            job.tap()
            job.typeText(typed)
        }
        let save = app.buttons["goalSave"].firstMatch
        XCTAssertTrue(save.isEnabled)
        save.tap()
    }

    private func openCoverageGoals() {
        let more = app.buttons["teamMore"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let goals = app.buttons["Coverage goals"].firstMatch
        XCTAssertTrue(goals.waitForExistence(timeout: 5))
        goals.tap()
    }

    func testCoverageGoalsWarnInHeadsUpAndTheWeek() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()

        openCoverageGoals()
        addCoverageGoal(typed: "Unloader TA")
        XCTAssertTrue(app.descendants(matching: .any)["goal-Unloader TA"].waitForExistence(timeout: 5), "The goal is listed")
        app.buttons["goalsDone"].firstMatch.tap()

        // No one on the sample day is an Unloader TA.
        XCTAssertTrue(scrollTo(element(containing: "Unloader TA: 0 of 1 working"), up: true), "Heads up warns about the goal")
        XCTAssertTrue(scrollTo(element(containing: "Dev Kumar")), "Nobody's assignment changed")

        let more = app.buttons["teamMore"].firstMatch
        more.tap()
        let week = app.buttons["Week view"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        week.tap()
        XCTAssertTrue(app.navigationBars["Week"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Below goal: Unloader TA 0 of 1").waitForExistence(timeout: 5),
                      "Today's CAP 2 is marked short of the goal")
    }

    func testLeavingEarlyOffersTheRestOfTheirWorkAndCanBeUndone() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()

        // Marcus is the only TL; the team needs one.
        openCoverageGoals()
        addCoverageGoal(chip: "Stocking 2 TL")
        app.buttons["goalsDone"].firstMatch.tap()

        // Marcus left early: turn it on in his editor (the time starts at now).
        let marcus = app.descendants(matching: .any)["teamPerson-Marcus Lee"].firstMatch
        XCTAssertTrue(scrollTo(marcus))
        marcus.tap()
        let leftEarly = app.switches["teamPersonLeftEarly"].firstMatch
        XCTAssertTrue(scrollTo(leftEarly), "Left early can be marked on today's plan")
        var swipes = 0
        while !leftEarly.isHittable && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        let knob = leftEarly.switches.firstMatch
        (knob.exists ? knob : leftEarly).tap()
        if leftEarly.value as? String != "1" {
            leftEarly.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertEqual(leftEarly.value as? String, "1", "Left early is on")
        XCTAssertTrue(app.descendants(matching: .any)["teamPersonLeftAt"].waitForExistence(timeout: 5), "With the time they left")
        app.buttons["teamPersonSave"].firstMatch.tap()

        // The rest of his work is offered, with the goal it misses at the top.
        let give = app.buttons["coverGive"].firstMatch
        XCTAssertTrue(give.waitForExistence(timeout: 5), "Who can pick up the rest of Marcus's work")
        let note = app.descendants(matching: .any)["coverGoalNote"].firstMatch
        XCTAssertTrue(note.exists, "The cover sheet says the TL goal is missed")
        XCTAssertTrue(note.label.contains("Stocking 2 TL: 0 of 1 working"), note.label)
        XCTAssertTrue(app.descendants(matching: .any)["coverPiece-Process"].exists, "No one else has Process")
        XCTAssertFalse(app.descendants(matching: .any)["coverPiece-Pull"].exists, "Pull is Tasha's and Dev's already")
        give.tap()

        // His row says when he left.
        let leftRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "teamPerson-Marcus Lee", "Left ")).firstMatch
        XCTAssertTrue(leftRow.waitForExistence(timeout: 5), "Marcus shows as left")

        // Back on the floor undoes it (a full swipe does it; otherwise tap the button).
        leftRow.swipeRight()
        let back = app.buttons["Back on the floor"].firstMatch
        if back.waitForExistence(timeout: 2), back.isHittable { back.tap() }
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: leftRow)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "Marcus is back on the floor")
        XCTAssertTrue(app.descendants(matching: .any)["teamPerson-Marcus Lee"].exists)
    }
}
