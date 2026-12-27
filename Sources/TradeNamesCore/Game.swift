import ColorBook

public enum Phase: String, Codable, Sendable {
    /// Players build trade names from their words.
    case naming
    /// Every trade name is on the table, and players match them.
    case guessing
    /// The answers are out.
    case revealed
    /// The last round has been revealed and put away.
    case finished
}

public enum Action: Codable, Hashable, Sendable {
    /// Hands in a seat's trade names, one for each of its secrets, in order.
    case name(seat: Int, names: [TradeName])
    /// Hands in a seat's answers to the trade names it reads.
    case guess(seat: Int, guesses: [Guess])
    /// Puts the round away, and deals the next one if there is one.
    case nextRound
}

public enum RuleError: Error, Equatable, Sendable {
    case wrongSeatCount
    case wrongRoundCount
    case noBotsInTeams
    case wrongPhase
    case noSuchSeat
    case alreadyDone
    case wrongNumberOfNames
    case wordNotInHand
    case wordUsedTwice
    case notYoursToRead
    case answeredTwice
    case noSuchPlace
    /// A color or a real name was given to two trade names.
    case matchedTwice
    /// A player answered with a color or name from their own secret.
    case ownSecret
}

/// A whole game. It changes only through `apply`, and the same setup and actions always give the same game.
public struct Game: Codable, Hashable, Sendable {
    public let setup: GameSetup
    public private(set) var phase: Phase
    /// Every round so far. The last is the one being played.
    public private(set) var rounds: [Round]

    public init(setup: GameSetup, catalog: Catalog) throws(RuleError) {
        guard setup.mode.seatCounts.contains(setup.seats.count) else { throw .wrongSeatCount }
        guard GameSetup.roundCounts.contains(setup.rounds) else { throw .wrongRoundCount }
        guard setup.mode.allowsBots || setup.seats.allSatisfy({ $0.controller == .person }) else {
            throw .noBotsInTeams
        }
        self.setup = setup
        phase = .naming
        rounds = []
        deal(from: catalog)
    }

    public var round: Round { rounds[rounds.count - 1] }
    public var seatCount: Int { setup.seats.count }
    public var isLastRound: Bool { rounds.count == setup.rounds }

    /// Points for each seat over every round that has been revealed.
    public var scores: [Int] { scores(after: rounds.count) }

    /// Points for each seat over the first so many rounds, for a player who has not seen the later ones yet.
    public func scores(after count: Int) -> [Int] {
        var totals = Array(repeating: 0, count: seatCount)
        for round in rounds.prefix(count) where round.isGuessed {
            for (seat, points) in round.points.enumerated() { totals[seat] += points }
        }
        return totals
    }

    /// How many rounds have been played to the end.
    public var completedRounds: Int { rounds.count { $0.isGuessed } }

    /// The seats with the most points. More than one means a tie.
    public var leaders: [Int] {
        let scores = scores
        let best = scores.max() ?? 0
        return scores.indices.filter { scores[$0] == best }
    }

    /// Whether a seat still has something to hand in.
    public func isWaiting(on seat: Int) -> Bool {
        guard setup.seats.indices.contains(seat) else { return false }
        switch phase {
        case .naming: return round.names[seat] == nil
        case .guessing: return round.guesses[seat] == nil
        case .revealed, .finished: return false
        }
    }

    public mutating func apply(_ action: Action, catalog: Catalog) throws(RuleError) {
        switch action {
        case .name(let seat, let names): try name(seat: seat, names: names)
        case .guess(let seat, let guesses): try guess(seat: seat, guesses: guesses)
        case .nextRound:
            guard phase == .revealed else { throw .wrongPhase }
            if isLastRound { phase = .finished } else { deal(from: catalog) }
        }
    }

    /// Whether every color and word in this game is still in the catalog, for a game that was saved earlier.
    public func fits(_ catalog: Catalog) -> Bool {
        !rounds.isEmpty
            && rounds.allSatisfy { round in
                round.shelf.allSatisfy { catalog.book.entry(id: $0) != nil }
                    && round.racks.joined().allSatisfy(catalog.tiles.indices.contains)
            }
    }

    private mutating func deal(from catalog: Catalog) {
        var dealer = Dealer(
            catalog: catalog, seed: SeededRNG.dealSeed(sessionSeed: setup.seed, index: UInt64(rounds.count)))
        let used = Set(rounds.flatMap(\.shelf).compactMap { catalog.book.entry(id: $0)?.root })
        rounds.append(dealer.deal(mode: setup.mode, seats: seatCount, usedRoots: used))
        phase = .naming
    }

    private func check(seat: Int, in expected: Phase) throws(RuleError) {
        guard phase == expected else { throw .wrongPhase }
        guard setup.seats.indices.contains(seat) else { throw .noSuchSeat }
        guard isWaiting(on: seat) else { throw .alreadyDone }
    }

    private mutating func name(seat: Int, names: [TradeName]) throws(RuleError) {
        try check(seat: seat, in: .naming)
        guard names.count == setup.mode.secretsPerSeat else { throw .wrongNumberOfNames }
        let words = names.flatMap { [$0.first, $0.second] }
        guard Set(words).count == words.count else { throw .wordUsedTwice }
        guard Set(words).isSubset(of: round.racks[seat]) else { throw .wordNotInHand }
        rounds[rounds.count - 1].names[seat] = names
        if round.isNamed { phase = .guessing }
    }

    private mutating func guess(seat: Int, guesses: [Guess]) throws(RuleError) {
        try check(seat: seat, in: .guessing)
        let round = round
        // In teams, the readers have not seen the secrets, so any place is a fair answer.
        let own = round.mode == .party ? round.secrets[seat] : []
        let labels = guesses.map(\.label)
        guard Set(labels).isSubset(of: round.labels(readBy: seat)) else { throw .notYoursToRead }
        guard Set(labels).count == labels.count else { throw .answeredTwice }
        let colors = guesses.compactMap(\.color)
        let roots = guesses.compactMap(\.root)
        guard (colors + roots).allSatisfy({ (0..<Round.shelfSize).contains($0) }) else { throw .noSuchPlace }
        guard Set(colors).count == colors.count, Set(roots).count == roots.count else { throw .matchedTwice }
        guard Set(colors).isDisjoint(with: own), Set(roots.map { round.rootOrder[$0] }).isDisjoint(with: own) else {
            throw .ownSecret
        }
        rounds[rounds.count - 1].guesses[seat] = guesses.sorted { $0.label < $1.label }
        if self.round.isGuessed { phase = .revealed }
    }
}
