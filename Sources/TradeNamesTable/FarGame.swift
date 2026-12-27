import ColorBook
import Foundation
import TradeNamesCore

/// How a far game is set up by whoever begins it.
public struct FarOptions: Hashable, Sendable {
    public static let peopleCounts = 2...5
    public static let mostBots = 3

    /// How many people play, the one who begins it included. The first seats are theirs.
    public private(set) var people: Int
    public private(set) var bots: Int
    public private(set) var rounds: Int

    /// Keeps every number within what the rules allow, with bots to fill a table that is too small.
    public init(people: Int = 2, bots: Int = 1, rounds: Int = 2) {
        self.people = min(max(people, Self.peopleCounts.lowerBound), Self.peopleCounts.upperBound)
        self.bots = min(max(bots, Self.fewestBots(with: self.people)), Self.mostBots)
        self.rounds = min(max(rounds, GameSetup.roundCounts.lowerBound), GameSetup.roundCounts.upperBound)
    }

    public static func fewestBots(with people: Int) -> Int {
        max(0, GameMode.party.seatCounts.lowerBound - people)
    }
}

/// What travels between devices: the deal's seed, and everything done since. The device that opens it plays it all again
/// by the rules, so a parcel can't say anything that the rules don't allow. No names travel in it.
public struct FarParcel: Codable, Hashable, Sendable {
    /// Goes up whenever the same seed would deal a different game: a change to the deal, the word tiles, or the rules.
    public static let version = 1
    public static let catalog = Catalog.ridgway
    static let botNames = ["Mabel", "Otis", "Pearl"]

    public let version: Int
    public let people: Int
    public let bots: Int
    public let rounds: Int
    public let seed: UInt64
    public internal(set) var actions: [Action]

    public init(options: FarOptions, seed: UInt64) {
        version = Self.version
        people = options.people
        bots = options.bots
        rounds = options.rounds
        self.seed = seed
        actions = []
    }

    public enum Problem: Error, Hashable, Sendable {
        /// It comes from a newer or an older version of the game.
        case otherVersion
        case unreadable
    }

    private struct Label: Decodable { let version: Int }

    public init(data: Data) throws(Problem) {
        // The version is read by itself first, because another version may write things this one has never heard of.
        guard let label = try? JSONDecoder().decode(Label.self, from: data) else { throw .unreadable }
        guard label.version == Self.version else { throw .otherVersion }
        guard let parcel = try? JSONDecoder().decode(FarParcel.self, from: data) else { throw .unreadable }
        self = parcel
    }

    public func data() throws -> Data { try JSONEncoder().encode(self) }

    /// The game before anyone has done anything.
    func deal() throws(Problem) -> Game {
        guard FarOptions.peopleCounts.contains(people), (0...FarOptions.mostBots).contains(bots) else {
            throw .unreadable
        }
        let seats =
            (0..<people).map { SeatSetup(name: "Player \($0 + 1)") }
            + Self.botNames.prefix(bots).map { SeatSetup(name: $0, controller: .bot(.clerk)) }
        do {
            return try Game(setup: GameSetup(seats: seats, rounds: rounds, seed: seed), catalog: Self.catalog)
        } catch { throw .unreadable }
    }

    /// Whether this is the other parcel with more done, or the same one.
    func continues(_ other: FarParcel) -> Bool {
        var start = self
        start.actions = Array(actions.prefix(other.actions.count))
        return start == other
    }
}

/// One player's seat in a game with people far away.
///
/// Turns go round the table one at a time. The one who hands in the last name goes on to match first, so nobody waits for
/// a device that has just been played on. Bots play as soon as they can, on the device that let them. Every player sees
/// the answers of each round before anything later.
public struct FarGame: Hashable, Identifiable, Sendable {
    public let id: String
    public let seat: Int
    public private(set) var parcel: FarParcel
    public private(set) var game: Game
    /// How many rounds' answers the player has looked at and left.
    public private(set) var seenRounds = 0
    /// Whether the player has put the finished game away.
    public private(set) var isPutAway = false
    /// Whether the turn is this player's, as whatever carries the game last said.
    public private(set) var holdsTurn: Bool
    /// The person whose seat was played last.
    private var lastPlayed = 0

    /// Begins a game.
    public init(id: String, seat: Int, options: FarOptions, seed: UInt64) throws(FarParcel.Problem) {
        try self.init(id: id, seat: seat, parcel: FarParcel(options: options, seed: seed), holdsTurn: true)
    }

    /// Joins a game, or opens one that this device has not seen before.
    public init(id: String, seat: Int, parcel: FarParcel, holdsTurn: Bool) throws(FarParcel.Problem) {
        guard (0..<parcel.people).contains(seat) else { throw .unreadable }
        self.id = id
        self.seat = seat
        self.parcel = parcel
        self.holdsTurn = holdsTurn
        game = try parcel.deal()
        for action in parcel.actions {
            do { try game.apply(action, catalog: FarParcel.catalog) } catch { throw .unreadable }
            note(action)
        }
        // The answers just out may be news. Anything before them was seen on another device.
        seenRounds = max(0, game.completedRounds - 1)
        if parcel.actions.isEmpty {
            settle()
        } else if game.phase == .revealed || botToPlay != nil {
            // Whoever sent it should have let the bots play and dealt the next round.
            throw .unreadable
        }
        if holdsTurn { coverSkippedSeats() }
    }

    // MARK: - Whose turn it is

    /// The person whose turn it is, or nil when the game is over.
    public var expected: Int? {
        (0..<parcel.people).map { (lastPlayed + $0) % parcel.people }.first { game.isWaiting(on: $0) }
    }

    /// The other people, in the order in which they could be given the turn.
    public var othersInOrder: [Int] {
        let first = expected ?? seat
        return (0..<parcel.people).map { (first + $0) % parcel.people }.filter { $0 != seat }
    }

    public var isComplete: Bool { game.phase == .finished }

    public var stage: TableSession.Stage {
        if seenRounds < game.completedRounds { return .reveal(round: seenRounds) }
        if isComplete { return .paintCard }
        guard expected == seat else { return .waiting(seat: expected) }
        guard holdsTurn else { return .waiting(seat: nil) }
        return game.phase == .naming ? .naming(seat: seat) : .guessing(seat: seat)
    }

    /// Whether there is something here for the player to do or to see.
    public var wantsPlayer: Bool {
        if case .waiting = stage { return false }
        return !isPutAway
    }

    // MARK: - Playing

    /// Does what the player chose, and everything that follows from it.
    public mutating func perform(_ action: Action) throws(RuleError) {
        guard holdsTurn, expected == seat else { throw .wrongPhase }
        guard action.seat == seat else { throw .noSuchSeat }
        try play(action)
        settle()
    }

    mutating func leaveReveal() { seenRounds = min(seenRounds + 1, game.completedRounds) }

    mutating func putAway() { isPutAway = isComplete }

    /// Has a bot play for people who have left, up to the next one who hasn't. Do this before the turn is sent on.
    public mutating func cover(_ absent: Set<Int>) {
        while let next = expected, next != seat, absent.contains(next) { playBot(in: next) }
    }

    /// Whoever holds the turn stands in for everyone who was passed over to give it to them: people who left, or who let
    /// their time run out.
    private mutating func coverSkippedSeats() {
        while let next = expected, next != seat { playBot(in: next) }
    }

    /// Plays this seat as a bot would, for tests and for the stand-in that UI tests play against.
    public mutating func playItself() {
        while holdsTurn, expected == seat { playBot(in: seat) }
    }

    private var botToPlay: Int? { (parcel.people..<game.seatCount).first { game.isWaiting(on: $0) } }

    private mutating func playBot(in seat: Int) {
        do { try play(game.botAction(seat: seat, catalog: FarParcel.catalog)) } catch {
            preconditionFailure("A bot broke the rules: \(error)")
        }
        settle()
    }

    /// Lets the bots play, and puts each finished round away.
    private mutating func settle() {
        while true {
            if game.phase == .revealed {
                do { try play(.nextRound) } catch { preconditionFailure("A finished round would not close: \(error)") }
            } else if let bot = botToPlay {
                do { try play(game.botAction(seat: bot, catalog: FarParcel.catalog)) } catch {
                    preconditionFailure("A bot broke the rules: \(error)")
                }
            } else {
                return
            }
        }
    }

    private mutating func play(_ action: Action) throws(RuleError) {
        try game.apply(action, catalog: FarParcel.catalog)
        parcel.actions.append(action)
        note(action)
    }

    private mutating func note(_ action: Action) {
        if let seat = action.seat, seat < parcel.people { lastPlayed = seat }
    }

    // MARK: - Keeping in step

    /// Takes in what came from outside. What this device has done and not yet sent is kept while the two agree. Where they
    /// disagree, the one from outside wins: the player went on with another device, or their time ran out.
    public mutating func receive(_ sent: FarParcel, holdsTurn: Bool) throws(FarParcel.Problem) {
        if parcel != sent {
            if parcel.continues(sent) {
                self.holdsTurn = holdsTurn
                return
            }
            var news = try FarGame(id: id, seat: seat, parcel: sent, holdsTurn: false)
            news.seenRounds = min(seenRounds, news.game.completedRounds)
            self = news
        }
        self.holdsTurn = holdsTurn
        if holdsTurn { coverSkippedSeats() }
    }

    /// Notes whose turn it is while nothing has been sent yet.
    mutating func hold(_ holdsTurn: Bool) { self.holdsTurn = holdsTurn }

    /// Whether this device has something to send, given what the others already have.
    public func isOwed(over sent: FarParcel?) -> Bool {
        guard holdsTurn, expected != seat, !parcel.actions.isEmpty else { return false }
        guard let sent else { return true }
        return parcel != sent && parcel.continues(sent)
    }
}

extension Action {
    /// The seat that does this, or nil when the table does.
    var seat: Int? {
        switch self {
        case .name(let seat, _), .guess(let seat, _): seat
        case .nextRound: nil
        }
    }
}

/// On disk, a far game is its parcel and what the player has seen. The game itself is always played again.
extension FarGame: Codable {
    private enum CodingKeys: String, CodingKey { case id, seat, parcel, seenRounds, isPutAway }

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            id: saved.decode(String.self, forKey: .id), seat: saved.decode(Int.self, forKey: .seat),
            parcel: saved.decode(FarParcel.self, forKey: .parcel), holdsTurn: false)
        seenRounds = min(try saved.decode(Int.self, forKey: .seenRounds), game.completedRounds)
        isPutAway = try saved.decode(Bool.self, forKey: .isPutAway)
    }

    public func encode(to encoder: any Encoder) throws {
        var saved = encoder.container(keyedBy: CodingKeys.self)
        try saved.encode(id, forKey: .id)
        try saved.encode(seat, forKey: .seat)
        try saved.encode(parcel, forKey: .parcel)
        try saved.encode(seenRounds, forKey: .seenRounds)
        try saved.encode(isPutAway, forKey: .isPutAway)
    }
}
