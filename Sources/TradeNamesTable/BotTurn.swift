import ColorBook
import TradeNamesBots
import TradeNamesCore

extension Game {
    /// What a bot would do in a seat now. A person's seat gets a middling bot, for someone who has left.
    func botAction(seat: Int, catalog: Catalog) -> Action {
        var level = BotLevel.clerk
        if case .bot(let chosen) = setup.seats[seat].controller { level = chosen }
        let bot = Bot(level: level, catalog: catalog)
        let view = SeatView(game: self, seat: seat, catalog: catalog)
        let turn = UInt64(rounds.count * 100 + seat * 2 + (phase == .naming ? 0 : 1))
        let seed = SeededRNG.dealSeed(sessionSeed: ~setup.seed, index: turn)
        return phase == .naming
            ? .name(seat: seat, names: bot.names(for: view, seed: seed))
            : .guess(seat: seat, guesses: bot.guesses(for: view, seed: seed))
    }
}
