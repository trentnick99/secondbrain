import XCTest

/// End-to-end workflow on the simulator with an in-memory store and fictional sample data:
/// capture → due today → follow-up → planner → End My Shift → carry forward.
final class SecondBrainUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-sampleData"]
        app.launch()
    }

    func element(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    var captureField: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "captureTextField").firstMatch
    }

    func testQuickCaptureSavesATask() throws {
        tapTool("capture")

        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Order more pallet wrap for receiving")
        app.buttons["captureSaveButton"].tap()

        app.tabBars.buttons["Tasks"].tap()
        app.buttons["No Date"].firstMatch.tap()
        XCTAssertTrue(element(containing: "Order more pallet wrap for receiving").waitForExistence(timeout: 3))
    }

    func testAmbiguousCaptureAsksForConfirmation() throws {
        tapTool("capture")
        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Follow up with Dana about availability next week")
        let confirm = app.buttons["Confirm & Save"].firstMatch
        // Generous waits: this is often the first test on a cold CI simulator.
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "Ambiguous captures are confirmed before saving")
        confirm.tap()
        app.tabBars.buttons["Associates"].tap()
        XCTAssertTrue(element(containing: "Dana").waitForExistence(timeout: 10))
    }

    func testCaptureWithNoDateCanBeDueToday() throws {
        tapTool("capture")
        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Face the cereal aisle")
        let toggle = app.switches["captureDueTodayToggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "The switch is right on Capture when there's no date")
        let knob = toggle.switches.firstMatch
        (knob.exists ? knob : toggle).tap()
        if toggle.value as? String != "1" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertEqual(toggle.value as? String, "1")
        app.buttons["captureSaveButton"].tap()
        app.tabBars.buttons["Tasks"].tap()
        // The chip reads "Today 5" when there's work due.
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        today.tap()
        XCTAssertTrue(scrollTo(element(containing: "Face the cereal aisle")), "It's on Today")

        // It stays on: the next undated capture shows the switch already on.
        let plus = app.buttons["quickCaptureButton"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Check the endcaps")
        let again = app.switches["captureDueTodayToggle"].firstMatch
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        XCTAssertEqual(again.value as? String, "1")
    }

    func testAnUrgentCaptureIsDueTodayAndSaysWhy() throws {
        XCTAssertFalse(app.tabBars.buttons["Matrix"].exists, "The Matrix tab is gone")
        tapTool("capture")
        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Restock the water ASAP")
        XCTAssertTrue(element(containing: "“ASAP” → due today").waitForExistence(timeout: 10), "The preview says why it's due today")
        app.buttons["captureSaveButton"].tap()

        app.tabBars.buttons["Tasks"].tap()
        // The filter chip reads "Today 8", so match its start.
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        today.tap()
        XCTAssertTrue(element(containing: "Restock the water").waitForExistence(timeout: 10), "It's in Today")
    }

    func testEndMyShiftCarriesUnfinishedWork() throws {
        let endShift = app.buttons["endShiftButton"].firstMatch
        XCTAssertTrue(endShift.waitForExistence(timeout: 5))
        endShift.tap()
        let carryAll = app.buttons["carryAllButton"].firstMatch
        if carryAll.waitForExistence(timeout: 3) {
            carryAll.tap()
            let confirm = app.buttons["Carry forward"].firstMatch
            if confirm.waitForExistence(timeout: 2) { confirm.tap() }
        }
        app.buttons["Finish shift"].firstMatch.tap()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 3))
    }

    func testSeasonPlannerAddsAPrepTask() throws {
        openMoreTool("Season planner")
        XCTAssertTrue(app.descendants(matching: .any)["fiscalWeekLabel"].waitForExistence(timeout: 5))
        let add = app.buttons.matching(identifier: "seasonAddButton").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "seasonAddedMark").firstMatch.waitForExistence(timeout: 5),
                      "The step shows as added")
    }

    func testEditingTheScheduleKeepsSettingsOpen() throws {
        let settingsButton = app.buttons["settingsButton"].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5))
        settingsButton.tap()
        let settings = app.navigationBars["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))

        // Choose a preset shift from the menu.
        let saturday = app.buttons["Saturday shift"].firstMatch
        XCTAssertTrue(saturday.waitForExistence(timeout: 5))
        saturday.tap()
        let preset = app.buttons["10–8"].firstMatch
        XCTAssertTrue(preset.waitForExistence(timeout: 3))
        preset.tap()
        sleep(2)
        XCTAssertTrue(settings.exists, "Settings stays open after choosing a shift")
        XCTAssertEqual(app.buttons["Saturday shift"].firstMatch.value as? String, "10–8")

        // Set a custom time.
        app.buttons["Sunday shift"].firstMatch.tap()
        let custom = app.buttons["Custom…"].firstMatch
        XCTAssertTrue(custom.waitForExistence(timeout: 3))
        custom.tap()
        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "The custom time editor opens")
        save.tap()
        sleep(2)
        XCTAssertTrue(settings.exists, "Settings stays open after saving a custom shift")
        XCTAssertEqual(app.buttons["Sunday shift"].firstMatch.value as? String, "7–5")
    }

    func testStandardsShowsFoodTemperatures() throws {
        openMoreTool("Standards")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("egg")
        let temps = app.buttons["reference-food-temps"].firstMatch
        XCTAssertTrue(temps.waitForExistence(timeout: 5), "Searching finds the temperature list")
        hideKeyboard()
        temps.tap()
        XCTAssertTrue(element(containing: "45°F").waitForExistence(timeout: 5), "Shell egg temperature is listed")
        XCTAssertTrue(scrollTo(element(containing: "FDA Food Code")), "Sources are listed")
    }

    func testStandardsProcessStepBecomesATask() throws {
        openMoreTool("Standards")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("freezer door")
        let process = app.buttons["guide-freezer-door"].firstMatch
        XCTAssertTrue(process.waitForExistence(timeout: 5), "The freezer door process is listed")
        hideKeyboard()
        process.tap()
        let add = app.buttons["Add step 1 as a task"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let confirm = app.buttons["Add task"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Adding a step asks first")
        confirm.tap()
        XCTAssertTrue(element(containing: "Added to Tasks").waitForExistence(timeout: 5))
    }

    func testYourOwnTemperatureListIsSearchable() throws {
        openMoreTool("Standards")
        createTemperatureList(title: "Frozen and dairy temps", item: "Ice cream", value: "-10 F or colder")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(scrollTo(search, up: true), "Back on Standards")
        search.tap()
        search.typeText("ice cream")
        XCTAssertTrue(element(containing: "Frozen and dairy temps").waitForExistence(timeout: 5), "Your list is found")
    }

    func testAReadingOutsideTheStandardCanBecomeATask() throws {
        openMoreTool("Standards")
        createTemperatureList(title: "Freezer temps", item: "Ice cream", value: "-10 F or colder")
        let list = app.buttons["standardList-Freezer temps"].firstMatch
        XCTAssertTrue(scrollTo(list, up: true), "Your list is on Standards")
        list.tap()
        let check = app.buttons["check-Ice cream"].firstMatch
        XCTAssertTrue(check.waitForExistence(timeout: 5), "Each line can be checked")
        check.tap()
        let reading = app.descendants(matching: .any).matching(identifier: "checkReading").firstMatch
        XCTAssertTrue(reading.waitForExistence(timeout: 5))
        reading.tap()   // the field asks for focus on its own, but a slow simulator may not have given it yet
        reading.typeText("5")
        XCTAssertTrue(element(containing: "Outside the standard").waitForExistence(timeout: 5), "The limit is read from the words")
        app.buttons["checkSave"].firstMatch.tap()
        let add = app.buttons["Add task"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5), "A task is only added after you confirm")
        add.tap()
        XCTAssertTrue(element(containing: "Added to Tasks").waitForExistence(timeout: 5))
    }

    /// From Standards: makes a temperature list with one line.
    private func createTemperatureList(title: String, item: String, value: String) {
        let new = app.descendants(matching: .any).matching(identifier: "newStandard-temperatures").firstMatch
        XCTAssertTrue(scrollTo(new), "New temperature list is offered")
        new.tap()
        let titleField = app.descendants(matching: .any).matching(identifier: "standardTitle").firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 5))
        titleField.tap()
        titleField.typeText(title)
        let name = app.descendants(matching: .any).matching(identifier: "standardItemName-0").firstMatch
        name.tap()
        name.typeText(item)
        let valueField = app.descendants(matching: .any).matching(identifier: "standardItemValue-0").firstMatch
        valueField.tap()
        valueField.typeText(value)
        app.buttons["standardSave"].firstMatch.tap()
    }

    func testHomeShowsPinnedNotes() throws {
        XCTAssertTrue(scrollTo(element(containing: "Weekly huddle")), "The pinned sample note is on Home")
        let seeAll = app.buttons["homeNotesSeeAll"].firstMatch
        XCTAssertTrue(scrollTo(seeAll))
        seeAll.tap()
        XCTAssertTrue(app.tabBars.buttons["Notes"].isSelected, "See all opens Notes")
    }

    func testPhotoButtonIsInCaptureAndInOpenTasksAndNotes() throws {
        tapTool("capture")
        XCTAssertTrue(app.buttons["capturePhotoMenu"].firstMatch.waitForExistence(timeout: 5),
                      "Capture has a camera button for anything, not only notes")
        app.buttons["Cancel"].firstMatch.tap()

        app.tabBars.buttons["Notes"].tap()
        let note = element(containing: "Weekly huddle")
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        XCTAssertTrue(scrollTo(app.descendants(matching: .any)["photoLibrary"].firstMatch), "An open note offers Add from library")

        app.tabBars.buttons["Tasks"].tap()
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        if today.waitForExistence(timeout: 5) { today.tap() }
        let task = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Reprint missing shelf labels")).firstMatch
        XCTAssertTrue(scrollTo(task), "A sample task due today is listed")
        task.tap()
        XCTAssertTrue(app.navigationBars["Task"].waitForExistence(timeout: 5), "The task opens")
        XCTAssertTrue(scrollTo(app.descendants(matching: .any)["photoLibrary"].firstMatch), "An open task offers Add from library")
    }

    func testPlannerAddsAPersonAndGivesThemAnArea() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()
        XCTAssertTrue(element(containing: "Also called Stock 2").waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Tasha Green").waitForExistence(timeout: 5), "The sample CAP 2 day is there")
        app.buttons["Stock 1"].firstMatch.tap()
        XCTAssertTrue(app.buttons["teamImportScreenshot"].firstMatch.waitForExistence(timeout: 5), "Import from a screenshot is offered")

        let addPerson = app.buttons["teamAddPerson"].firstMatch
        XCTAssertTrue(scrollTo(addPerson))
        addPerson.tap()
        let name = app.textFields["teamPersonName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Kai Moreno")
        hideKeyboard()
        let pull = app.buttons["teamAssignmentChip-Pull"].firstMatch
        XCTAssertTrue(scrollTo(pull), "Assignment pieces are offered")
        pull.tap()
        XCTAssertEqual(app.textFields["teamPersonAssignment"].firstMatch.value as? String, "Pull", "Tapping a piece adds it")
        app.buttons["teamPersonSave"].firstMatch.tap()
        XCTAssertTrue(element(containing: "Kai Moreno").waitForExistence(timeout: 5), "The person is on the plan")
        XCTAssertTrue(element(containing: "Pull").exists, "With their assignment")

        let addBlock = app.buttons["teamAddBlock"].firstMatch
        XCTAssertTrue(scrollTo(addBlock))
        addBlock.tap()
        let title = app.textFields["teamBlockTitle"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Price changes")
        let area = app.textFields["teamArea-Kai Moreno"].firstMatch
        XCTAssertTrue(scrollTo(area), "Kai can be given an area")
        area.tap()
        area.typeText("Pets")
        app.buttons["teamBlockSave"].firstMatch.tap()
        XCTAssertTrue(scrollTo(element(containing: "Price changes")), "The block is on the plan")
        XCTAssertTrue(element(containing: "Pets").exists, "With Kai's area")

        let kai = app.descendants(matching: .any)["teamPerson-Kai Moreno"].firstMatch
        XCTAssertTrue(scrollTo(kai, up: true))
        kai.tap()
        let calledOff = app.switches["teamPersonCalledOff"].firstMatch
        XCTAssertTrue(scrollTo(calledOff), "A call-off can be marked")
        var swipes = 0
        while !calledOff.isHittable && swipes < 4 {
            app.swipeUp()
            swipes += 1
        }
        let knob = calledOff.switches.firstMatch
        (knob.exists ? knob : calledOff).tap()
        if calledOff.value as? String != "1" {
            calledOff.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertEqual(calledOff.value as? String, "1", "Called off is on")
        app.buttons["teamPersonSave"].firstMatch.tap()
        let marked = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "called off")).firstMatch
        XCTAssertTrue(marked.waitForExistence(timeout: 5), "Kai shows as called off")
    }

    func testKeyTasksAreOfferedForEachJob() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()

        // Add a job with a key task.
        let more = app.buttons["teamMore"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let keyTasks = app.buttons["Key tasks by job"].firstMatch
        XCTAssertTrue(keyTasks.waitForExistence(timeout: 5))
        keyTasks.tap()
        let jobName = app.textFields["jobNewName"].firstMatch
        XCTAssertTrue(jobName.waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Stocking 2 TA").exists, "The sample jobs are listed")
        jobName.tap()
        jobName.typeText("Unloader TA")
        app.buttons["jobAdd"].firstMatch.tap()
        let task = app.textFields["jobNewTask-Unloader TA"].firstMatch
        XCTAssertTrue(scrollTo(task), "The new job takes key tasks")
        task.tap()
        task.typeText("Unload truck\n")
        XCTAssertTrue(element(containing: "Unload truck").waitForExistence(timeout: 5))
        app.buttons["jobDone"].firstMatch.tap()

        // Someone with Stocking 2 TA sees that job's key tasks.
        let tasha = app.descendants(matching: .any)["teamPerson-Tasha Green"].firstMatch
        XCTAssertTrue(scrollTo(tasha))
        bringAboveBottomBar(tasha)
        tasha.tap()
        XCTAssertTrue(app.buttons["teamAssignmentChip-Zone"].firstMatch.waitForExistence(timeout: 5), "Stocking 2 TA's key tasks")
        XCTAssertFalse(app.buttons["teamAssignmentChip-Unload truck"].exists, "Not another job's")

        // Change her job: the key tasks change with it.
        let job = app.buttons["teamPersonJob"].firstMatch
        XCTAssertTrue(job.exists)
        job.tap()
        let unloader = app.buttons["Unloader TA"].firstMatch
        XCTAssertTrue(unloader.waitForExistence(timeout: 5))
        unloader.tap()
        let unload = app.buttons["teamAssignmentChip-Unload truck"].firstMatch
        XCTAssertTrue(unload.waitForExistence(timeout: 5), "Unloader TA's key task")
        unload.tap()
        XCTAssertTrue((app.textFields["teamPersonAssignment"].firstMatch.value as? String)?.hasSuffix("Unload truck") == true)
    }

    func testPlannerPeopleCanBeAddedToAssociates() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()
        XCTAssertTrue(scrollTo(element(containing: "Dev Kumar")), "The sample person is on CAP 2")
        app.buttons["teamMore"].firstMatch.tap()
        let add = app.buttons["Add to Associates"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let confirm = app.buttons["teamAddToAssociatesConfirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "It asks first")
        confirm.tap()

        app.tabBars.buttons["Associates"].tap()
        let people = app.buttons["People"].firstMatch
        XCTAssertTrue(people.waitForExistence(timeout: 5))
        people.tap()
        XCTAssertTrue(scrollTo(element(containing: "Dev Kumar")), "A new name from the Planner is in Associates")
        XCTAssertTrue(element(containing: "Stocking 2 TA").exists, "With their job as the role")
    }

    func testAGMCoachPlansGMTeamsAndCanAddOne() throws {
        app.terminate()
        app.launchArguments = ["-uiTesting", "-sampleData", "-gmRole"]
        app.launch()
        app.tabBars.buttons["Planner"].tap()
        let toys = app.buttons["Toys"].firstMatch
        XCTAssertTrue(toys.waitForExistence(timeout: 5), "A GM coach's teams are the GM departments")
        XCTAssertFalse(app.buttons["CAP 2"].exists, "Not a stocking coach's")
        toys.tap()

        app.buttons["teamMore"].firstMatch.tap()
        let edit = app.buttons["Edit teams"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.tap()
        let add = app.buttons["plannerAddTeam"].firstMatch
        XCTAssertTrue(scrollTo(add))
        add.tap()
        let name = app.textFields["plannerTeamName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Mods crew")
        app.buttons["plannerTeamSave"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["plannerTeam-Mods crew"].waitForExistence(timeout: 5))
        app.buttons["plannerTeamsDone"].firstMatch.tap()
        let mods = app.buttons["Mods crew"].firstMatch
        XCTAssertTrue(scrollTo(mods) || mods.exists, "The new team is in the Planner")
    }

    func testPeopleCanBeGroupedByArea() throws {
        app.tabBars.buttons["Associates"].tap()
        let people = app.buttons["People"].firstMatch
        XCTAssertTrue(people.waitForExistence(timeout: 5))
        people.tap()
        let groupBy = app.buttons["associatesGroupBy"].firstMatch
        XCTAssertTrue(groupBy.waitForExistence(timeout: 5))
        groupBy.tap()
        let area = app.buttons["Area"].firstMatch
        XCTAssertTrue(area.waitForExistence(timeout: 5))
        area.tap()
        let stocking = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Stocking ·")).firstMatch
        XCTAssertTrue(stocking.waitForExistence(timeout: 5), "Sections by area")
    }

    func testClosingOutCarriesWhatsLeftToTomorrow() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()
        let closeOut = app.buttons["teamCloseOut"].firstMatch
        XCTAssertTrue(scrollTo(closeOut), "Close out the day")
        closeOut.tap()

        let allDone = app.buttons["closeOutAll-Tasha Green"].firstMatch
        XCTAssertTrue(allDone.waitForExistence(timeout: 5))
        allDone.tap()
        let pull = app.buttons["closeOutPiece-Dev Kumar-Pull"].firstMatch
        XCTAssertTrue(scrollTo(pull))
        pull.tap()
        app.buttons["closeOutSave"].firstMatch.tap()

        XCTAssertTrue(scrollTo(element(containing: "Not finished: Breakdown"), up: true), "Dev's Breakdown is left")
        XCTAssertTrue(element(containing: "All done").exists, "Tasha finished")

        let next = app.buttons["Next day"].firstMatch
        XCTAssertTrue(scrollTo(next, up: true))
        next.tap()
        XCTAssertTrue(element(containing: "left from earlier to hand out").waitForExistence(timeout: 5),
                      "Tomorrow's heads up says there's work to hand out")
        let carried = app.buttons["teamCarry-Breakdown"].firstMatch
        XCTAssertTrue(scrollTo(carried), "What's left waits on tomorrow's plan, under the heads up")
        XCTAssertFalse(app.buttons["teamCarry-Throw truck"].exists, "Not what got done")
        carried.tap()
        let handled = app.buttons["It's handled, take it off"].firstMatch
        XCTAssertTrue(handled.waitForExistence(timeout: 5))
        handled.tap()
        XCTAssertFalse(app.buttons["teamCarry-Breakdown"].waitForExistence(timeout: 2), "Taken off when you say so")
    }

    func testThePlannerSuggestsAssignmentsAndWarnsAboutGaps() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()
        XCTAssertTrue(element(containing: "No one on Zone").waitForExistence(timeout: 5), "Zone is starred as every day for Stocking 2 TA")
        XCTAssertTrue(element(containing: "at lunch at once").exists, "Two of three at lunch at 6")

        let dev = app.descendants(matching: .any)["teamPerson-Dev Kumar"].firstMatch
        XCTAssertTrue(scrollTo(dev))
        dev.tap()
        let same = app.buttons["teamSameAsLastTime"].firstMatch
        XCTAssertTrue(same.waitForExistence(timeout: 5), "Yesterday's assignment is offered")
        XCTAssertTrue(same.label.contains("Breakdown / Zone"), same.label)
        XCTAssertTrue(app.buttons["teamUsualChip-Zone"].exists, "And what he usually has")
        same.tap()
        XCTAssertEqual(app.textFields["teamPersonAssignment"].firstMatch.value as? String, "Breakdown / Zone")
        app.buttons["teamPersonSave"].firstMatch.tap()
        XCTAssertTrue(scrollTo(element(containing: "at lunch at once"), up: true))
        XCTAssertFalse(element(containing: "No one on Zone").exists, "Dev has Zone now")
    }

    func testTheWeekAndAllTeamsAtAGlance() throws {
        app.tabBars.buttons["Planner"].tap()
        let more = app.buttons["teamMore"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
        let week = app.buttons["Week view"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 5))
        week.tap()
        XCTAssertTrue(app.navigationBars["Week"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "working").exists, "Today's CAP 2 headcount")
        XCTAssertTrue(element(containing: "Not planned yet").exists, "Days not imported yet")
        app.navigationBars["Week"].buttons["Done"].tap()

        more.tap()
        let allTeams = app.buttons["All teams today"].firstMatch
        XCTAssertTrue(allTeams.waitForExistence(timeout: 5))
        allTeams.tap()
        let row = app.buttons["allTeams-CAP 2"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "3 working · 1 called off").exists)
        row.tap()

        let share = app.buttons["teamShare"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        XCTAssertTrue(app.buttons["Share or print as PDF"].waitForExistence(timeout: 5), "A printable PDF of the day")
    }

    func testCheckingInMarksPiecesDoneOrBehind() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()
        let checkIn = app.buttons["teamCheckIn"].firstMatch
        XCTAssertTrue(scrollTo(checkIn), "Check in on the team")
        checkIn.tap()
        let throwTruck = app.buttons["checkInPiece-Tasha Green-Throw truck"].firstMatch
        XCTAssertTrue(throwTruck.waitForExistence(timeout: 5))
        throwTruck.tap()
        let pull = app.buttons["checkInPiece-Marcus Lee-Pull"].firstMatch
        XCTAssertTrue(scrollTo(pull))
        pull.tap()
        pull.tap()
        XCTAssertEqual(pull.value as? String, "Behind")
        app.buttons["checkInSave"].firstMatch.tap()

        XCTAssertTrue(scrollTo(element(containing: "Behind: Pull (Marcus Lee)"), up: true), "Behind shows in Heads up")
        XCTAssertTrue(scrollTo(element(containing: "1 of 3 done")), "Tasha's row shows her progress")
    }

    func testPlanTheDayTimelineAndTemplates() throws {
        app.tabBars.buttons["Planner"].tap()
        let cap2 = app.buttons["CAP 2"].firstMatch
        XCTAssertTrue(cap2.waitForExistence(timeout: 5))
        cap2.tap()

        // Add someone with a job and no assignment, so there's someone to plan.
        let add = app.buttons["teamAddPerson"].firstMatch
        XCTAssertTrue(scrollTo(add))
        add.tap()
        let name = app.textFields["teamPersonName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Kai Moreno")
        hideKeyboard()
        let job = app.buttons["teamPersonJob"].firstMatch
        XCTAssertTrue(scrollTo(job))
        job.tap()
        let ta = app.buttons["Stocking 2 TA"].firstMatch
        XCTAssertTrue(ta.waitForExistence(timeout: 5))
        ta.tap()
        app.buttons["teamPersonSave"].firstMatch.tap()

        let more = app.buttons["teamMore"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        let plan = app.buttons["teamPlanDay"].firstMatch
        XCTAssertTrue(scrollTo(plan, up: true), "Plan the day is on the Planner, not in More")
        plan.tap()
        let suggestion = app.textFields["planDay-Kai Moreno"].firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        XCTAssertEqual(suggestion.value as? String, "Zone", "Zone is starred and nobody has it")
        XCTAssertTrue(element(containing: "Covers Zone").exists)
        app.buttons["planDayApply"].firstMatch.tap()
        XCTAssertTrue(element(containing: "Gave 1 assignment").waitForExistence(timeout: 5), "Given")

        let timeline = app.buttons["teamTimeline"].firstMatch
        XCTAssertTrue(scrollTo(timeline, up: true), "The timeline is on the Planner, not in More")
        timeline.tap()
        XCTAssertTrue(element(containing: "On the floor each hour").waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()

        more.tap()
        let templates = app.buttons["Templates"].firstMatch
        XCTAssertTrue(templates.waitForExistence(timeout: 5))
        templates.tap()
        let save = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Save as a template")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        let templateName = app.alerts.textFields.firstMatch
        XCTAssertTrue(templateName.waitForExistence(timeout: 5))
        templateName.typeText("Truck day")
        app.alerts.buttons["Save"].firstMatch.tap()

        more.tap()
        XCTAssertTrue(templates.waitForExistence(timeout: 5))
        templates.tap()
        let apply = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Apply a template")).firstMatch
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        apply.tap()
        XCTAssertTrue(app.buttons["template-Truck day"].waitForExistence(timeout: 5), "The saved template is listed")
    }

    func testHomeKeepsToWhatNeedsYouNow() throws {
        XCTAssertTrue(app.descendants(matching: .any)["homeSummary"].waitForExistence(timeout: 5), "Today's counts are in the header")
        XCTAssertTrue(scrollTo(app.descendants(matching: .any)["nextUpCard"].firstMatch), "One Next up list")
        for gone in ["Upcoming reminders", "Completed today", "Associate follow-ups", "Recurring responsibilities"] {
            XCTAssertFalse(element(containing: gone).exists, "\(gone) isn't on Home any more")
        }
    }

    func testDeepLinkOpensEvenWhenASheetIsOpen() throws {
        let settings = app.buttons["settingsButton"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.open(try XCTUnwrap(URL(string: "secondbrain://standards?q=egg")))
        XCTAssertTrue(app.buttons["reference-food-temps"].firstMatch.waitForExistence(timeout: 10),
                      "A link replaces the open sheet instead of doing nothing")
    }

    func testYourOwnSeasonEventShowsUpWithItsPrep() throws {
        openMoreTool("Season planner")
        let add = app.descendants(matching: .any).matching(identifier: "addStoreEvent").firstMatch
        XCTAssertTrue(scrollTo(add), "You can add your own event")
        add.tap()
        let title = app.descendants(matching: .any).matching(identifier: "storeEventTitle").firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Remodel walk")
        app.buttons["storeEventSave"].firstMatch.tap()
        XCTAssertTrue(element(containing: "Remodel walk").waitForExistence(timeout: 5), "It's listed with your events")
    }

    /// Taps one of the four big tools on Home.
    func tapTool(_ id: String) {
        let button = app.buttons["tool-\(id)"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "\(id) tool exists")
        if !button.isHittable { app.swipeUp() }
        button.tap()
    }

    /// Opens a tool from Home's More tools sheet.
    func openMoreTool(_ title: String) {
        tapTool("more")
        let row = app.buttons["moreTool-\(title)"].firstMatch
        XCTAssertTrue(scrollTo(row), "\(title) is in More tools")
        if !row.isHittable { app.swipeUp() }
        row.tap()
    }

    /// Lists only build rows as they scroll into view; swipe until the element exists.
    @discardableResult
    func scrollTo(_ element: XCUIElement, up: Bool = false, tries: Int = 6) -> Bool {
        if element.waitForExistence(timeout: 2) { return true }
        var count = 0
        while !element.exists && count < tries {
            if up { app.swipeDown() } else { app.swipeUp() }
            count += 1
        }
        return element.waitForExistence(timeout: 3)
    }

    /// Scrolls a little until the element's middle is clear of the bottom action bar and tab bar,
    /// so a tap lands on it rather than on a bar button drawn over it.
    func bringAboveBottomBar(_ element: XCUIElement) {
        let limit = app.frame.maxY - 260
        var count = 0
        while element.exists && element.frame.midY > limit && count < 4 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -200)))
            count += 1
        }
    }

    /// Hides the keyboard so rows underneath it are built.
    func hideKeyboard() {
        if app.keyboards.firstMatch.exists {
            app.navigationBars.firstMatch.tap()
        }
    }

    func testHuddleIsBuiltFromToday() throws {
        tapTool("huddle")
        XCTAssertTrue(app.navigationBars["Huddle"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Today's top three").exists || element(containing: "TODAY'S TOP THREE").exists)
        let shout = app.descendants(matching: .any).matching(identifier: "huddleShoutOuts").firstMatch
        XCTAssertTrue(scrollTo(shout), "Shout-outs can be typed")
        // The share row sits at the end of a list, so it's only built once it's scrolled to.
        let share = app.descendants(matching: .any).matching(identifier: "huddleShareButton").firstMatch
        XCTAssertTrue(scrollTo(share), "The huddle can be shared")
        XCTAssertTrue(scrollTo(element(containing: "Tasha Green: Throw truck"), up: true), "Who's on what, from today's Planner")
        XCTAssertFalse(element(containing: "Rosa Diaz").exists, "Who called off isn't read out")
    }

    func testFloorWalkTurnsAMissIntoATask() throws {
        tapTool("floorwalk")
        let needsWork = app.buttons["Needs work: Exits and fire equipment clear"].firstMatch
        XCTAssertTrue(needsWork.waitForExistence(timeout: 5))
        needsWork.tap()
        app.buttons["OK: No spills or trip hazards"].firstMatch.tap()
        let finish = app.descendants(matching: .any).matching(identifier: "walkFinishButton").firstMatch
        if !finish.isHittable { app.swipeUp(); app.swipeUp(); app.swipeUp() }
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        finish.tap()
        let add = app.buttons["walkAddTasksButton"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "Clear the exits and fire equipment").exists, "The miss is listed for review")
        add.tap()
        if !element(containing: "Added 1 task").waitForExistence(timeout: 5) {
            // On a slow simulator the toast can come and go before it's read, so check the task itself.
            let walk = app.navigationBars["Floor walk"].firstMatch
            expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: walk)
            waitForExpectations(timeout: 15)
            app.tabBars.buttons["Tasks"].tap()
            let search = app.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10))
            search.tap()
            search.typeText("exits")
            XCTAssertTrue(element(containing: "Clear the exits and fire equipment").waitForExistence(timeout: 10),
                          "The miss became a task")
        }
    }

    func testImportNotesAddsReviewedItems() throws {
        openMoreTool("Import notes")
        let editor = app.textViews["importTextEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("Food\n- Fill the holes in dairy by Wednesday\n- Rotate the bread aisle")
        app.buttons["importReviewButton"].firstMatch.tap()
        let add = app.buttons["importAddButton"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        app.tabBars.buttons["Tasks"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("bread aisle")
        XCTAssertTrue(element(containing: "Rotate the bread aisle").waitForExistence(timeout: 5))
    }

    func testImportedItemsCanBeDueToday() throws {
        openMoreTool("Import notes")
        let editor = app.textViews["importTextEditor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("- Restock the bread aisle endcap")
        app.buttons["importReviewButton"].firstMatch.tap()
        let toggle = app.switches["importDueTodayToggle"].firstMatch
        XCTAssertTrue(scrollTo(toggle), "Due today if no date is on the review screen")
        let knob = toggle.switches.firstMatch
        (knob.exists ? knob : toggle).tap()
        if toggle.value as? String != "1" {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertEqual(toggle.value as? String, "1")
        let chip = app.descendants(matching: .any).matching(identifier: "importDueTodayChip").firstMatch
        XCTAssertTrue(scrollTo(chip, up: true), "The undated item shows it'll be due today")
        let add = app.buttons["importAddButton"].firstMatch
        XCTAssertTrue(scrollTo(add))
        add.tap()
        app.tabBars.buttons["Tasks"].tap()
        // The chip reads "Today 5" when there's work due.
        let today = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today")).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        today.tap()
        XCTAssertTrue(scrollTo(element(containing: "Restock the bread aisle endcap")), "It's on Today")
    }

    func testARepeatingTaskCanBeStopped() throws {
        app.tabBars.buttons["Tasks"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Walk the sales floor")
        let row = element(containing: "Walk the sales floor")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The sample repeating task has copies made ahead")
        row.tap()
        let stop = app.buttons["taskStopRepeating"].firstMatch
        XCTAssertTrue(scrollTo(stop), "Stop repeating is on the task itself")
        stop.tap()
        let confirm = app.buttons["Stop repeating"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3), "It asks first")
        confirm.tap()
        XCTAssertTrue(element(containing: "Stopped").waitForExistence(timeout: 5), "Repeats now says Stopped")
        XCTAssertFalse(app.buttons["taskStopRepeating"].exists)
    }

    func testStoreTermsLookup() throws {
        openMoreTool("Store terms")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("FTPR")
        XCTAssertTrue(element(containing: "First Time Pick Rate").waitForExistence(timeout: 5))
    }

    func testCaptureNudgesAwayFromDisciplinaryDetail() throws {
        tapTool("capture")
        XCTAssertTrue(captureField.waitForExistence(timeout: 3))
        captureField.tap()
        captureField.typeText("Write up Tasha for being late")
        let notice = app.descendants(matching: .any).matching(identifier: "sensitiveNotice").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 3), "A gentle privacy note appears; saving is still allowed")
        XCTAssertTrue(app.buttons["captureSaveButton"].isEnabled)
    }

    func testWeeklyPlannerOpens() throws {
        let planner = app.buttons["My day and week"].firstMatch
        XCTAssertTrue(planner.waitForExistence(timeout: 5))
        planner.tap()
        let week = app.buttons["Week"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        week.tap()
        XCTAssertTrue(app.buttons["Previous week"].waitForExistence(timeout: 20))
    }
}
