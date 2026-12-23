import ColorBook

/// What one seat may see. Screens and bots work only from this, so neither can give a secret away.
public struct SeatView: Hashable, Sendable {
    public struct Color: Hashable, Sendable {
        public let srgb: SRGB
        public let point: ColorPoint
    }

    public struct Secret: Hashable, Sendable {
        /// Where the color is on the shelf.
        public let color: Int
        /// Where its real name is in the alphabetical list.
        public let root: Int
        /// The whole real name, with its color word.
        public let fullName: String
    }

    public struct Rack: Hashable, Sendable {
        /// The tile's position in the catalog, which is how a `TradeName` refers to it.
        public let id: Int
        public let tile: WordTile
    }

    public struct Label: Hashable, Sendable {
        public let id: Int
        public let author: Int
        public let first: WordTile
        public let second: WordTile

        public var text: String { "\(first.word) \(second.word)" }
    }

    public let seat: Int
    public let phase: Phase
    /// Nine colors. Each run of three is a family.
    public let colors: [Color]
    /// Nine real names in alphabetical order, without their color words unless the book must show them whole.
    public let roots: [RootClue]
    public let secrets: [Secret]
    public let rack: [Rack]
    /// The trade names this seat reads. Empty until every seat has handed its own in.
    public let labels: [Label]

    public init(game: Game, seat: Int, catalog: Catalog) {
        let round = game.round
        let entries = round.shelf.compactMap { catalog.book.entry(id: $0) }
        self.seat = seat
        phase = game.phase
        colors = entries.map { Color(srgb: $0.srgb, point: $0.point) }
        roots = round.rootOrder.map { place in
            let root = entries[place].root
            return RootClue(
                root: catalog.matchName(of: entries[place]), senses: catalog.clue(for: root)?.senses ?? [],
                gloss: catalog.clue(for: root)?.gloss ?? "")
        }
        // A team's readers take the device once its namer is done, and must not see what the namer saw.
        let seesSecrets = round.mode == .party || game.phase == .naming
        secrets =
            !seesSecrets
            ? []
            : round.secrets[seat].map { place in
                Secret(
                    color: place, root: round.rootOrder.firstIndex(of: place) ?? 0,
                    fullName: catalog.book.displayName(of: entries[place]))
            }
        rack = seesSecrets ? round.racks[seat].map { Rack(id: $0, tile: catalog.tiles[$0]) } : []
        labels =
            !round.isNamed
            ? []
            : round.labels(readBy: seat).compactMap { label in
                round.name(ofLabel: label).map {
                    Label(
                        id: label, author: round.author(ofLabel: label), first: catalog.tiles[$0.first],
                        second: catalog.tiles[$0.second])
                }
            }
    }
}

/// One color under both of its names, for the reveal and for the paint card at the end.
public struct PaintCardEntry: Hashable, Identifiable, Sendable {
    public let id: String
    public let round: Int
    public let author: Int
    public let tradeName: String
    public let realName: String
    public let gloss: String
    public let srgb: SRGB
    public let point: ColorPoint
    /// Seats that found the color, and seats that found the real name.
    public let foundColor: [Int]
    public let foundRoot: [Int]
}

extension Game {
    /// Every color that has been renamed and revealed, in the order it was played.
    public func paintCard(catalog: Catalog) -> [PaintCardEntry] {
        rounds.enumerated().filter { $0.element.isGuessed }.flatMap { number, round in
            (0..<round.labelCount).compactMap { label -> PaintCardEntry? in
                guard let entry = catalog.book.entry(id: round.shelf[round.target(ofLabel: label)]),
                    let name = round.name(ofLabel: label)
                else { return nil }
                let answers = round.guesses.enumerated().flatMap { seat, guesses in
                    (guesses ?? []).filter { $0.label == label }.map { (seat, $0) }
                }
                return PaintCardEntry(
                    id: "\(number)-\(label)", round: number, author: round.author(ofLabel: label),
                    tradeName: "\(catalog.tiles[name.first].word) \(catalog.tiles[name.second].word)",
                    realName: catalog.book.displayName(of: entry), gloss: catalog.clue(for: entry.root)?.gloss ?? "",
                    srgb: entry.srgb, point: entry.point,
                    foundColor: answers.filter { round.colorIsRight($0.1) }.map(\.0),
                    foundRoot: answers.filter { round.rootIsRight($0.1) }.map(\.0))
            }
        }
    }
}
