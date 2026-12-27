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

        leaveTheTable()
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

    /// The lesson scrolls to what it asks for, so nothing here scrolls until the player reads a name alone.
    func testANewPlayerLearnsTheGame() {
        app.launchArguments += ["--new-player"]
        app.launch()
        waitFor("lesson.next")
        XCTAssertFalse(app.buttons["table.leave"].exists, "The first lesson can't be skipped")
        picture("14 lesson secret")
        tap("lesson.next")
        for word in ["Tusk", "Gunpowder"] {
            if word == "Tusk" {
                settle(word)
                picture("15 lesson word")
            }
            tapInLesson(word)
        }
        tap("naming.submit")
        settle("shelf.1")
        picture("16 lesson color")
        tapInLesson("shelf.1")
        settle("root.8")
        picture("17 lesson name")
        tapInLesson("root.8")
        tapInLesson("label.1")
        picture("18 lesson own reading")
        reach(app.buttons["shelf.8"])
        reach(app.buttons["root.3"])
        picture("19 lesson matched")
        XCTAssertTrue(app.buttons["guessing.submit"].isEnabled, "Both halves are matched")
        tap("guessing.submit")
        waitFor("reveal.next")
        picture("20 lesson points")
        tap("reveal.next")
        waitFor("home.new")

        // It can be played again, and left.
        tap("home.how")
        waitFor("how.done")
        app.swipeUp()
        app.swipeUp()
        tap("how.lesson")
        waitFor("lesson.next")
        leaveTheTable()
        waitFor("home.new")
    }

    func testAGameWithFriendsFarAway() {
        app.launchArguments += ["--far"]
        app.launch()
        reach(app.buttons["far.new"])
        settle("far.begin")
        app.steppers["far.people"].buttons.element(boundBy: 1).tap()
        reach(app.buttons["far.friend.alice"])
        picture("21 far setup")
        tap("far.begin")
        nameColors(1, pictureName: nil)
        waitFor("waiting.leave")
        picture("22 far waiting")
        tap("waiting.leave")
        reveal(app.buttons["far.0"])
        picture("23 far at home")
        let arrived = NSPredicate(format: "label CONTAINS 'Something new'")
        wait(for: [expectation(for: arrived, evaluatedWith: app.buttons["far.0"])], timeout: 40)
        app.buttons["far.0"].tap()

        // The others have named and matched, so this player ends the round and goes on into the next.
        matchLabels(pictureName: nil)
        waitFor("reveal.next")
        picture("24 far reveal")
        tap("reveal.next")
        nameColors(1, pictureName: nil)
        // Left at the table, this player is dealt in again when the others have played.
        matchLabels(pictureName: "25 far matching")
        tap("reveal.next")
        waitFor("card.done")
        picture("26 far paint card")
        tap("card.done")
        waitFor("home.new")
        XCTAssertFalse(app.buttons["far.0"].exists, "A finished game that was put away is gone")
    }

    // MARK: - Steps

    /// Taps what the lesson points at, once it has been scrolled into reach.
    private func tapInLesson(_ identifier: String) {
        settle(identifier)
        let button = app.buttons[identifier].firstMatch
        let bar = app.staticTexts["lesson.text"].firstMatch
        XCTAssertLessThan(button.frame.maxY, bar.frame.minY, "\(identifier) is behind the lesson's card")
        XCTAssertTrue(button.isHittable, "\(identifier) is out of reach")
        button.tap()
    }

    private func leaveTheTable() {
        tap("table.leave")
        let leave = app.buttons.matching(NSPredicate(format: "label == 'Leave' AND identifier != 'table.leave'"))
        XCTAssertTrue(leave.firstMatch.waitForExistence(timeout: 10))
        leave.firstMatch.tap()
    }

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
        XCTAssertTrue(app.buttons[identifier].firstMatch.waitForExistence(timeout: 40), "\(identifier) never appeared")
    }

    /// Scrolls until the bar at the bottom no longer covers the element, then taps it.
    private func reach(_ element: XCUIElement) {
        reveal(element)
        element.tap()
    }

    private func reveal(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        let lesson = app.staticTexts["lesson.text"].firstMatch
        let button = app.buttons.matching(NSPredicate(format: "identifier ENDSWITH '.submit'")).firstMatch
        let bar = lesson.exists ? lesson : button
        for _ in 0..<6 where !element.isHittable || (bar.exists && element.frame.maxY > bar.frame.minY - 10) {
            app.swipeUp(velocity: .slow)
        }
    }

    private func picture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
