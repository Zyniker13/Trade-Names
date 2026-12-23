import Testing
import TradeNamesCore

@testable import TradeNamesBots

@Suite struct BotTests {
    static let catalog = Catalog.ridgway

    /// Plays one round and returns how many halves were right, of how many.
    static func play(_ levels: [BotLevel], seed: UInt64, shuffled: Bool = false) throws -> (right: Int, halves: Int) {
        let seats = levels.map { SeatSetup(name: "Bot", controller: .bot($0)) }
        var game = try Game(setup: GameSetup(seats: seats, rounds: 1, seed: seed), catalog: catalog)
        for (seat, level) in levels.enumerated() {
            let view = SeatView(game: game, seat: seat, catalog: catalog)
            let names =
                shuffled
                ? [TradeName(first: view.rack[0].id, second: view.rack[1].id)]
                : Bot(level: level, catalog: catalog).names(for: view, seed: seed)
            try game.apply(.name(seat: seat, names: names), catalog: catalog)
        }
        for (seat, level) in levels.enumerated() {
            let view = SeatView(game: game, seat: seat, catalog: catalog)
            let bot = Bot(level: level, catalog: catalog)
            let guesses = bot.guesses(for: view, seed: seed)
            #expect(guesses.count == view.labels.count)
            #expect(guesses == bot.guesses(for: view, seed: seed))
            try game.apply(.guess(seat: seat, guesses: guesses), catalog: catalog)
        }
        return (game.round.points.reduce(0, +) / 2, levels.count * (levels.count - 1) * 2)
    }

    static func rate(_ levels: [BotLevel], shuffled: Bool = false) throws -> Int {
        var right = 0
        var halves = 0
        for seed in 0..<100 {
            let result = try play(levels, seed: UInt64(seed), shuffled: shuffled)
            right += result.right
            halves += result.halves
        }
        return right * 100 / halves
    }

    @Test func aGoodNameCanBeReadAndARandomOneCannot() throws {
        let apprentice = try Self.rate([.apprentice, .apprentice, .apprentice, .apprentice])
        let clerk = try Self.rate([.clerk, .clerk, .clerk, .clerk])
        let colorist = try Self.rate([.colorist, .colorist, .colorist, .colorist])
        let random = try Self.rate([.clerk, .clerk, .clerk, .clerk], shuffled: true)
        #expect(random < 35)
        #expect(apprentice > random + 20)
        #expect(clerk > apprentice + 4)
        #expect(colorist > clerk + 3)
        #expect(colorist < 95)
    }

    @Test func botsNeverBreakARule() throws {
        for seed in 0..<100 {
            _ = try Self.play(
                [.apprentice, .clerk, .colorist, .clerk, .apprentice, .clerk, .colorist, .clerk],
                seed: UInt64(seed + 1_000))
        }
    }
}
