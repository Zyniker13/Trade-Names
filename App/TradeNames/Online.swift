@preconcurrency import GameKit
import Observation
import SwiftUI
import TradeNamesTable

/// Play with people far away: signing in to Game Center, and keeping up with what comes from it.
@MainActor @Observable
final class Online {
    let post: Correspondence
    /// Game Center's own sign-in screen, kept until the player asks for it, so that nobody else is interrupted.
    private var signInScreen: UIViewController?
    /// Whether a parent or a manager has turned online play off.
    private(set) var isRestricted = false
    /// Called when the player opens a match from outside the app, such as from a notice.
    @ObservationIgnored var didChoose: (String) -> Void = { _ in }
    @ObservationIgnored private let gameCenter: GameCenterOffice?
    @ObservationIgnored private var isWatching = false

    var canSignIn: Bool { signInScreen != nil }

    init(launch: LaunchOptions) {
        #if DEBUG
            if launch.isUITest {
                gameCenter = nil
                let office = StandInOffice(isOpen: launch.isFar)
                let post = Correspondence(office: office, file: nil, newSeed: { launch.seed ?? 1 })
                self.post = post
                office.didAnswer = { Task { await post.refresh() } }
                return
            }
        #endif
        let office = GameCenterOffice()
        gameCenter = office
        post = Correspondence(office: office, file: .applicationSupportDirectory.appending(path: "far.json"))
    }

    /// Signs in, and then follows the player's matches for as long as the app is open.
    func watch() {
        guard !isWatching else { return }
        isWatching = true
        guard let gameCenter else {
            Task { await post.refresh() }
            return
        }
        GKLocalPlayer.local.authenticateHandler = { [weak self] screen, _ in
            // GameKit calls this on the main thread.
            MainActor.assumeIsolated { self?.didAnswer(screen) }
        }
        Task {
            for await event in gameCenter.events() {
                await post.refresh()
                if event.isChosen { didChoose(event.id) }
            }
        }
    }

    private func didAnswer(_ screen: UIViewController?) {
        signInScreen = screen
        isRestricted = GKLocalPlayer.local.isAuthenticated && GKLocalPlayer.local.isMultiplayerGamingRestricted
        Task { await post.refresh() }
    }

    func signIn() {
        guard let signInScreen else { return }
        UIViewController.onTop?.present(signInScreen, animated: true)
    }
}

/// Carries parcels by Game Center's turn-based matches. A participant's place in the match is their seat.
@MainActor
final class GameCenterOffice: PostOffice {
    /// Something happened in a match. It is chosen when the player opened it from outside the app.
    struct Event: Sendable {
        let id: String
        let isChosen: Bool
    }

    struct Missing: Error {}

    private var known: [String: GKTurnBasedMatch] = [:]
    private var players: [String: GKPlayer] = [:]
    private let listener = Listener()

    var isOpen: Bool { GKLocalPlayer.local.isAuthenticated && !GKLocalPlayer.local.isMultiplayerGamingRestricted }

    func events() -> AsyncStream<Event> {
        let (stream, continuation) = AsyncStream<Event>.makeStream()
        listener.continuation = continuation
        GKLocalPlayer.local.register(listener)
        return stream
    }

    func friends() async -> [Friend] {
        // Game Center asks the player once whether the game may see their friends. A refusal lists nobody.
        guard isOpen, let found = try? await GKLocalPlayer.local.loadFriends() else { return [] }
        for player in found { players[player.gamePlayerID] = player }
        return found.map { Friend(id: $0.gamePlayerID, name: $0.displayName) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func matches() async throws -> [PostedMatch] {
        let found: [GKTurnBasedMatch]? = try await GKTurnBasedMatch.loadMatches()
        var posted: [PostedMatch] = []
        for match in found ?? [] {
            if let one = try await post(match) { posted.append(one) }
        }
        return posted
    }

    func begin(with friends: [Friend], options: FarOptions) async throws -> PostedMatch {
        let request = GKMatchRequest()
        request.minPlayers = options.people
        request.maxPlayers = options.people
        // Strangers meet only in the same kind of game, played by the same version of the rules.
        request.playerGroup = FarParcel.version * 100 + options.bots * 10 + options.rounds
        let recipients = friends.compactMap { players[$0.id] }
        if !recipients.isEmpty { request.recipients = recipients }
        guard let match = try await post(GKTurnBasedMatch.find(for: request)) else { throw Missing() }
        return match
    }

    func pass(_ id: String, data: Data, to seats: [Int]) async throws {
        let match = try find(id)
        let next = seats.map { match.participants[$0] }.filter { !hasLeft($0) }
        guard !next.isEmpty else { throw Missing() }
        try await match.endTurn(withNextParticipants: next, turnTimeout: GKTurnTimeoutDefault, match: data)
    }

    func finish(_ id: String, data: Data, winners: Set<Int>) async throws {
        try await end(find(id), data: data, winners: winners)
    }

    func leave(_ id: String) async throws {
        let match = try find(id)
        if match.status != .ended {
            if isLocal(match.currentParticipant) {
                let sent: Data? = try await match.loadMatchData()
                let data = sent ?? Data()
                let mine = seat(in: match) ?? 0
                let count = match.participants.count
                let others = (1..<count).map { match.participants[(mine + $0) % count] }.filter { !hasLeft($0) }
                if others.contains(where: { $0.player != nil }) {
                    try await match.participantQuitInTurn(
                        with: .quit, nextParticipants: others, turnTimeout: GKTurnTimeoutDefault, match: data)
                } else {
                    // Nobody else has come, so there is nobody to go on without this player.
                    try await end(match, data: data, winners: [])
                }
            } else {
                try await match.participantQuitOutOfTurn(with: .quit)
            }
        }
        try await match.remove()
        known[id] = nil
    }

    // MARK: - Pieces

    private func find(_ id: String) throws -> GKTurnBasedMatch {
        guard let match = known[id] else { throw Missing() }
        return match
    }

    private func isLocal(_ participant: GKTurnBasedParticipant?) -> Bool {
        guard let player = participant?.player else { return false }
        return player.gamePlayerID == GKLocalPlayer.local.gamePlayerID
    }

    private func seat(in match: GKTurnBasedMatch) -> Int? { match.participants.firstIndex { isLocal($0) } }

    /// Whether someone gave the match up, refused it, or was put out of it for taking too long.
    private func hasLeft(_ participant: GKTurnBasedParticipant) -> Bool {
        participant.status == .declined || participant.status == .done || participant.matchOutcome != .none
    }

    /// The best score wins, and equal scores share the win. A bot's win leaves every person without one.
    private func end(_ match: GKTurnBasedMatch, data: Data, winners: Set<Int>) async throws {
        for (seat, participant) in match.participants.enumerated() where participant.matchOutcome == .none {
            participant.matchOutcome = !winners.contains(seat) ? .lost : winners.count == 1 ? .won : .tied
        }
        try await match.endMatchInTurn(withMatch: data)
    }

    /// Nil for a match that the player has given up.
    private func post(_ match: GKTurnBasedMatch) async throws -> PostedMatch? {
        known[match.matchID] = match
        guard let seat = seat(in: match), match.participants[seat].matchOutcome != .quit else { return nil }
        let data: Data? = try await match.loadMatchData()
        let isOver = match.status == .ended
        return PostedMatch(
            id: match.matchID, seat: seat, names: match.participants.map { $0.player?.displayName },
            left: isOver ? [] : Set(match.participants.indices.filter { hasLeft(match.participants[$0]) }),
            isPlayersTurn: !isOver && isLocal(match.currentParticipant), isOver: isOver, data: data ?? Data())
    }

    /// Hears from GameKit, which calls on the main thread.
    @MainActor
    private final class Listener: NSObject, GKLocalPlayerListener {
        var continuation: AsyncStream<Event>.Continuation?

        nonisolated func player(
            _ player: GKPlayer, receivedTurnEventFor match: GKTurnBasedMatch, didBecomeActive: Bool
        ) {
            let event = Event(id: match.matchID, isChosen: didBecomeActive)
            MainActor.assumeIsolated { _ = continuation?.yield(event) }
        }

        nonisolated func player(_ player: GKPlayer, matchEnded match: GKTurnBasedMatch) {
            let event = Event(id: match.matchID, isChosen: false)
            MainActor.assumeIsolated { _ = continuation?.yield(event) }
        }
    }
}
