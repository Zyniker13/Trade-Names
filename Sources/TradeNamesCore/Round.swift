import ColorBook

/// A two-word name. The first word shows the color, and the second hints at the real name.
public struct TradeName: Codable, Hashable, Sendable {
    /// Positions in the catalog's tiles.
    public let first: Int
    public let second: Int

    public init(first: Int, second: Int) {
        self.first = first
        self.second = second
    }
}

/// One player's answer to one trade name. Either half may be left blank.
public struct Guess: Codable, Hashable, Sendable {
    /// Which trade name this answers: its place in `Round.names`.
    public let label: Int
    /// A place on the shelf, from 0 to 8.
    public var color: Int?
    /// A place in the alphabetical list of real names, from 0 to 8.
    public var root: Int?

    public init(label: Int, color: Int? = nil, root: Int? = nil) {
        self.label = label
        self.color = color
        self.root = root
    }
}

/// One round: nine colors, their names, the secrets, and what the players have done.
///
/// This holds every secret. Anything a player sees comes from `SeatView`.
public struct Round: Codable, Hashable, Sendable {
    public static let shelfSize = 9
    public static let familySize = 3

    public let mode: GameMode
    /// The nine colors in shelf order, by book id. Each run of three is one family of similar colors.
    public let shelf: [String]
    /// Shelf places sorted by real name: `rootOrder[0]` is where the first name in the alphabet belongs.
    public let rootOrder: [Int]
    /// The shelf places each seat must rename.
    public let secrets: [[Int]]
    /// The word tiles each seat holds, as positions in the catalog's tiles.
    public let racks: [[Int]]
    /// Each seat's trade names, in the order of its secrets, once it has handed them in.
    public internal(set) var names: [[TradeName]?]
    /// Each seat's answers, once it has handed them in.
    public internal(set) var guesses: [[Guess]?]

    /// How many trade names a round has in all.
    public var labelCount: Int { secrets.count * secrets[0].count }

    public func author(ofLabel label: Int) -> Int { label / secrets[0].count }

    /// The trade names a seat reads: its rivals' in a party, and its own namer's in teams.
    public func labels(readBy seat: Int) -> [Int] {
        (0..<labelCount).filter { (author(ofLabel: $0) == seat) == (mode == .teams) }
    }

    /// The shelf place a trade name stands for.
    public func target(ofLabel label: Int) -> Int {
        secrets[author(ofLabel: label)][label % secrets[0].count]
    }

    public func name(ofLabel label: Int) -> TradeName? {
        names[author(ofLabel: label)]?[label % secrets[0].count]
    }

    public var isNamed: Bool { names.allSatisfy { $0 != nil } }
    public var isGuessed: Bool { guesses.allSatisfy { $0 != nil } }

    public func colorIsRight(_ guess: Guess) -> Bool { guess.color == target(ofLabel: guess.label) }

    public func rootIsRight(_ guess: Guess) -> Bool {
        guess.root.map { rootOrder[$0] } == target(ofLabel: guess.label)
    }

    /// Points for each seat. In a party, it is one for every half you read right, and one for every half that a
    /// rival reads right from your name. A team earns one for every half its readers get right.
    public var points: [Int] {
        var points = Array(repeating: 0, count: secrets.count)
        for (seat, answers) in guesses.enumerated() {
            for guess in answers ?? [] {
                let right = (colorIsRight(guess) ? 1 : 0) + (rootIsRight(guess) ? 1 : 0)
                points[seat] += right
                if mode == .party { points[author(ofLabel: guess.label)] += right }
            }
        }
        return points
    }
}
