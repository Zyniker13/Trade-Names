import ColorBook
import Foundation
import Testing

@testable import TradeNamesCore

let catalog = Catalog.ridgway

func people(_ count: Int) -> [SeatSetup] { (0..<count).map { SeatSetup(name: "Player \($0 + 1)") } }

func newGame(_ mode: GameMode = .party, seats: Int = 3, rounds: Int = 1, seed: UInt64 = 1) throws -> Game {
    try Game(setup: GameSetup(mode: mode, seats: people(seats), rounds: rounds, seed: seed), catalog: catalog)
}

/// Names every secret with the first words in hand.
func nameAll(_ game: inout Game) throws {
    for seat in 0..<game.seatCount {
        let rack = game.round.racks[seat]
        let names = game.round.secrets[seat].indices.map { TradeName(first: rack[$0 * 2], second: rack[$0 * 2 + 1]) }
        try game.apply(.name(seat: seat, names: names), catalog: catalog)
    }
}

/// The answer that is right in both halves.
func rightGuess(_ game: Game, label: Int) -> Guess {
    let place = game.round.target(ofLabel: label)
    return Guess(label: label, color: place, root: game.round.rootOrder.firstIndex(of: place))
}

@Suite struct ContentTests {
    @Test func theCatalogIsReady() {
        #expect(catalog.problems().isEmpty)
        #expect(Set(catalog.pool.map(\.root)).count == Words.standard.roots.count)
    }

    @Test func everyDescriptionIsShortAndNamesNoColor() {
        let colors = Set(ColorFamily.allCases.map(\.rawValue))
        for clue in Words.standard.roots {
            #expect((3...70).contains(clue.gloss.count), "\(clue.root)")
            let words = clue.gloss.lowercased().split { !$0.isLetter }.map(String.init)
            #expect(colors.isDisjoint(with: words), "\(clue.root)")
        }
    }

    @Test func everySenseHasTilesToHintAtIt() {
        for sense in Sense.allCases {
            #expect(catalog.tiles.filter { $0.senses.contains(sense) }.count >= 4, "\(sense)")
        }
    }
}

@Suite struct DealTests {
    @Test(arguments: [(GameMode.party, 3), (.party, 8), (.teams, 2)])
    func everyDealIsFair(mode: GameMode, seats: Int) throws {
        for seed in 0..<150 {
            let round = try newGame(mode, seats: seats, seed: UInt64(seed)).round
            let entries = round.shelf.compactMap { catalog.book.entry(id: $0) }
            #expect(entries.count == Round.shelfSize)
            for (first, entry) in entries.enumerated() {
                for (second, other) in entries.enumerated().dropFirst(first + 1) {
                    #expect(!catalog.clash(entry.root, other.root))
                    let apart = first / 3 == second / 3 ? Dealer.leastWithinFamily : 700
                    #expect(entry.point.distance(to: other.point) >= apart, "seed \(seed)")
                }
            }
            #expect(round.rootOrder.map { entries[$0].root } == entries.map(\.root).sorted())
            let secrets = round.secrets.flatMap { $0 }
            #expect(Set(secrets).count == seats * mode.secretsPerSeat)
            let words = round.racks.flatMap { $0 }
            #expect(Set(words).count == seats * mode.rackSize)
            let shelfWords = Set(entries.map { $0.root.lowercased() })
            #expect(shelfWords.isDisjoint(with: words.map { catalog.tiles[$0].word.lowercased() }))
        }
    }

    @Test func aLongGameNeverRepeatsAName() throws {
        for seed in 0..<20 {
            var game = try newGame(seats: 3, rounds: 5, seed: UInt64(seed))
            for _ in 0..<5 {
                try nameAll(&game)
                for seat in 0..<3 { try game.apply(.guess(seat: seat, guesses: []), catalog: catalog) }
                try game.apply(.nextRound, catalog: catalog)
            }
            #expect(game.phase == .finished)
            let roots = game.rounds.flatMap(\.shelf).compactMap { catalog.book.entry(id: $0)?.root }
            #expect(roots.count == 45 && Set(roots).count == 45)
        }
    }

    @Test func theSameSeedDealsTheSameGame() throws {
        #expect(try newGame(seed: 1912) == newGame(seed: 1912))
        #expect(try newGame(seed: 1912) != newGame(seed: 1913))
    }

    /// A deal from a saved seed must not change on any device or in any later version.
    @Test func aKnownSeedDealsAKnownShelf() throws {
        let shelf = try newGame(seed: 1912).round.shelf.joined(separator: " ")
        #expect(
            shelf
                == "apple-green emerald-green empire-yellow dahlia-carmine madder-violet pansy-violet zinc-green porcelain-green capri-blue"
        )
    }

    @Test func aPoorCatalogStillDeals() throws {
        let color = SRGB(red: 90, green: 90, blue: 90)
        let entries = (0..<60).map {
            NamedColor(id: "\($0)", name: "N\($0)", root: "N\($0)", kind: .thing, srgb: color)
        }
        let book = NameBook(
            id: "poor", title: "Poor", source: "Test", terms: BookTerms(status: .open, notice: "Test"), entries: entries
        )
        let words = Words(
            roots: entries.map { RootClue(root: $0.root, senses: [.old], gloss: "Test") }, lookalikes: [],
            tiles: catalog.tiles)
        let poor = Catalog(book: book, words: words)
        let game = try Game(setup: GameSetup(seats: people(8), seed: 1), catalog: poor)
        #expect(Set(game.round.shelf).count == Round.shelfSize)
    }
}

@Suite struct RuleTests {
    @Test func setupIsChecked() {
        #expect(throws: RuleError.wrongSeatCount) { try newGame(seats: 2) }
        #expect(throws: RuleError.wrongSeatCount) { try newGame(seats: 9) }
        #expect(throws: RuleError.wrongSeatCount) { try newGame(.teams, seats: 3) }
        #expect(throws: RuleError.wrongRoundCount) { try newGame(rounds: 0) }
        #expect(throws: RuleError.noBotsInTeams) {
            let seats = [SeatSetup(name: "A"), SeatSetup(name: "B", controller: .bot(.clerk))]
            _ = try Game(setup: GameSetup(mode: .teams, seats: seats, seed: 1), catalog: catalog)
        }
    }

    @Test func namesComeFromTheHand() throws {
        var game = try newGame()
        let mine = game.round.racks[0]
        let theirs = game.round.racks[1]
        func refuse(_ error: RuleError, _ seat: Int, _ names: [TradeName]) {
            #expect(throws: error) { try game.apply(.name(seat: seat, names: names), catalog: catalog) }
        }
        refuse(.wordNotInHand, 0, [TradeName(first: mine[0], second: theirs[0])])
        refuse(.wordUsedTwice, 0, [TradeName(first: mine[0], second: mine[0])])
        refuse(.wrongNumberOfNames, 0, [])
        refuse(.noSuchSeat, 3, [TradeName(first: mine[0], second: mine[1])])
        #expect(throws: RuleError.wrongPhase) { try game.apply(.guess(seat: 0, guesses: []), catalog: catalog) }
        try game.apply(.name(seat: 0, names: [TradeName(first: mine[0], second: mine[1])]), catalog: catalog)
        refuse(.alreadyDone, 0, [TradeName(first: mine[0], second: mine[1])])
        #expect(game.phase == .naming)
    }

    @Test func guessesAreChecked() throws {
        var game = try newGame()
        try nameAll(&game)
        let right = rightGuess(game, label: 1)
        let own = rightGuess(game, label: 0)
        func refuse(_ error: RuleError, _ guesses: [Guess]) {
            #expect(throws: error) { try game.apply(.guess(seat: 0, guesses: guesses), catalog: catalog) }
        }
        refuse(.notYoursToRead, [own])
        refuse(.notYoursToRead, [Guess(label: 7)])
        refuse(.answeredTwice, [right, right])
        refuse(.matchedTwice, [Guess(label: 1, color: right.color), Guess(label: 2, color: right.color)])
        refuse(.matchedTwice, [Guess(label: 1, root: right.root), Guess(label: 2, root: right.root)])
        refuse(.noSuchPlace, [Guess(label: 1, color: 9)])
        refuse(.ownSecret, [Guess(label: 1, color: own.color)])
        refuse(.ownSecret, [Guess(label: 1, root: own.root)])
        try game.apply(.guess(seat: 0, guesses: []), catalog: catalog)
        #expect(throws: RuleError.wrongPhase) { try game.apply(.nextRound, catalog: catalog) }
    }

    @Test func aPartyPaysReaderAndNamer() throws {
        var game = try newGame()
        try nameAll(&game)
        // Player 1 reads player 2 fully and player 3's color only. Player 2 reads nothing. Player 3 reads player 1's name.
        var half = rightGuess(game, label: 2)
        half.root = nil
        var nameOnly = rightGuess(game, label: 0)
        nameOnly.color = nil
        try game.apply(.guess(seat: 0, guesses: [rightGuess(game, label: 1), half]), catalog: catalog)
        try game.apply(.guess(seat: 1, guesses: []), catalog: catalog)
        #expect(game.scores == [0, 0, 0])
        try game.apply(.guess(seat: 2, guesses: [nameOnly]), catalog: catalog)
        #expect(game.phase == .revealed)
        #expect(game.scores == [3 + 1, 2, 1 + 1])
        #expect(game.leaders == [0])
        let card = game.paintCard(catalog: catalog)
        #expect(card.count == 3)
        #expect(card[1].foundColor == [0] && card[1].foundRoot == [0])
        #expect(card[0].foundColor.isEmpty && card[0].foundRoot == [2])
    }

    @Test func aTeamReadsItsOwnNamer() throws {
        var game = try newGame(.teams, seats: 2)
        try nameAll(&game)
        #expect(game.round.labels(readBy: 0) == [0, 1, 2])
        #expect(game.round.labels(readBy: 1) == [3, 4, 5])
        #expect(throws: RuleError.notYoursToRead) {
            try game.apply(.guess(seat: 0, guesses: [Guess(label: 3)]), catalog: catalog)
        }
        try game.apply(.guess(seat: 0, guesses: (0..<3).map { rightGuess(game, label: $0) }), catalog: catalog)
        try game.apply(.guess(seat: 1, guesses: [rightGuess(game, label: 3)]), catalog: catalog)
        #expect(game.scores == [6, 2])
    }

    @Test func aSavedGameCarriesOn() throws {
        var game = try newGame(rounds: 2)
        try nameAll(&game)
        var restored = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(game))
        #expect(restored == game && restored.fits(catalog))
        for seat in 0..<3 {
            try game.apply(.guess(seat: seat, guesses: []), catalog: catalog)
            try restored.apply(.guess(seat: seat, guesses: []), catalog: catalog)
        }
        try game.apply(.nextRound, catalog: catalog)
        try restored.apply(.nextRound, catalog: catalog)
        #expect(restored == game)
    }
}

@Suite struct SeatViewTests {
    @Test func aPlayerSeesOnlyTheirOwnSecret() throws {
        var game = try newGame()
        let before = SeatView(game: game, seat: 1, catalog: catalog)
        #expect(before.secrets.count == 1 && before.rack.count == 12)
        #expect(before.labels.isEmpty)
        #expect(before.roots.map(\.root) == before.roots.map(\.root).sorted())
        let entry = try #require(catalog.book.entry(id: game.round.shelf[before.secrets[0].color]))
        #expect(entry.name == before.secrets[0].fullName)
        #expect(entry.root == before.roots[before.secrets[0].root].root)

        // One player hands in: nobody else may see the name yet.
        let rack = game.round.racks[0]
        try game.apply(.name(seat: 0, names: [TradeName(first: rack[0], second: rack[1])]), catalog: catalog)
        #expect(SeatView(game: game, seat: 1, catalog: catalog) == before)
    }

    @Test func aTeamsReadersDoNotSeeTheSecrets() throws {
        var game = try newGame(.teams, seats: 2)
        #expect(SeatView(game: game, seat: 0, catalog: catalog).secrets.count == 3)
        try nameAll(&game)
        let view = SeatView(game: game, seat: 0, catalog: catalog)
        #expect(view.secrets.isEmpty && view.rack.isEmpty)
        #expect(view.labels.map(\.author) == [0, 0, 0])
    }
}
