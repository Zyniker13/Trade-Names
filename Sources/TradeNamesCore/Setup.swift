/// How strong a bot is.
public enum BotLevel: String, Codable, CaseIterable, Sendable {
    case apprentice, clerk, colorist
}

/// Who plays a seat.
public enum Controller: Codable, Hashable, Sendable {
    case person
    case bot(BotLevel)
}

public struct SeatSetup: Codable, Hashable, Sendable {
    public var name: String
    public var controller: Controller

    public init(name: String, controller: Controller = .person) {
        self.name = name
        self.controller = controller
    }
}

/// The two ways to play.
public enum GameMode: String, Codable, CaseIterable, Sendable {
    /// Three to eight players. Each renames one color, and everyone reads everyone else's name.
    case party
    /// Two teams. Each team's namer renames three colors, and the namer's own teammates read them.
    case teams

    public var seatCounts: ClosedRange<Int> { self == .party ? 3...8 : 2...2 }
    /// Whether bots may play. A team needs one person to name and another to read, so teams are for people.
    public var allowsBots: Bool { self == .party }
    /// How many colors each seat renames in a round.
    public var secretsPerSeat: Int { self == .party ? 1 : 3 }
    /// How many word tiles each seat is dealt.
    public var rackSize: Int { self == .party ? 12 : 18 }
}

public struct GameSetup: Codable, Hashable, Sendable {
    public static let roundCounts = 1...5

    public var mode: GameMode
    public var seats: [SeatSetup]
    public var rounds: Int
    public var seed: UInt64

    public init(mode: GameMode = .party, seats: [SeatSetup], rounds: Int = 3, seed: UInt64) {
        self.mode = mode
        self.seats = seats
        self.rounds = rounds
        self.seed = seed
    }
}
