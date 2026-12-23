import ColorBook

/// Deals a round. The same seed always deals the same round.
struct Dealer {
    /// How far apart two colors in one family must be, and how far apart families must be.
    static let leastWithinFamily = 380
    static let leastBetweenFamilies = 1_150

    let catalog: Catalog
    var rng: SeededRNG

    init(catalog: Catalog, seed: UInt64) {
        self.catalog = catalog
        rng = SeededRNG(seed: seed)
    }

    mutating func deal(mode: GameMode, seats: Int, usedRoots: Set<String>) -> Round {
        let shelf = dealShelf(usedRoots: usedRoots)
        let rootOrder = shelf.indices.sorted { shelf[$0].root < shelf[$1].root }
        let places = rng.shuffled(Array(shelf.indices))
        let count = mode.secretsPerSeat
        let secrets = (0..<seats).map { Array(places[$0 * count..<($0 + 1) * count]) }
        let racks = dealRacks(shelf: shelf, secrets: secrets, size: mode.rackSize)
        return Round(
            mode: mode, shelf: shelf.map(\.id), rootOrder: rootOrder, secrets: secrets, racks: racks,
            names: Array(repeating: nil, count: seats), guesses: Array(repeating: nil, count: seats))
    }

    /// Three families of three: colors alike within a family, and clearly different between families.
    private mutating func dealShelf(usedRoots: Set<String>) -> [NamedColor] {
        let fresh = catalog.pool.filter { !usedRoots.contains($0.root) }
        var between = Self.leastBetweenFamilies
        while true {
            // Most deals work at once. Each failure asks for slightly less space between families. If the space
            // runs out, only the names have to differ, so this always ends.
            if let shelf = tryShelf(from: rng.shuffled(fresh), between: between) { return shelf }
            between = between * 19 / 20
        }
    }

    private mutating func tryShelf(from colors: [NamedColor], between: Int) -> [NamedColor]? {
        let within = min(Self.leastWithinFamily, between)
        var shelf: [NamedColor] = []
        for lead in colors where shelf.count < Round.shelfSize {
            var family = [lead]
            guard fits(lead, on: shelf, apart: between) else { continue }
            let near = colors.filter { $0.id != lead.id }.sorted {
                ($0.point.squaredDistance(to: lead.point), $0.id) < ($1.point.squaredDistance(to: lead.point), $1.id)
            }
            var close: [NamedColor] = []
            for color in near where close.count < 5 {
                if fits(color, on: shelf, apart: between), fits(color, on: [lead], apart: within) {
                    close.append(color)
                }
            }
            for color in rng.shuffled(close) where family.count < Round.familySize {
                if fits(color, on: family, apart: within) { family.append(color) }
            }
            if family.count == Round.familySize { shelf += rng.shuffled(family) }
        }
        return shelf.count == Round.shelfSize ? shelf : nil
    }

    private func fits(_ color: NamedColor, on others: [NamedColor], apart: Int) -> Bool {
        others.allSatisfy {
            $0.root != color.root
                && (apart < 50 || (!catalog.clash($0.root, color.root) && $0.point.distance(to: color.point) >= apart))
        }
    }

    /// Deals every seat its words. For each secret, two words lean toward its color and two toward its name,
    /// so no hand is hopeless; the rest are luck.
    private mutating func dealRacks(shelf: [NamedColor], secrets: [[Int]], size: Int) -> [[Int]] {
        let roots = Set(shelf.flatMap { $0.root.lowercased().split(whereSeparator: { !$0.isLetter }) })
        var deck = rng.shuffled(
            catalog.tiles.indices.filter { !roots.contains(catalog.tiles[$0].word.lowercased()[...]) })
        func take(_ position: Int) -> Int { deck.remove(at: position) }

        var racks = secrets.map { _ in [Int]() }
        for (seat, places) in secrets.enumerated() {
            for place in places {
                let color = shelf[place]
                let senses = Set(catalog.clue(for: color.root)?.senses ?? [])
                for _ in 0..<2 {
                    let near = deck.indices.compactMap { position in
                        catalog.tiles[deck[position]].pull.map { (position, $0.squaredDistance(to: color.point)) }
                    }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.prefix(8)
                    racks[seat].append(take(near[near.startIndex + rng.below(near.count)].0))
                }
                for _ in 0..<2 {
                    let akin = deck.indices.map { position in
                        (position, senses.intersection(catalog.tiles[deck[position]].senses).count)
                    }.sorted { (-$0.1, $0.0) < (-$1.1, $1.0) }.prefix(10)
                    racks[seat].append(take(akin[akin.startIndex + rng.below(akin.count)].0))
                }
            }
        }
        for seat in racks.indices {
            while racks[seat].count < size { racks[seat].append(take(deck.count - 1)) }
            racks[seat] = rng.shuffled(racks[seat])
        }
        return racks
    }
}
