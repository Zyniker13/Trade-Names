import XCTest

/// Plays the game the way a person does, and keeps a picture of every screen.
@MainActor
final class TradeNamesUITests: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-test", "-seed", "1912"]
    }

    func testAWholeGameAgainstBots() {
        app.launch()
        picture("01 home")
        tap("home.new")
        settle("setup.deal")
        picture("02 setup")
        tap("setup.deal")
        for round in 1...3 {
            takeDevice()
            nameColors(1, pictureName: round == 1 ? "03 naming" : nil)
            takeDevice()
            matchLabels(pictureName: round == 1 ? "04 matching" : nil)
            waitFor("reveal.next")
            if round == 1 { picture("05 reveal") }
            tap("reveal.next")
        }
        waitFor("card.done")
        picture("06 paint card")
        XCTAssertTrue(app.buttons["card.share"].exists, "The paint card can be shared")
        tap("card.done")
        waitFor("home.new")
        XCTAssertFalse(app.buttons["home.resume"].exists, "A finished game is not offered again")
    }

    func testTwoTeamsPassTheDeviceAndResume() {
        app.launch()
        tap("home.new")
        app.segmentedControls.buttons["Two Teams"].tap()
        picture("07 team setup")
        tap("setup.deal")
        waitFor("handoff.ready")
        picture("08 hand-off")
        tap("handoff.ready")
        nameColors(3, pictureName: "09 team naming")
        waitFor("handoff.ready")

        tap("table.leave")
        let leave = app.buttons.matching(NSPredicate(format: "label == 'Leave' AND identifier != 'table.leave'"))
        XCTAssertTrue(leave.firstMatch.waitForExistence(timeout: 10))
        leave.firstMatch.tap()
        tap("home.resume")

        tap("handoff.ready")
        nameColors(3, pictureName: nil)
        for team in 1...2 {
            tap("handoff.ready")
            matchLabels(pictureName: team == 1 ? "10 team matching" : nil)
        }
        waitFor("reveal.next")
        picture("11 team reveal")
    }

    func testHowToPlayAndSettingsOpen() {
        app.launch()
        tap("home.how")
        waitFor("how.done")
        picture("12 how to play")
        tap("how.done")
        tap("home.settings")
        XCTAssertTrue(app.switches.firstMatch.waitForExistence(timeout: 10))
        picture("13 settings")
    }

    // MARK: - Steps

    /// One person at the table never has to pass the device, so the hand-off may not appear.
    private func takeDevice() {
        let ready = app.buttons["handoff.ready"]
        let submit = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.submit'")).firstMatch
        let either = NSPredicate { _, _ in ready.exists || submit.exists }
        wait(for: [expectation(for: either, evaluatedWith: nil)], timeout: 20)
        if ready.exists { ready.tap() }
    }

    private func nameColors(_ count: Int, pictureName: String?) {
        waitFor("naming.submit")
        let tiles = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tile.'"))
        for index in 0..<(count * 2) { reach(tiles.element(boundBy: index)) }
        if let pictureName { picture(pictureName) }
        XCTAssertTrue(app.buttons["naming.submit"].isEnabled)
        tap("naming.submit")
    }

    /// Matches the first label to the first color and real name that are free, then hands in with blanks.
    private func matchLabels(pictureName: String?) {
        waitFor("guessing.submit")
        // Only a narrow screen has the arrows.
        if app.buttons["chevron.right"].exists { reach(app.buttons["chevron.right"]) }
        let colors = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shelf.' AND enabled == YES"))
        reach(colors.firstMatch)
        reach(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'root.'")).firstMatch)
        if let pictureName { picture(pictureName) }
        tap("guessing.submit")
        let anyway = app.buttons["Hand In Anyway"]
        XCTAssertTrue(anyway.waitForExistence(timeout: 10))
        anyway.tap()
    }

    private func tap(_ identifier: String) {
        waitFor(identifier)
        app.buttons[identifier].firstMatch.tap()
    }

    /// Waits for a sheet to finish sliding up.
    private func settle(_ identifier: String) {
        waitFor(identifier)
        let button = app.buttons[identifier].firstMatch
        var last = CGRect.null
        while button.frame != last { last = button.frame }
    }

    private func waitFor(_ identifier: String) {
        XCTAssertTrue(app.buttons[identifier].firstMatch.waitForExistence(timeout: 20), "\(identifier) never appeared")
    }

    /// Scrolls until the bar at the bottom no longer covers the element, then taps it.
    private func reach(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        let bar = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.submit'")).firstMatch
        for _ in 0..<6 where !element.isHittable || element.frame.maxY > bar.frame.minY - 10 {
            app.swipeUp(velocity: .slow)
        }
        element.tap()
    }

    private func picture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
