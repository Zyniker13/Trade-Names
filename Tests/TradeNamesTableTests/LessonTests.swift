import ColorBook
import Testing
import TradeNamesCore

@testable import TradeNamesTable

/// The lesson's script is fixed, so these check that every card is true of the game it is shown with.
@MainActor @Suite struct LessonTests {
    let session = TableSession(lesson: Lesson())

    func target() throws -> Lesson.Target { try #require(session.lessonStep?.target) }

    func handInTheName() throws {
        session.readLessonCard()
        for _ in 0..<2 {
            guard case .tile(let tile) = try target() else {
                Issue.record("The lesson should ask for a word")
                return
            }
            session.tap(tile: tile)
        }
        try session.submitNames()
    }

    func readOtis() throws {
        guard case .color(let color) = try target() else {
            Issue.record("The lesson should ask for a color")
            return
        }
        session.choose(color: color)
        guard case .root(let root) = try target() else {
            Issue.record("The lesson should ask for a name")
            return
        }
        session.choose(root: root)
        session.select(label: Lesson.ownLabel)
    }

    @Test func everyoneIsDealtTheWordsTheyUse() {
        let round = session.game.round
        #expect(round.shelf.count == 9)
        for seat in 0..<3 {
            let name = Lesson.tradeName(of: seat)
            #expect(round.racks[seat].contains(name.first) && round.racks[seat].contains(name.second))
            let entry = Lesson.catalog.book.entry(id: round.shelf[round.secrets[seat][0]])
            #expect(
                entry.map(Lesson.catalog.book.displayName(of:))
                    == ["Cartridge Buff", "Hydrangea Pink", "Verdigris Green"][seat])
        }
    }

    /// Each first word calls to mind its own color more than any other on the shelf.
    @Test func everyFirstWordShowsItsColor() throws {
        let view = SeatView(game: session.game, seat: 0, catalog: Lesson.catalog)
        for seat in 0..<3 {
            let pull = try #require(Lesson.catalog.tiles[Lesson.tradeName(of: seat).first].pull)
            let closest = view.colors.indices.min {
                pull.distance(to: view.colors[$0].point) < pull.distance(to: view.colors[$1].point)
            }
            #expect(closest == session.game.round.secrets[seat][0])
        }
    }

    @Test func theLessonRunsToItsEnd() throws {
        #expect(session.lessonStep == .secret && session.lessonText?.contains("Cartridge Buff") == true)
        try handInTheName()
        #expect(session.stage == .guessing(seat: 0) && session.selectedLabel == Lesson.guidedLabel)
        #expect(session.view?.labels.map(\.text) == ["Sunrise Spring", "Clover Vintage"])
        #expect(session.lessonText?.contains("Tap color B") == true)
        try readOtis()
        #expect(session.lessonStep == .ownReading && !session.canSubmitGuesses)
        let hydrangea = try #require(session.view?.roots.firstIndex { $0.root == "Hydrangea" })
        session.choose(color: 8)
        session.choose(root: hydrangea)
        #expect(session.lessonStep == .handInMatches && session.canSubmitGuesses)
        try session.submitGuesses()
        #expect(session.stage == .reveal(round: 0) && session.lessonStep == .points)
        // Four halves read, and three read by the rivals, as the last card says.
        #expect(session.game.scores[0] == 7)
        #expect(session.lessonText?.hasPrefix("You read both halves") == true)
    }

    @Test func aWrongReadingStillEndsTheLesson() throws {
        try handInTheName()
        try readOtis()
        session.choose(color: 0)
        session.choose(root: 0)
        try session.submitGuesses()
        #expect(session.game.scores[0] == 5 && session.lessonText?.hasPrefix("You missed both") == true)
    }

    @Test func otherControlsDoNothing() throws {
        let rack = try #require(session.view).rack.map(\.id)
        let wanted = Lesson.tradeName(of: 0)
        for tile in rack { session.tap(tile: tile) }
        #expect(session.draftNames[0].first == nil)
        session.readLessonCard()
        for tile in rack where tile != wanted.first { session.tap(tile: tile) }
        #expect(session.draftNames[0].first == nil)
        session.tap(tile: wanted.first)
        session.swapWords(of: 0)
        #expect(session.draftNames[0].first == wanted.first && !session.canSubmitNames)
        session.tap(tile: wanted.second)
        try session.submitNames()
        session.choose(color: 0)
        session.select(label: Lesson.ownLabel)
        #expect(session.draftGuesses[Lesson.guidedLabel]?.color == nil && session.selectedLabel == Lesson.guidedLabel)
    }
}
