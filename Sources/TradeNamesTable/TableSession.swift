import ColorBook
import Foundation
import Observation
import TradeNamesBots
import TradeNamesCore

/// A game as this device shows it: whose turn it is, what they may see, and what they have half finished. The device is
/// passed round a table, or it is one player's seat in a game with people far away, or it teaches the first game.
@MainActor @Observable
public final class TableSession {
    public enum Stage: Hashable, Sendable {
        /// The device is changing hands. Nothing secret is on the screen.
        case handOff(seat: Int)
        case naming(seat: Int)
        case guessing(seat: Int)
        /// The answers of a round, counted from zero.
        case reveal(round: Int)
        case paintCard
        /// Nothing to do until someone far away has played. Nobody is named when it is not known who is next.
        case waiting(seat: Int?)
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
    public private(set) var stage: Stage = .paintCard
    private(set) var draftNames: [DraftName] = []
    public private(set) var activeSlot = Slot(name: 0, word: 0)
    public private(set) var draftGuesses: [Int: Guess] = [:]
    public private(set) var selectedLabel: Int?
    /// The seat that last held the device, so nobody is asked to hand it to themselves.
    private var holder: Int?
    /// The game's other half, when the players are far apart.
    public private(set) var far: FarGame?
    /// What Game Center calls each person in a far game.
    private var farNames: [String?] = []
    /// Called after everything the player does in a far game.
    @ObservationIgnored public var didPlayFar: (FarGame) -> Void = { _ in }
    /// The lesson being taught, if this is one.
    public private(set) var lesson: Lesson?

    public init(setup: GameSetup, catalog: Catalog = .ridgway) throws(RuleError) {
        self.catalog = catalog
        game = try Game(setup: setup, catalog: catalog)
        moveOn()
    }

    /// One player's seat in a game with people far away.
    public init(far: FarGame, names: [String?]) {
        catalog = FarParcel.catalog
        game = far.game
        self.far = far
        farNames = names
        moveOn()
    }

    /// The first game, which explains itself.
    public init(lesson: Lesson) {
        catalog = Lesson.catalog
        guard let game = try? Game(setup: Lesson.setup, catalog: Lesson.catalog) else {
            preconditionFailure("The lesson can't be dealt")
        }
        self.game = game
        self.lesson = lesson
        moveOn()
    }

    /// Takes in what came from far away. A turn that is half finished stays as it is unless the game has moved on.
    public func receive(_ news: FarGame, names: [String?]) {
        guard news.id == far?.id else { return }
        let isSameTurn = news.stage == far?.stage && news.game.rounds.count == game.rounds.count
        far = news
        farNames = names
        game = news.game
        if !isSameTurn { moveOn() }
    }

    // MARK: - Reading

    /// The seats that people play on this device.
    public var people: [Int] {
        far.map { [$0.seat] } ?? game.setup.seats.indices.filter { game.setup.seats[$0].controller == .person }
    }

    /// Whether there is nothing to do here until someone far away has played.
    public var isWaiting: Bool {
        if case .waiting = stage { return true }
        return false
    }

    /// The seat whose secrets are on the screen, if any.
    public var activeSeat: Int? {
        switch stage {
        case .naming(let seat), .guessing(let seat): seat
        case .handOff, .reveal, .paintCard, .waiting: nil
        }
    }

    public var view: SeatView? { activeSeat.map { SeatView(game: game, seat: $0, catalog: catalog) } }

    public func name(of seat: Int) -> String {
        guard let far, seat < far.parcel.people else { return game.setup.seats[seat].name }
        if seat == far.seat { return "You" }
        return (farNames.indices.contains(seat) ? farNames[seat] : nil) ?? "Player \(seat + 1)"
    }

    /// The score as this device may show it: a player who is still looking at an earlier round sees no later one.
    public var scores: [Int] {
        if case .reveal(let round) = stage { return game.scores(after: round + 1) }
        return game.scores
    }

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

    /// Leaves the answers of a round.
    public func nextRound() throws(RuleError) {
        guard case .reveal = stage else { throw .wrongPhase }
        if far == nil {
            try game.apply(.nextRound, catalog: catalog)
        } else {
            far?.leaveReveal()
            tellFar()
        }
        moveOn()
    }

    /// Puts the paint card of a far game away for good.
    public func putAway() {
        guard stage == .paintCard, far != nil else { return }
        far?.putAway()
        tellFar()
    }

    private func perform(_ action: Action) throws(RuleError) {
        if far == nil {
            try game.apply(action, catalog: catalog)
        } else {
            try far?.perform(action)
            tellFar()
        }
        moveOn()
    }

    private func tellFar() {
        guard let far else { return }
        game = far.game
        didPlayFar(far)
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
            selectedLabel = lesson == nil ? labels.first : Lesson.guidedLabel
        }
    }

    /// Lets the bots play, then finds the next person with something to do.
    private func moveOn() {
        draftNames = []
        draftGuesses = [:]
        selectedLabel = nil
        if let far {
            stage = far.stage
            if let activeSeat { begin(seat: activeSeat) }
            return
        }
        while let bot = game.setup.seats.indices.first(where: { game.isWaiting(on: $0) && !people.contains($0) }) {
            playBot(seat: bot)
        }
        guard let seat = people.first(where: { game.isWaiting(on: $0) }) else {
            stage = game.phase == .finished ? .paintCard : .reveal(round: game.rounds.count - 1)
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
        let action =
            lesson == nil ? game.botAction(seat: seat, catalog: catalog) : Lesson.rivalAction(seat: seat, in: game)
        do { try game.apply(action, catalog: catalog) } catch { preconditionFailure("A bot broke the rules: \(error)") }
    }

    // MARK: - The lesson

    /// What the lesson asks for now.
    public var lessonStep: Lesson.Step? { lesson?.step(in: self) }

    /// Whether the lesson lets the player do this now. Outside the lesson, everything is allowed.
    private func allows(_ target: Lesson.Target) -> Bool { lessonStep?.allows(target) ?? true }

    /// Goes on from a card that only had to be read.
    public func readLessonCard() {
        if lessonStep == .secret { lesson?.hasReadSecret = true }
    }

    // MARK: - Building names

    public var canSubmitNames: Bool {
        !draftNames.isEmpty && draftNames.allSatisfy { $0.first != nil && $0.second != nil } && allows(.submitNames)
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
        guard draftNames.indices.contains(slot.name), (0...1).contains(slot.word), lesson == nil else { return }
        activeSlot = slot
    }

    /// Puts a word in the chosen slot, or takes it back if it is already in use.
    public func tap(tile: Int) {
        guard case .naming(let seat) = stage, game.round.racks[seat].contains(tile), allows(.tile(tile)) else { return }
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
        guard draftNames.indices.contains(name), lesson == nil else { return }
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
        try perform(.name(seat: seat, names: names))
    }

    // MARK: - Matching

    public var canSubmitGuesses: Bool { allows(.submitGuesses) }

    public var blankHalves: Int {
        draftGuesses.values.reduce(0) { $0 + ($1.color == nil ? 1 : 0) + ($1.root == nil ? 1 : 0) }
    }

    public func select(label: Int) {
        if draftGuesses[label] != nil, allows(.label(label)) { selectedLabel = label }
    }

    /// The trade name that a color or a real name has been given to.
    public func label(withColor color: Int) -> Int? { draftGuesses.values.first { $0.color == color }?.label }
    public func label(withRoot root: Int) -> Int? { draftGuesses.values.first { $0.root == root }?.label }

    /// Gives a color to the chosen trade name. It leaves any other name that had it, and choosing it again
    /// takes it back.
    public func choose(color: Int) {
        guard let label = selectedLabel, let view, !view.secrets.contains(where: { $0.color == color }),
            allows(.color(color))
        else { return }
        let owner = self.label(withColor: color)
        if let owner { draftGuesses[owner]?.color = nil }
        if owner != label { draftGuesses[label]?.color = color }
    }

    /// Gives a real name to the chosen trade name, in the same way.
    public func choose(root: Int) {
        guard let label = selectedLabel, let view, !view.secrets.contains(where: { $0.root == root }),
            allows(.root(root))
        else { return }
        let owner = self.label(withRoot: root)
        if let owner { draftGuesses[owner]?.root = nil }
        if owner != label { draftGuesses[label]?.root = root }
    }

    public func submitGuesses() throws(RuleError) {
        guard case .guessing(let seat) = stage else { throw .wrongPhase }
        try perform(.guess(seat: seat, guesses: Array(draftGuesses.values)))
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
