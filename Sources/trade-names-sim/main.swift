import ColorBook
import Foundation
import TradeNamesBots
import TradeNamesCore

// Plays whole games with bots in every seat, and reports how often trade names are read.
//   swift run -c release trade-names-sim [games] [--show]
let games = CommandLine.arguments.dropFirst().compactMap { Int($0) }.first ?? 200
let catalog = Catalog.ridgway

struct Tally {
    var halves = 0, colors = 0, roots = 0, both = 0, families = 0, wins = [Int](repeating: 0, count: 8)
}

func play(mode: GameMode, levels: [BotLevel], seed: UInt64, random: Bool = false) throws -> Game {
    let seats = levels.enumerated().map { SeatSetup(name: "Bot \($0.offset + 1)", controller: .bot($0.element)) }
    var game = try Game(setup: GameSetup(mode: mode, seats: seats, rounds: 1, seed: seed), catalog: catalog)
    var rng = SeededRNG(seed: seed ^ 0xB07)
    for (seat, level) in levels.enumerated() {
        let view = SeatView(game: game, seat: seat, catalog: catalog)
        var names = Bot(level: level, catalog: catalog).names(for: view, seed: rng.nextUInt64())
        if random {
            let words = rng.shuffled(view.rack.map(\.id))
            names = names.indices.map { TradeName(first: words[$0 * 2], second: words[$0 * 2 + 1]) }
        }
        try game.apply(.name(seat: seat, names: names), catalog: catalog)
    }
    for (seat, level) in levels.enumerated() {
        let view = SeatView(game: game, seat: seat, catalog: catalog)
        let guesses = Bot(level: level, catalog: catalog).guesses(for: view, seed: rng.nextUInt64())
        try game.apply(.guess(seat: seat, guesses: guesses), catalog: catalog)
    }
    return game
}

func report(_ title: String, mode: GameMode, levels: [BotLevel], random: Bool = false) throws {
    var tally = Tally()
    for seed in 0..<UInt64(games) {
        let game = try play(mode: mode, levels: levels, seed: seed, random: random)
        for guess in game.round.guesses.compactMap({ $0 }).joined() {
            let color = game.round.colorIsRight(guess)
            let root = game.round.rootIsRight(guess)
            tally.halves += 1
            tally.colors += color ? 1 : 0
            tally.roots += root ? 1 : 0
            tally.both += color && root ? 1 : 0
            if let place = guess.color, place / 3 == game.round.target(ofLabel: guess.label) / 3 { tally.families += 1 }
        }
        for seat in game.leaders { tally.wins[seat] += 1 }
    }
    func percent(_ count: Int) -> String { "\(count * 100 / max(tally.halves, 1))%" }
    print(
        "\(title): color \(percent(tally.colors)), name \(percent(tally.roots)), both \(percent(tally.both)),",
        "right family \(percent(tally.families)), wins or ties by seat \(tally.wins.prefix(levels.count))")
}

for level in BotLevel.allCases {
    for seats in [3, 5, 8] {
        try report("\(level) x\(seats)", mode: .party, levels: Array(repeating: level, count: seats))
    }
}
try report("mixed x3", mode: .party, levels: [.apprentice, .clerk, .colorist])
try report("random words x5", mode: .party, levels: Array(repeating: .clerk, count: 5), random: true)

if CommandLine.arguments.contains("--show") {
    for seed in 0..<8 {
        let game = try play(mode: .party, levels: [.colorist, .colorist, .colorist, .colorist], seed: UInt64(seed))
        print("--", SeatView(game: game, seat: 0, catalog: catalog).roots.map(\.root).joined(separator: ", "))
        for entry in game.paintCard(catalog: catalog) {
            print(
                "  ", entry.tradeName, "->", entry.realName, entry.srgb.hex, "color", entry.foundColor.count, "name",
                entry.foundRoot.count)
        }
    }
}
