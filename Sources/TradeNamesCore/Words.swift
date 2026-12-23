import ColorBook
import Foundation

/// One idea that a word carries. Bots reason with these, and the deal uses them to give every hand
/// something to work with. People never see them.
public enum Sense: String, Codable, CaseIterable, Sendable {
    case grows, wet, old, small, big, sweet, noble, far, night, cold, hot, sharp, soft, animal, sky, stone
    case metal, cloth, paper, lab, war, church, drink, burnt, music, sick, jewel, kitchen, art, work, play
}

/// A word a player can put in a trade name.
public struct WordTile: Codable, Hashable, Sendable {
    public let word: String
    public let senses: [Sense]
    /// The color the word calls to mind, or nil for a word such as "Ancient".
    public let pull: ColorPoint?
}

/// What the game knows about a real name, without its color word.
public struct RootClue: Codable, Hashable, Sendable {
    public let root: String
    public let senses: [Sense]
    /// A few words on what it is. It never names a color.
    public let gloss: String
}

/// The words and descriptions that go with a name book.
public struct Words: Codable, Hashable, Sendable {
    public let roots: [RootClue]
    /// Groups of names that must not share a shelf, because one good clue fits them all.
    public let lookalikes: [[String]]
    public let tiles: [WordTile]

    public init(roots: [RootClue], lookalikes: [[String]], tiles: [WordTile]) {
        self.roots = roots
        self.lookalikes = lookalikes
        self.tiles = tiles
    }

    /// The words for Ridgway's book.
    public static let standard: Words = {
        guard let url = Bundle.module.url(forResource: "words", withExtension: "json"),
            let data = try? Data(contentsOf: url), let words = try? JSONDecoder().decode(Words.self, from: data)
        else { preconditionFailure("The game was built without a sound words.json") }
        return words
    }()
}

/// A name book joined to its words: everything a round is dealt from.
public struct Catalog: Sendable {
    public let book: NameBook
    public let tiles: [WordTile]
    /// The colors a shelf may hold, in book order.
    public let pool: [NamedColor]
    private let clues: [String: RootClue]
    private let clashes: [String: Set<String>]

    /// Whether names keep their color words, for a book whose owner does not allow names to be shortened.
    public let showsFullNames: Bool

    public init(book: NameBook, words: Words, showsFullNames: Bool = false) {
        self.showsFullNames = showsFullNames
        self.book = book
        tiles = words.tiles
        let clues = Dictionary(words.roots.map { ($0.root, $0) }, uniquingKeysWith: { first, _ in first })
        self.clues = clues
        pool = book.picturable.filter { clues[$0.root] != nil }
        var clashes: [String: Set<String>] = [:]
        for group in words.lookalikes {
            for root in group { clashes[root, default: []].formUnion(group.filter { $0 != root }) }
        }
        self.clashes = clashes
    }

    public static let ridgway = Catalog(book: .ridgway1912, words: .standard)

    /// The fewest different names a catalog needs: enough for the longest game, with room to choose.
    public static let fewestNames = 60

    /// Everything that would stop a game from being dealt, in words. An empty list means it is ready.
    public func problems() -> [String] {
        var found = book.problems()
        let roots = Set(pool.map(\.root)).count
        if roots < Self.fewestNames {
            found.append("only \(roots) names have clues, and a game needs \(Self.fewestNames)")
        }
        let most = GameMode.party.seatCounts.upperBound * GameMode.party.rackSize
        if tiles.count < most * 3 / 2 {
            found.append("only \(tiles.count) word tiles, and a full table needs \(most * 3 / 2)")
        }
        if tiles.filter({ $0.pull != nil }).count < most / 2 { found.append("too few word tiles call a color to mind") }
        if Set(tiles.map { $0.word.lowercased() }).count != tiles.count { found.append("a word tile is listed twice") }
        return found
    }

    /// The name as a player matches it: without its color word, unless the book must show names whole.
    public func matchName(of entry: NamedColor) -> String {
        showsFullNames ? book.displayName(of: entry) : book.displayRoot(of: entry)
    }

    public func clue(for root: String) -> RootClue? { clues[root] }

    /// Whether two names are too alike to share a shelf.
    public func clash(_ first: String, _ second: String) -> Bool {
        first == second || clashes[first]?.contains(second) == true
            || clues[first].map(\.senses).map(Set.init) == clues[second].map(\.senses).map(Set.init)
    }
}
