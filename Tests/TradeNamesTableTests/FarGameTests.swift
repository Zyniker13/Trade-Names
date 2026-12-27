import Foundation
import Testing
import TradeNamesCore

@testable import TradeNamesTable

/// A table top that carries matches between players in one process, by Game Center's rules: only the holder of the turn
/// may send, and the first seat on the list that is still there gets the turn.
@MainActor final class TableTop {
    struct Match {
        var names: [String?]
        var left: Set<Int> = []
        var holder: Int? = 0
        var data = Data()
        var winners: Set<Int> = []
        var gone: Set<Int> = []
    }

    struct Refused: Error {}

    var matches: [String: Match] = [:]
    var isCutOff = false

    /// The holder's time runs out, and the turn goes to the next one round the table.
    func timeOut(_ id: String) {
        guard let match = matches[id], let holder = match.holder else { return }
        matches[id]?.holder = (1..<match.names.count).map { (holder + $0) % match.names.count }
            .first { !match.left.contains($0) }
    }
}

@MainActor final class Counter: PostOffice {
    let top: TableTop
    let name: String
    var isOpen = true
    private(set) var sent = 0

    init(_ top: TableTop, _ name: String) {
        self.top = top
        self.name = name
    }

    private func seat(in id: String) throws -> Int {
        guard !top.isCutOff, let seat = top.matches[id]?.names.firstIndex(of: name) else { throw TableTop.Refused() }
        return seat
    }

    func friends() async -> [Friend] { [Friend(id: "bob", name: "bob"), Friend(id: "carol", name: "carol")] }

    func matches() async throws -> [PostedMatch] {
        guard !top.isCutOff else { throw TableTop.Refused() }
        return top.matches.sorted { $0.key < $1.key }.compactMap { id, match in
            guard let seat = match.names.firstIndex(of: name), !match.gone.contains(seat) else { return nil }
            return PostedMatch(
                id: id, seat: seat, names: match.names, left: match.left, isPlayersTurn: match.holder == seat,
                isOver: match.holder == nil, data: match.data)
        }
    }

    func begin(with friends: [Friend], options: FarOptions) async throws -> PostedMatch {
        guard !top.isCutOff else { throw TableTop.Refused() }
        let id = "match-\(top.matches.count)"
        let names: [String?] = [name] + friends.map(\.name)
        top.matches[id] = .init(names: names + Array(repeating: nil, count: options.people - names.count))
        return try await matches().first { $0.id == id }!
    }

    func pass(_ id: String, data: Data, to seats: [Int]) async throws {
        guard try top.matches[id]?.holder == seat(in: id), let match = top.matches[id],
            let next = seats.first(where: { !match.left.contains($0) })
        else { throw TableTop.Refused() }
        sent += 1
        top.matches[id]?.data = data
        top.matches[id]?.holder = next
    }

    func finish(_ id: String, data: Data, winners: Set<Int>) async throws {
        guard try top.matches[id]?.holder == seat(in: id) else { throw TableTop.Refused() }
        top.matches[id]?.data = data
        top.matches[id]?.holder = nil
        top.matches[id]?.winners = winners
    }

    func leave(_ id: String) async throws {
        let seat = try seat(in: id)
        if top.matches[id]?.holder == seat { top.timeOut(id) }
        top.matches[id]?.left.insert(seat)
        top.matches[id]?.gone.insert(seat)
    }
}

@MainActor @Suite struct FarGameTests {
    let top = TableTop()

    func player(_ name: String, file: URL? = nil) -> (post: Correspondence, counter: Counter) {
        let counter = Counter(top, name)
        return (Correspondence(office: counter, file: file, newSeed: { 7 }), counter)
    }

    /// Plays everything a player can do now, as the screens would. Returns how many turns that was.
    @discardableResult
    func play(_ post: Correspondence, _ id: String = "match-0", onlyOne: Bool = false) async throws -> Int {
        await post.refresh()
        var turns = 0
        while let game = post.games[id], game.wantsPlayer {
            let session = TableSession(far: game, names: post.names(in: id))
            session.didPlayFar = { post.keep($0) }
            switch session.stage {
            case .naming:
                let rack = try #require(session.view).rack
                for word in rack.prefix(2) { session.tap(tile: word.id) }
                try session.submitNames()
                turns += 1
            case .guessing:
                try session.submitGuesses()
                turns += 1
            case .reveal: try session.nextRound()
            case .paintCard: session.putAway()
            case .handOff, .waiting: Issue.record("Nothing here is for this player")
            }
            await post.refresh()
            if onlyOne { break }
        }
        return turns
    }

    func begin(_ post: Correspondence, people: Int, bots: Int = 0, rounds: Int = 1) async throws {
        let friends = ["bob", "carol", "dave"].map { Friend(id: $0, name: $0) }
        let game = await post.begin(
            with: Array(friends.prefix(people - 1)), options: FarOptions(people: people, bots: bots, rounds: rounds))
        #expect(game?.stage == .naming(seat: 0))
    }

    @Test func optionsStayWithinTheRules() {
        #expect(FarOptions(people: 2, bots: 0).bots == 1)
        #expect(FarOptions(people: 9, bots: 9, rounds: 9) == FarOptions(people: 5, bots: 3, rounds: 5))
        #expect(FarOptions(people: 3, bots: 0).bots == 0)
    }

    @Test func threePeoplePlayAWholeGame() async throws {
        let posts = ["alice", "bob", "carol"].map { player($0).post }
        try await begin(posts[0], people: 3, rounds: 2)
        for _ in 0..<12 { for post in posts { try await play(post) } }
        #expect(top.matches["match-0"]?.holder == nil)
        for post in posts { #expect(post.rows.isEmpty && post.games.isEmpty) }
        #expect(top.matches["match-0"]?.gone == [0, 1, 2])
        #expect(top.matches["match-0"]?.winners.isEmpty == false)
    }

    /// The one who hands in the last name matches first, so three people need four hand-overs and not five.
    @Test func theLastToNameIsTheFirstToMatch() async throws {
        let (alice, _) = player("alice")
        let (bob, _) = player("bob")
        let (carol, counter) = player("carol")
        try await begin(alice, people: 3)
        #expect(try await play(alice) == 1)
        #expect(alice.rows[0].state == .waiting("bob"))
        #expect(try await play(bob) == 1)
        #expect(try await play(carol) == 2 && counter.sent == 1)
        #expect(try await play(alice) == 1)
    }

    @Test func aBotFillsATableOfTwo() async throws {
        let (alice, _) = player("alice")
        let (bob, _) = player("bob")
        try await begin(alice, people: 2)
        try await play(alice)
        try await play(bob)
        try await play(alice)
        let game = try #require(bob.games["match-0"])
        #expect(game.game.seatCount == 3 && game.game.round.names[2] != nil)
        let session = TableSession(far: game, names: bob.names(in: "match-0"))
        #expect((0..<3).map(session.name(of:)) == ["alice", "You", "Mabel"])
        #expect(top.matches["match-0"]?.holder == nil)
    }

    /// Alice ends the first round and goes on into the second. Both must still see the answers of the first before
    /// anything else.
    @Test func everyoneSeesTheAnswersOfEachRound() async throws {
        let (alice, _) = player("alice")
        let (bob, _) = player("bob")
        try await begin(alice, people: 2, rounds: 2)
        try await play(alice)
        try await play(bob)
        try await play(alice, onlyOne: true)
        var game = try #require(alice.games["match-0"])
        #expect(game.stage == .reveal(round: 0) && alice.rows[0].state == .yours)
        let session = TableSession(far: game, names: [])
        #expect(session.scores == game.game.scores(after: 1))
        game.leaveReveal()
        #expect(game.stage == .naming(seat: 0))
        try await play(alice)
        await bob.refresh()
        #expect(bob.games["match-0"]?.stage == .reveal(round: 0) && bob.games["match-0"]?.game.rounds.count == 2)
    }

    @Test func nothingIsLostWithoutAConnection() async throws {
        let file = URL.temporaryDirectory.appending(path: "far-\(UUID().uuidString)/far.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let (alice, _) = player("alice", file: file)
        let (bob, _) = player("bob")
        try await begin(alice, people: 2)
        top.isCutOff = true
        try await play(alice)
        #expect(alice.isInTrouble && alice.rows[0].state == .unsent)
        #expect(top.matches["match-0"]?.data.isEmpty == true)
        top.isCutOff = false
        // The app is closed and opened again before the connection returns.
        let (later, _) = player("alice", file: file)
        #expect(later.games["match-0"]?.parcel.actions.isEmpty == false)
        await later.refresh()
        #expect(top.matches["match-0"]?.holder == 1 && later.rows[0].state == .waiting("bob"))
        #expect(try await play(bob) == 2)
    }

    @Test func aGameDealtButNotPlayedReopens() async throws {
        let file = URL.temporaryDirectory.appending(path: "far-\(UUID().uuidString)/far.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let (alice, _) = player("alice", file: file)
        try await begin(alice, people: 4, bots: 2, rounds: 3)
        let (later, _) = player("alice", file: file)
        await later.refresh()
        #expect(later.games["match-0"]?.stage == .naming(seat: 0))
        #expect(later.games["match-0"]?.parcel == alice.games["match-0"]?.parcel)
    }

    @Test func aBotTakesOverForSomeoneWhoLeaves() async throws {
        let posts = ["alice", "bob", "carol"].map { player($0).post }
        try await begin(posts[0], people: 3, rounds: 2)
        try await play(posts[0])
        await posts[1].refresh()
        // Bob leaves while it is his turn, and the turn goes to Carol.
        await posts[1].leave("match-0")
        #expect(posts[1].rows.isEmpty)
        try await play(posts[2])
        #expect(posts[2].games["match-0"]?.game.round.names[1] != nil)
        for _ in 0..<8 { for index in [0, 2] { try await play(posts[index]) } }
        #expect(top.matches["match-0"]?.holder == nil && posts[0].rows.isEmpty && posts[2].rows.isEmpty)
    }

    @Test func aBotStandsInWhenTimeRunsOut() async throws {
        let posts = ["alice", "bob", "carol"].map { player($0).post }
        try await begin(posts[0], people: 3)
        try await play(posts[0])
        await posts[1].refresh()
        top.timeOut("match-0")
        await posts[1].refresh()
        #expect(posts[1].games["match-0"]?.stage == .waiting(seat: nil))
        #expect(try await play(posts[2]) == 2)
        // Bob is back in time to match.
        try await play(posts[0])
        #expect(try await play(posts[1]) == 1)
        #expect(top.matches["match-0"]?.holder == nil)
    }

    /// Bob played without a connection, and his time ran out before it was sent.
    @Test func whatTheOthersHaveWins() async throws {
        let posts = ["alice", "bob", "carol"].map { player($0).post }
        try await begin(posts[0], people: 3)
        try await play(posts[0])
        await posts[1].refresh()
        top.isCutOff = true
        try await play(posts[1])
        top.isCutOff = false
        top.timeOut("match-0")
        try await play(posts[2])
        await posts[1].refresh()
        #expect(posts[1].games["match-0"]?.parcel.actions == posts[2].games["match-0"]?.parcel.actions)
    }

    @Test func aGameEndsWhenEveryoneElseHasLeft() async throws {
        let (alice, _) = player("alice")
        let (bob, _) = player("bob")
        try await begin(alice, people: 2)
        try await play(alice)
        await bob.refresh()
        await bob.leave("match-0")
        await alice.refresh()
        #expect(alice.rows[0].state == .everyoneLeft && !alice.rows[0].canOpen)
        await alice.leave("match-0")
        #expect(alice.rows.isEmpty && alice.games.isEmpty)
    }

    @Test func parcelsAreCheckedByTheRules() async throws {
        let (alice, _) = player("alice")
        let (bob, _) = player("bob")
        try await begin(alice, people: 2)
        try await play(alice)
        let good = try #require(top.matches["match-0"]?.data)

        func state(of data: Data) async -> Correspondence.State? {
            top.matches["match-0"]?.data = data
            await bob.refresh()
            return bob.rows.first?.state
        }
        #expect(await state(of: Data("nonsense".utf8)) == .unreadable)
        #expect(await state(of: Data(#"{"version":2,"news":true}"#.utf8)) == .otherVersion)
        var parcel = try FarParcel(data: good)
        let actions = parcel.actions
        parcel.actions = actions + [actions[0]]
        #expect(await state(of: try parcel.data()) == .unreadable)
        parcel.actions = Array(actions.dropLast())
        #expect(await state(of: try parcel.data()) != .yours || parcel.actions.count == actions.count - 1)
        #expect(await state(of: good) == .yours)
    }

    @Test func aTurnCannotBeTakenOutOfOrder() throws {
        var game = try FarGame(
            id: "x", seat: 1, parcel: FarParcel(options: FarOptions(people: 3), seed: 1), holdsTurn: false)
        #expect(game.stage == .waiting(seat: 0))
        let names = [TradeName(first: game.game.round.racks[1][0], second: game.game.round.racks[1][1])]
        #expect(throws: RuleError.wrongPhase) { try game.perform(.name(seat: 1, names: names)) }
    }

    @Test func newsKeepsAHalfFinishedTurn() async throws {
        let (alice, _) = player("alice")
        try await begin(alice, people: 3)
        let game = try #require(alice.games["match-0"])
        let session = TableSession(far: game, names: [])
        let word = try #require(session.view).rack[0].id
        session.tap(tile: word)
        session.receive(game, names: ["alice", "bob", "carol"])
        #expect(session.draftNames[0].first == word && session.name(of: 1) == "bob")
    }

    /// A far game is dealt again from its seed on every device. If this fails, the deal or the words have changed: raise
    /// `FarParcel.version`, and then write down the new deal.
    @Test func theSameSeedDealsTheSameGame() throws {
        #expect(FarParcel.version == 1)
        let game = try FarParcel(options: FarOptions(people: 5, bots: 3), seed: 1_912).deal()
        let words = game.round.racks.map {
            $0.prefix(2).map { FarParcel.catalog.tiles[$0].word }.joined(separator: " ")
        }
        #expect(
            game.round.shelf == [
                "apple-green", "emerald-green", "empire-yellow", "dahlia-carmine", "madder-violet", "pansy-violet",
                "zinc-green", "porcelain-green", "capri-blue",
            ])
        #expect(
            words == [
                "Sail Raven", "Champagne Opera", "Gunpowder Holiday", "Marble Caramel", "Denim Cathedral",
                "Sour Sawdust", "Anchor Chapel", "Monk Angel",
            ])
    }
}
