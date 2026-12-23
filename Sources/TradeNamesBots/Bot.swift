import ColorBook
import TradeNamesCore

extension BotLevel {
    /// How far a bot misjudges a color, in ColorBook's distance scale.
    var colorBlur: Int {
        switch self {
        case .apprentice: 900
        case .clerk: 450
        case .colorist: 200
        }
    }

    /// How far a bot misjudges what a word suggests, where 1,000 is a perfect match.
    var senseBlur: Int {
        switch self {
        case .apprentice: 550
        case .clerk: 300
        case .colorist: 120
        }
    }

    /// The chance in a hundred that a bot happens to know which color a real name goes with.
    var knowledge: Int {
        switch self {
        case .apprentice: 15
        case .clerk: 40
        case .colorist: 75
        }
    }
}

/// A player for an empty seat. It reads a `SeatView`, so it knows no more than a person in that seat.
/// The same view, book, and seed always give the same move.
public struct Bot: Sendable {
    public let level: BotLevel
    private let families: [String: Set<ColorFamily>]

    public init(level: BotLevel, catalog: Catalog) {
        self.level = level
        var families: [String: Set<ColorFamily>] = [:]
        for entry in catalog.pool {
            if let family = entry.family { families[catalog.matchName(of: entry), default: []].insert(family) }
        }
        self.families = families
    }

    // MARK: - Naming

    /// Builds a trade name for each of the seat's secrets.
    public func names(for view: SeatView, seed: UInt64) -> [TradeName] {
        var rng = SeededRNG(seed: seed)
        var words = view.rack
        return view.secrets.map { secret in
            let first = best(of: words, blur: level.colorBlur, rng: &rng) {
                colorScore($0.tile, secret: secret, view: view)
            }
            words.removeAll { $0.id == first }
            let second = best(of: words, blur: level.senseBlur, rng: &rng) {
                rootScore($0.tile, secret: secret, view: view)
            }
            words.removeAll { $0.id == second }
            return TradeName(first: first, second: second)
        }
    }

    private func best(of words: [SeatView.Rack], blur: Int, rng: inout SeededRNG, score: (SeatView.Rack) -> Int) -> Int
    {
        var best = (score: Int.min, id: words[0].id)
        for word in words {
            let value = score(word) + noise(blur, &rng)
            if value > best.score { best = (value, word.id) }
        }
        return best.id
    }

    /// How well a word points to the secret color rather than to the others on the shelf.
    private func colorScore(_ tile: WordTile, secret: SeatView.Secret, view: SeatView) -> Int {
        guard let pull = tile.pull else { return -20_000 }
        let own = pull.distance(to: view.colors[secret.color].point)
        let rival =
            view.colors.indices.filter { $0 != secret.color }.map { pull.distance(to: view.colors[$0].point) }.min()
            ?? 0
        return min(rival - own, 600) * 2 - own
    }

    /// How well a word points to the secret name rather than to the others on the list.
    private func rootScore(_ tile: WordTile, secret: SeatView.Secret, view: SeatView) -> Int {
        let own = Self.kinship(tile, view.roots[secret.root])
        let rival =
            view.roots.indices.filter { $0 != secret.root }.map { Self.kinship(tile, view.roots[$0]) }.max() ?? 0
        return own * 2 - rival
    }

    // MARK: - Guessing

    /// Matches every trade name the seat reads to a color and a real name.
    public func guesses(for view: SeatView, seed: UInt64) -> [Guess] {
        var rng = SeededRNG(seed: seed)
        let freeColors = view.colors.indices.filter { color in !view.secrets.contains { $0.color == color } }
        let freeRoots = view.roots.indices.filter { root in !view.secrets.contains { $0.root == root } }
        let known = view.roots.map { root in
            rng.below(100) < level.knowledge ? families[root.root] ?? [] : []
        }

        var choices: [(score: Int, label: Int, color: Int, root: Int)] = []
        for label in view.labels {
            let colorScores = view.colors.map { color in
                let distance = label.first.pull.map { $0.distance(to: color.point) } ?? 0
                return -(distance + noise(level.colorBlur, &rng)) / 2
            }
            let rootScores = view.roots.map { Self.kinship(label.second, $0) + noise(level.senseBlur, &rng) }
            for color in freeColors {
                for root in freeRoots {
                    var score = colorScores[color] + rootScores[root]
                    if !known[root].isEmpty {
                        score += known[root].contains { $0.suits(view.colors[color].point) } ? 250 : -500
                    }
                    choices.append((score, label.id, color, root))
                }
            }
        }

        // Settle the surest match first, then the surest of what is left.
        choices.sort { ($1.score, $0.label, $0.color, $0.root) < ($0.score, $1.label, $1.color, $1.root) }
        var guesses: [Guess] = []
        for choice in choices
        where !guesses.contains(where: {
            $0.label == choice.label || $0.color == choice.color || $0.root == choice.root
        }) {
            guesses.append(Guess(label: choice.label, color: choice.color, root: choice.root))
        }
        return guesses.sorted { $0.label < $1.label }
    }

    // MARK: - Judgment

    /// How much a word and a real name have in common: 0 for nothing, and over 1,000 for a very close match.
    static func kinship(_ tile: WordTile, _ clue: RootClue) -> Int {
        let shared = Set(tile.senses).intersection(clue.senses).count
        guard shared > 0 else { return 0 }
        return shared * 1_000 / max(tile.senses.count, clue.senses.count) + shared * 200
    }

    /// A misjudgment of about `size`, more often small than large.
    private func noise(_ size: Int, _ rng: inout SeededRNG) -> Int {
        rng.below(size + 1) + rng.below(size + 1) - size
    }
}

extension ColorFamily {
    /// Whether a color looks like this family to someone who knows the word.
    func suits(_ point: ColorPoint) -> Bool {
        let word = point.everydayWord
        switch self {
        case .red: return ["red", "brown", "pink", "orange"].contains(word)
        case .orange: return ["orange", "brown", "red"].contains(word)
        case .yellow: return ["yellow", "olive", "orange"].contains(word)
        case .green: return ["green", "olive"].contains(word)
        case .blue: return ["blue", "violet"].contains(word)
        case .violet, .purple: return ["violet", "purple", "blue"].contains(word)
        case .pink: return ["pink", "red", "purple", "orange"].contains(word)
        case .brown: return ["brown", "red", "olive", "orange"].contains(word)
        case .buff: return ["orange", "yellow", "brown"].contains(word)
        case .olive: return ["olive", "green", "brown"].contains(word)
        case .drab: return ["olive", "brown", "gray"].contains(word)
        case .gray: return ["gray", "blue", "green"].contains(word)
        case .black: return point.lightness < 4_500
        case .white: return point.lightness > 8_800
        }
    }
}
