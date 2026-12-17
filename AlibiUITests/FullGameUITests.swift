import XCTest

/// The front of house and the campaign around a case, through the real interface: the title, the case
/// select, a case opened, paused, saved and resumed across a relaunch, Settings (hints, voice opt-in,
/// reset progress), and the end of a case (results, stars, the Morning Paper). Scripted suspects. Every
/// step attaches a screenshot.
@MainActor
final class FullGameUITests: XCTestCase {
    private var app = XCUIApplication()
    private var scenario = "run"
    private var stepCount = 0

    override func setUp() {
        continueAfterFailure = false
    }

    /// Title, case select (a locked case), open case 1, the tutorial, pause, save and exit, then a relaunch
    /// that continues the saved case.
    func testFrontOfHouseSaveAndResume() throws {
        scenario = "front"
        launch(["-AlibiResetProgress", "YES"])
        XCTAssertTrue(app.buttons["Cases"].waitForExistence(timeout: 60), "The title never appeared")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continue'")).firstMatch.exists)
        snap("title")
        app.buttons["Cases"].tap()
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Open Case'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        sleep(2)
        snap("cases")
        // Swipe the case card itself: on a tall phone the middle of the screen is the diorama, not the carousel.
        let card = open.frame
        swipeCard(above: card, left: true)
        sleep(2)
        snap("cases-locked")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'to unlock'")).firstMatch.exists
                      || app.otherElements.matching(NSPredicate(format: "label CONTAINS 'to unlock'")).firstMatch.exists,
                      "Case 2 should be locked on a fresh campaign")
        swipeCard(above: card, left: false)
        sleep(2)
        XCTAssertTrue(open.waitForExistence(timeout: 5))
        open.tap()
        sleep(3)
        snap("briefing")
        let begin = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Begin Investigation'")).firstMatch
        XCTAssertTrue(begin.waitForExistence(timeout: 10))
        begin.tap()
        sleep(3)
        snap("investigation-tutorial")
        let more = app.buttons["More"].firstMatch
        if more.waitForExistence(timeout: 3) { more.tap() }
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Pause"].firstMatch.tap()
        sleep(1)
        snap("pause")
        let saveAndExit = app.buttons["Save and Exit"].firstMatch
        if saveAndExit.waitForExistence(timeout: 3) {
            saveAndExit.tap()
        } else {
            app.buttons["Resume"].firstMatch.tap()
        }
        sleep(2)
        snap("after-save-and-exit")

        app.terminate()
        launch([])
        let resume = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Continue'")).firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 60), "Continue should appear after a relaunch")
        sleep(2)
        snap("title-continue")
        resume.tap()
        sleep(3)
        snap("resumed")
    }

    /// Settings: hints off and on, Ask Out Loud asks for the microphone, then reset progress.
    func testSettings() throws {
        scenario = "settings"
        launch([])
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 60))
        app.buttons["Settings"].tap()
        sleep(2)
        snap("settings")
        let hints = app.switches.matching(NSPredicate(format: "label CONTAINS 'Hints'")).firstMatch
        XCTAssertTrue(hints.waitForExistence(timeout: 5))
        let before = hints.value as? String
        hints.switches.firstMatch.exists ? hints.switches.firstMatch.tap() : hints.tap()
        sleep(1)
        XCTAssertNotEqual(hints.value as? String, before, "Hints did not toggle")
        snap("hints-toggled")
        hints.switches.firstMatch.exists ? hints.switches.firstMatch.tap() : hints.tap()

        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let voice = app.switches.matching(NSPredicate(format: "label CONTAINS 'Ask Out Loud'")).firstMatch
        if voice.waitForExistence(timeout: 3) {
            voice.switches.firstMatch.exists ? voice.switches.firstMatch.tap() : voice.tap()
            sleep(3)
            snap("voice-opt-in")
            let allow = springboard.alerts.buttons["Allow"].firstMatch
            if allow.waitForExistence(timeout: 5) { allow.tap() }
            sleep(2)
            snap("voice-after-prompt")
        }

        app.swipeUp()
        sleep(1)
        snap("settings-bottom")
        let reset = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Reset Progress'")).firstMatch
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        reset.tap()
        sleep(1)
        snap("reset-ask")
        app.buttons.matching(NSPredicate(format: "label == 'Reset Progress'")).allElementsBoundByIndex.last?.tap()
        sleep(1)
        let delete = app.buttons["Delete Everything"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        snap("reset-confirm")
        delete.tap()
        sleep(2)
        snap("after-reset")
    }

    /// The end of case 1, played by the walkthrough: the reveal, the replay, the results card with its
    /// stars, and the Morning Paper.
    func testResultsAndMorningPaper() throws {
        scenario = "results"
        launch(["-AlibiWalk", "halley-lens", "-AlibiSaves", "memory"])
        let closed = app.staticTexts["CASE CLOSED"].firstMatch
        XCTAssertTrue(closed.waitForExistence(timeout: 180), "The case never closed")
        sleep(4)
        snap("reveal")
        let skip = app.buttons["Skip"].firstMatch
        if skip.waitForExistence(timeout: 20) { skip.tap() }
        sleep(4)
        snap("after-replay")
        // The paper waits for the confession to finish speaking.
        let paper = app.buttons["Read the Morning Paper"].firstMatch
        XCTAssertTrue(paper.waitForExistence(timeout: 90), "The Morning Paper never became available")
        snap("confession")
        for swipe in 0..<12 where !paper.isHittable {
            app.swipeUp()
            sleep(1)
            if swipe < 2 { snap("verdict-scroll") }
        }
        snap("results")
        XCTAssertTrue(paper.isHittable, "Read the Morning Paper was not reachable")
        paper.tap()
        sleep(3)
        snap("morning-paper")
    }

    /// Orientation policy: turns the device to landscape mid-case. With `ALIBI_EXPECT_ORIENTATION=portrait`
    /// (regular iPhones) the window must stay upright; with `landscape` (the Duo) it must turn.
    func testOrientationPolicy() throws {
        scenario = "orientation"
        launch(["-AlibiAutoplay", "searchAll"])
        XCTAssertTrue(app.buttons["Talk"].firstMatch.waitForExistence(timeout: 60), "The case never opened")
        sleep(3)
        snap("portrait")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        snap("turned")
        let frame = app.windows.firstMatch.frame
        switch ProcessInfo.processInfo.environment["ALIBI_EXPECT_ORIENTATION"] {
        case "portrait": XCTAssertGreaterThan(frame.height, frame.width, "A regular iPhone turned to landscape")
        case "landscape": XCTAssertGreaterThan(frame.width, frame.height, "The Duo did not turn to landscape")
        default: break
        }
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
        snap("upright-again")
    }

    // MARK: Helpers

    private func launch(_ extra: [String]) {
        app = XCUIApplication()
        app.launchArguments = ["-AlibiForceScripted", "YES"] + extra
        app.launch()
        XCUIDevice.shared.orientation = .portrait
    }

    /// Drags across the case card that sits just above the button frame `below` (the card's text is one
    /// element, so the drag goes by coordinates).
    private func swipeCard(above below: CGRect, left: Bool) {
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let y = below.minY - 140
        let from = origin.withOffset(CGVector(dx: left ? below.maxX - 30 : below.minX + 30, dy: y))
        let to = origin.withOffset(CGVector(dx: left ? below.minX + 30 : below.maxX - 30, dy: y))
        from.press(forDuration: 0.05, thenDragTo: to)
    }

    private func snap(_ name: String) {
        stepCount += 1
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = String(format: "%@-%02d-%@.png", scenario, stepCount, name)
        shot.lifetime = .keepAlways
        add(shot)
    }
}
