import ColorBook
import Foundation
import Observation
import TradeNamesBots
import TradeNamesCore

/// One device passed round a table: whose turn it is, what they may see, and what they have half finished.
@MainActor @Observable
public final class TableSession {
    public enum Stage: Hashable, Sendable {
        /// The device is changing hands. Nothing secret is on the screen.
        case handOff(seat: Int)
        case naming(seat: Int)
        case guessing(seat: Int)
        case reveal
        case paintCard
    }

    /// A trade name while a player is still building it.
    struct DraftName: Hashable, Sendable {
        var first: Int?
        var second: Int?

        subscript(word: Int) -> Int? {
            get { word == 0 ? first : second }
            set { if word == 0 { first = newValue } else { second = newValue } }
        }
    }

    /// One of the two words of one of the names being built.
    public struct Slot: Hashable, Sendable {
        public let name: Int
        public let word: Int

        public init(name: Int, word: Int) {
            self.name = name
            self.word = word
        }
    }

    public let catalog: Catalog
    public private(set) var game: Game
    public private(set) var stage: Stage = .reveal
    private(set) var draftNames: [DraftName] = []
    public private(set) var activeSlot = Slot(name: 0, word: 0)
    public private(set) var draftGuesses: [Int: Guess] = [:]
    public private(set) var selectedLabel: Int?
    /// The seat that last held the device, so nobody is asked to hand it to themselves.
    private var holder: Int?

    public init(setup: GameSetup, catalog: Catalog = .ridgway) throws(RuleError) {
        self.catalog = catalog
        game = try Game(setup: setup, catalog: catalog)
        moveOn()
    }

    // MARK: - Reading

    public var people: [Int] { game.setup.seats.indices.filter { game.setup.seats[$0].controller == .person } }

    /// The seat whose secrets are on the screen, if any.
    public var activeSeat: Int? {
        switch stage {
        case .naming(let seat), .guessing(let seat): seat
        case .handOff, .reveal, .paintCard: nil
        }
    }

    public var view: SeatView? { activeSeat.map { SeatView(game: game, seat: $0, catalog: catalog) } }

    public func name(of seat: Int) -> String { game.setup.seats[seat].name }

    // MARK: - Turns

    /// The next player has the device and is ready to look.
    public func takeDevice() {
        guard case .handOff(let seat) = stage else { return }
        begin(seat: seat)
    }

    /// Hides the current player's secrets again, for example when the app leaves the screen.
    public func cover() {
        guard let seat = activeSeat, people.count > 1 else { return }
        stage = .handOff(seat: seat)
    }

    public func nextRound() throws(RuleError) {
        try game.apply(.nextRound, catalog: catalog)
        moveOn()
    }

    private func begin(seat: Int) {
        if holder != seat || !hasDraft(for: seat) { clearDrafts(for: seat) }
        holder = seat
        stage = game.phase == .naming ? .naming(seat: seat) : .guessing(seat: seat)
    }

    /// Whether the drafts on hand belong to this seat's present turn.
    private func hasDraft(for seat: Int) -> Bool {
        game.phase == .naming ? !draftNames.isEmpty : selectedLabel != nil
    }

    private func clearDrafts(for seat: Int) {
        draftNames = []
        draftGuesses = [:]
        selectedLabel = nil
        activeSlot = Slot(name: 0, word: 0)
        if game.phase == .naming {
            draftNames = game.round.secrets[seat].map { _ in DraftName() }
        } else {
            let labels = game.round.labels(readBy: seat)
            draftGuesses = Dictionary(uniqueKeysWithValues: labels.map { ($0, Guess(label: $0)) })
            selectedLabel = labels.first
        }
    }

    /// Lets the bots play, then finds the next person with something to do.
    private func moveOn() {
        draftNames = []
        draftGuesses = [:]
        selectedLabel = nil
        while let bot = game.setup.seats.indices.first(where: { game.isWaiting(on: $0) && !people.contains($0) }) {
            playBot(seat: bot)
        }
        guard let seat = people.first(where: { game.isWaiting(on: $0) }) else {
            stage = game.phase == .finished ? .paintCard : .reveal
            return
        }
        // In teams the readers follow their namer, so the device always changes hands.
        if people.count == 1 || (holder == seat && game.setup.mode == .party) {
            begin(seat: seat)
        } else {
            stage = .handOff(seat: seat)
        }
    }

    private func playBot(seat: Int) {
        guard case .bot(let level) = game.setup.seats[seat].controller else { return }
        let bot = Bot(level: level, catalog: catalog)
        let view = SeatView(game: game, seat: seat, catalog: catalog)
        let turn = UInt64(game.rounds.count * 100 + seat * 2 + (game.phase == .naming ? 0 : 1))
        let seed = SeededRNG.dealSeed(sessionSeed: ~game.setup.seed, index: turn)
        let action: Action =
            game.phase == .naming
            ? .name(seat: seat, names: bot.names(for: view, seed: seed))
            : .guess(seat: seat, guesses: bot.guesses(for: view, seed: seed))
        do { try game.apply(action, catalog: catalog) } catch { preconditionFailure("A bot broke the rules: \(error)") }
    }

    // MARK: - Building names

    public var canSubmitNames: Bool {
        !draftNames.isEmpty && draftNames.allSatisfy { $0.first != nil && $0.second != nil }
    }

    /// Where a word sits in the names being built, if it is in one.
    public func slot(of tile: Int) -> Slot? {
        for (name, draft) in draftNames.enumerated() {
            if draft.first == tile { return Slot(name: name, word: 0) }
            if draft.second == tile { return Slot(name: name, word: 1) }
        }
        return nil
    }

    /// The tile in a slot, or nil if it is empty or the turn is over. A screen may still be drawing the slots of a
    /// turn that has just been handed in.
    public func tile(in slot: Slot) -> Int? {
        draftNames.indices.contains(slot.name) ? draftNames[slot.name][slot.word] : nil
    }

    public func select(slot: Slot) {
        guard draftNames.indices.contains(slot.name), (0...1).contains(slot.word) else { return }
        activeSlot = slot
    }

    /// Puts a word in the chosen slot, or takes it back if it is already in use.
    public func tap(tile: Int) {
        guard case .naming(let seat) = stage, game.round.racks[seat].contains(tile) else { return }
        if let used = slot(of: tile) {
            draftNames[used.name][used.word] = nil
            activeSlot = used
            return
        }
        draftNames[activeSlot.name][activeSlot.word] = tile
        if let empty = firstEmptySlot { activeSlot = empty }
    }

    /// Trades the two words of a name.
    public func swapWords(of name: Int) {
        guard draftNames.indices.contains(name) else { return }
        draftNames[name] = DraftName(first: draftNames[name].second, second: draftNames[name].first)
    }

    private var firstEmptySlot: Slot? {
        for name in draftNames.indices {
            for word in 0...1 where draftNames[name][word] == nil { return Slot(name: name, word: word) }
        }
        return nil
    }

    public func submitNames() throws(RuleError) {
        guard case .naming(let seat) = stage else { throw .wrongPhase }
        let names = draftNames.compactMap { draft -> TradeName? in
            guard let first = draft.first, let second = draft.second else { return nil }
            return TradeName(first: first, second: second)
        }
        try game.apply(.name(seat: seat, names: names), catalog: catalog)
        moveOn()
    }

    // MARK: - Matching

    public var blankHalves: Int {
        draftGuesses.values.reduce(0) { $0 + ($1.color == nil ? 1 : 0) + ($1.root == nil ? 1 : 0) }
    }

    public func select(label: Int) {
        if draftGuesses[label] != nil { selectedLabel = label }
    }

    /// The trade name that a color or a real name has been given to.
    public func label(withColor color: Int) -> Int? { draftGuesses.values.first { $0.color == color }?.label }
    public func label(withRoot root: Int) -> Int? { draftGuesses.values.first { $0.root == root }?.label }

    /// Gives a color to the chosen trade name. It leaves any other name that had it, and choosing it again
    /// takes it back.
    public func choose(color: Int) {
        guard let label = selectedLabel, let view, !view.secrets.contains(where: { $0.color == color }) else { return }
        let owner = self.label(withColor: color)
        if let owner { draftGuesses[owner]?.color = nil }
        if owner != label { draftGuesses[label]?.color = color }
    }

    /// Gives a real name to the chosen trade name, in the same way.
    public func choose(root: Int) {
        guard let label = selectedLabel, let view, !view.secrets.contains(where: { $0.root == root }) else { return }
        let owner = self.label(withRoot: root)
        if let owner { draftGuesses[owner]?.root = nil }
        if owner != label { draftGuesses[label]?.root = root }
    }

    public func submitGuesses() throws(RuleError) {
        guard case .guessing(let seat) = stage else { throw .wrongPhase }
        try game.apply(.guess(seat: seat, guesses: Array(draftGuesses.values)), catalog: catalog)
        moveOn()
    }

    // MARK: - Saving

    private struct Saved: Codable {
        var version = 1
        var book: String
        var game: Game
    }

    /// The game as data. Half-finished turns are not kept.
    public func save() throws -> Data { try JSONEncoder().encode(Saved(book: catalog.book.id, game: game)) }

    /// Reopens a saved game, or returns nil if it was saved with another book or an older version.
    public init?(saved data: Data, catalog: Catalog = .ridgway) {
        guard let saved = try? JSONDecoder().decode(Saved.self, from: data), saved.version == 1,
            saved.book == catalog.book.id, saved.game.fits(catalog)
        else { return nil }
        self.catalog = catalog
        game = saved.game
        moveOn()
    }
}
