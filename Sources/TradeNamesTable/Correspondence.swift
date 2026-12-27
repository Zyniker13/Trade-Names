import Foundation
import Observation
import TradeNamesCore

/// Someone who can be asked to play.
public struct Friend: Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// One match as the service that carries it sees it.
public struct PostedMatch: Hashable, Identifiable, Sendable {
    public let id: String
    public var seat: Int
    /// What the service calls each person, by seat. Nil for a seat that nobody has taken yet.
    public var names: [String?]
    /// People who gave the game up or refused it.
    public var left: Set<Int>
    public var isPlayersTurn: Bool
    public var isOver: Bool
    /// The last parcel sent, or nothing before the first.
    public var data: Data

    public init(
        id: String, seat: Int, names: [String?], left: Set<Int> = [], isPlayersTurn: Bool, isOver: Bool = false,
        data: Data = Data()
    ) {
        self.id = id
        self.seat = seat
        self.names = names
        self.left = left
        self.isPlayersTurn = isPlayersTurn
        self.isOver = isOver
        self.data = data
    }
}

/// What carries parcels between players: Game Center in the app, and a table top in the tests.
@MainActor
public protocol PostOffice: AnyObject {
    /// Whether the player is signed in.
    var isOpen: Bool { get }
    func friends() async -> [Friend]
    func matches() async throws -> [PostedMatch]
    /// Begins a match. Seats that no friend was asked to take go to anyone who wants the same kind of game, so it may turn
    /// out to be a match that someone else began.
    func begin(with friends: [Friend], options: FarOptions) async throws -> PostedMatch
    /// Sends a parcel and hands the turn on, to the first of these seats that will take it.
    func pass(_ id: String, data: Data, to seats: [Int]) async throws
    /// Sends the last parcel and ends the match.
    func finish(_ id: String, data: Data, winners: Set<Int>) async throws
    /// Gives a match up if it is still going, and forgets it.
    func leave(_ id: String) async throws
}

/// Keeps the player's far games in step with the post office. What a player does is kept on the device first and sent
/// after, so nothing is lost when there is no connection.
@MainActor @Observable
public final class Correspondence {
    /// How a game stands, for the list at home.
    public enum State: Hashable, Sendable {
        case yours
        /// Waiting for a seat, or for nobody that can be named.
        case waiting(String?)
        /// Finished here, and not yet sent.
        case unsent
        case everyoneLeft
        /// The others play a newer or an older version of the game.
        case otherVersion
        case unreadable
    }

    public struct Row: Hashable, Identifiable, Sendable {
        public let id: String
        /// The other people, as the service names them. A seat that nobody has taken yet has no name.
        public let others: [String?]
        public let state: State
        public let canOpen: Bool
    }

    public private(set) var isOpen = false
    public private(set) var friends: [Friend] = []
    /// True when the post office last gave no answer.
    public private(set) var isInTrouble = false
    /// True while a new game is being arranged.
    public private(set) var isBeginning = false
    public private(set) var games: [String: FarGame] = [:]
    /// Called when something came for a game, so that a table showing it can follow.
    @ObservationIgnored public var didReceive: (FarGame) -> Void = { _ in }

    private var matches: [PostedMatch] = []
    private var problems: [String: FarParcel.Problem] = [:]
    @ObservationIgnored private let office: any PostOffice
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private let newSeed: () -> UInt64
    @ObservationIgnored private var options: [String: FarOptions] = [:]
    @ObservationIgnored private var isWorking = false
    @ObservationIgnored private var hasMoreWork = false

    /// Games are kept in `file`, or only in memory without one.
    public init(office: any PostOffice, file: URL?, newSeed: @escaping () -> UInt64 = { .random(in: .min ... .max) }) {
        self.office = office
        self.file = file
        self.newSeed = newSeed
        guard let file, let data = try? Data(contentsOf: file),
            let saved = try? JSONDecoder().decode([Readable].self, from: data)
        else { return }
        for game in saved.compactMap(\.game) { games[game.id] = game }
    }

    /// A saved game that can no longer be read is left out, and the others are kept. The post office still has it.
    private struct Readable: Decodable {
        let game: FarGame?
        init(from decoder: any Decoder) throws { game = try? FarGame(from: decoder) }
    }

    private func save() {
        guard let file, let data = try? JSONEncoder().encode(games.values.sorted { $0.id < $1.id }) else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    // MARK: - Reading

    /// The games to show at home, with the ones that want the player first.
    public var rows: [Row] {
        let rows = matches.compactMap { match -> Row? in
            let game = games[match.id]
            if game?.isPutAway == true { return nil }
            let state = state(of: match, game)
            let canOpen =
                switch state {
                case .yours, .waiting, .unsent: game != nil
                case .everyoneLeft, .otherVersion, .unreadable: false
                }
            let others = match.names.indices.filter { $0 != match.seat }.map { match.names[$0] }
            return Row(id: match.id, others: others, state: state, canOpen: canOpen)
        }
        return rows.filter { $0.state == .yours } + rows.filter { $0.state != .yours }
    }

    public func row(_ id: String) -> Row? { rows.first { $0.id == id } }

    public func names(in id: String) -> [String?] { matches.first { $0.id == id }?.names ?? [] }

    private func state(of match: PostedMatch, _ game: FarGame?) -> State {
        switch problems[match.id] {
        case .otherVersion: return .otherVersion
        case .unreadable: return .unreadable
        case nil: break
        }
        if game?.isComplete != true, match.isOver || isDeserted(match) { return .everyoneLeft }
        guard let game else { return .waiting(nil) }
        // Answers that are waiting to be seen come before word that something could not be sent.
        if game.wantsPlayer { return .yours }
        if isInTrouble, isOwed(game, over: match) { return .unsent }
        guard case .waiting(let seat?) = game.stage else { return .waiting(nil) }
        return .waiting(match.names.indices.contains(seat) ? match.names[seat] : nil)
    }

    private func isDeserted(_ match: PostedMatch) -> Bool {
        match.left.union([match.seat]).count >= match.names.count
    }

    private func isOwed(_ game: FarGame, over match: PostedMatch) -> Bool {
        match.isPlayersTurn && game.isOwed(over: try? FarParcel(data: match.data))
    }

    // MARK: - Keeping in step

    /// Fetches what has come, sends what is owed, and clears away what is finished. Calls that come while it works are
    /// answered by one more round.
    public func refresh() async {
        hasMoreWork = true
        guard !isWorking else { return }
        isWorking = true
        while hasMoreWork {
            hasMoreWork = false
            await work()
        }
        isWorking = false
    }

    private func work() async {
        isOpen = office.isOpen
        guard isOpen else {
            matches = []
            return
        }
        do {
            matches = try await office.matches()
            isInTrouble = false
        } catch {
            isInTrouble = true
            return
        }
        for match in matches { take(match) }
        let ids = Set(matches.map(\.id))
        for game in games.values where game.isPutAway && !ids.contains(game.id) { games[game.id] = nil }
        save()
        for match in matches { await settle(match.id) }
    }

    private func take(_ match: PostedMatch) {
        problems[match.id] = nil
        do throws(FarParcel.Problem) {
            if match.data.isEmpty {
                // Nothing has been dealt yet, and whoever holds the turn deals.
                guard match.isPlayersTurn, !match.isOver else { return }
                if games[match.id] == nil {
                    let options = options[match.id] ?? FarOptions(people: match.names.count)
                    games[match.id] = try FarGame(id: match.id, seat: match.seat, options: options, seed: newSeed())
                } else {
                    games[match.id]?.hold(true)
                }
            } else {
                let parcel = try FarParcel(data: match.data)
                guard parcel.people == match.names.count else { throw .unreadable }
                if games[match.id] == nil || games[match.id]?.seat != match.seat {
                    games[match.id] = try FarGame(
                        id: match.id, seat: match.seat, parcel: parcel, holdsTurn: match.isPlayersTurn)
                } else {
                    try games[match.id]?.receive(parcel, holdsTurn: match.isPlayersTurn)
                }
            }
            if let game = games[match.id] { didReceive(game) }
        } catch { problems[match.id] = error }
    }

    private func settle(_ id: String) async {
        guard let match = matches.first(where: { $0.id == id }), problems[id] == nil, let game = games[id] else {
            return
        }
        do {
            if match.isOver {
                if game.isPutAway { try await office.leave(id) }
                return
            }
            guard !isDeserted(match) || game.isComplete, isOwed(game, over: match) else { return }
            var covered = game
            covered.cover(match.left)
            if covered != game {
                games[id] = covered
                save()
                didReceive(covered)
                // Everyone after this player may have left, and then the turn comes straight back.
                guard covered.isOwed(over: try? FarParcel(data: match.data)) else { return }
            }
            let data = try covered.parcel.data()
            if covered.isComplete {
                let winners = Set(covered.game.leaders.filter { $0 < covered.parcel.people })
                try await office.finish(id, data: data, winners: winners)
            } else {
                try await office.pass(id, data: data, to: covered.othersInOrder.filter { !match.left.contains($0) })
            }
            // The next look at the post office settles the rest, such as a card that was put away in the meantime.
            guard let index = matches.firstIndex(where: { $0.id == id }) else { return }
            matches[index].data = data
            matches[index].isPlayersTurn = false
            matches[index].isOver = covered.isComplete
            if games[id]?.isPutAway == true { hasMoreWork = true }
        } catch { isInTrouble = true }
    }

    // MARK: - What the player does

    /// Keeps what the player has just done in a game, and sends it.
    public func keep(_ game: FarGame) {
        games[game.id] = game
        save()
        Task { await refresh() }
    }

    public func loadFriends() async { friends = await office.friends() }

    /// Begins a game, and returns it when there is something to open.
    @discardableResult
    public func begin(with friends: [Friend], options: FarOptions) async -> FarGame? {
        guard !isBeginning else { return nil }
        isBeginning = true
        defer { isBeginning = false }
        do {
            let match = try await office.begin(with: Array(friends.prefix(options.people - 1)), options: options)
            self.options[match.id] = options
            await refresh()
            if !matches.contains(where: { $0.id == match.id }) {
                matches.append(match)
                take(match)
                save()
            }
            return games[match.id]
        } catch {
            isInTrouble = true
            return nil
        }
    }

    /// Gives a game up, or puts away one that cannot go on.
    public func leave(_ id: String) async {
        do {
            try await office.leave(id)
            matches.removeAll { $0.id == id }
            games[id] = nil
            save()
        } catch { isInTrouble = true }
    }
}
