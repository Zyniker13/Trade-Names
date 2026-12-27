import ColorBook
import TradeNamesCore

/// The first game: one real round with two rivals whose turns are written out, so that everything it says is true.
///
/// The player is told what to tap while making a name and while reading the first rival's. The second rival's name is
/// theirs to read, and no answer is wrong enough to stop the lesson.
public struct Lesson: Hashable, Sendable {
    public enum Target: Hashable, Sendable {
        case tile(Int)
        case submitNames
        case label(Int)
        case color(Int)
        case root(Int)
        case submitGuesses
    }

    public enum Step: Hashable, Sendable {
        /// Read about the secret, and go on.
        case secret
        case firstWord(tile: Int)
        case secondWord(tile: Int)
        case handInName
        case guidedColor(Int)
        case guidedRoot(Int)
        /// Choose the other rival's name from the list.
        case nextName(label: Int)
        case ownReading
        case handInMatches
        case points

        /// The one control that this step asks for, if there is just one.
        public var target: Target? {
            switch self {
            case .firstWord(let tile), .secondWord(let tile): .tile(tile)
            case .handInName: .submitNames
            case .guidedColor(let color): .color(color)
            case .guidedRoot(let root): .root(root)
            case .nextName(let label): .label(label)
            case .handInMatches: .submitGuesses
            case .secret, .ownReading, .points: nil
            }
        }

        func allows(_ wanted: Target) -> Bool {
            switch (self, wanted) {
            case (.ownReading, .color), (.ownReading, .root): true
            // Until the matches are handed in, the player may still change their mind about the second name.
            case (.handInMatches, .color), (.handInMatches, .root): true
            default: target == wanted
            }
        }
    }

    static let catalog = Catalog.ridgway
    static let seed: UInt64 = 132
    static let setup = GameSetup(
        seats: [
            SeatSetup(name: "You"), SeatSetup(name: "Mabel", controller: .bot(.clerk)),
            SeatSetup(name: "Otis", controller: .bot(.clerk)),
        ], rounds: 1, seed: seed)

    /// The names everyone is dealt the words for, by seat: Cartridge Buff, Hydrangea Pink, and Verdigris Green.
    static let names = [("Tusk", "Gunpowder"), ("Sunrise", "Spring"), ("Clover", "Vintage")]
    /// The rival whose name is read together: Otis, whose first word is the plainer of the two.
    static let guidedLabel = 2
    static let ownLabel = 1

    var hasReadSecret = false

    public init() {}

    /// What the rivals do. Mabel reads the player's whole name and Otis only half of it, so the points show both.
    static func rivalAction(seat: Int, in game: Game) -> Action {
        if game.phase == .naming { return .name(seat: seat, names: [tradeName(of: seat)]) }
        func right(_ label: Int, color: Int? = nil, root: Int? = nil) -> Guess {
            let place = game.round.target(ofLabel: label)
            return Guess(label: label, color: color ?? place, root: root ?? game.round.rootOrder.firstIndex(of: place))
        }
        // Mabel takes Verdigris for its neighbor Methyl, and Otis takes the pale buff for the pale pink.
        return .guess(
            seat: seat, guesses: seat == 1 ? [right(0), right(2, root: 4)] : [right(0, color: 6), right(1)])
    }

    static func tradeName(of seat: Int) -> TradeName {
        let words = names[seat]
        return TradeName(first: tile(words.0), second: tile(words.1))
    }

    private static func tile(_ word: String) -> Int { catalog.tiles.firstIndex { $0.word == word } ?? 0 }

    @MainActor
    func step(in session: TableSession) -> Step? {
        let round = session.game.round
        switch session.stage {
        case .naming:
            let name = Self.tradeName(of: 0)
            if !hasReadSecret { return .secret }
            if session.slot(of: name.first) == nil { return .firstWord(tile: name.first) }
            if session.slot(of: name.second) == nil { return .secondWord(tile: name.second) }
            return .handInName
        case .guessing:
            let guided = session.draftGuesses[Self.guidedLabel]
            let own = session.draftGuesses[Self.ownLabel]
            let place = round.target(ofLabel: Self.guidedLabel)
            if session.selectedLabel == Self.guidedLabel {
                if guided?.color == nil { return .guidedColor(place) }
                if guided?.root == nil { return .guidedRoot(round.rootOrder.firstIndex(of: place) ?? 0) }
                return .nextName(label: Self.ownLabel)
            }
            return own?.color == nil || own?.root == nil ? .ownReading : .handInMatches
        case .reveal: return .points
        case .handOff, .paintCard, .waiting: return nil
        }
    }
}

extension TableSession {
    /// What the lesson says now.
    public var lessonText: String? {
        guard let step = lessonStep else { return nil }
        switch step {
        case .secret:
            return
                "This color is your secret. In 1912 a book of colors named it Cartridge Buff. You will give it a new name, and your rivals will try to work out both what it looks like and what it was called."
        case .firstWord:
            return "The first word shows the color. A tusk is ivory, which is close to your pale buff. Tap “Tusk.”"
        case .secondWord:
            return
                "The second word hints at the real name. A cartridge holds gunpowder. Tap “Gunpowder.”"
        case .handInName:
            return
                "“Tusk Gunpowder” gives your rivals a fair chance. That is good for you, because you score when they read it right. Hand it in."
        case .guidedColor(let color):
            return
                "Otis wrote “Clover Vintage.” Clover is green, and color \(Self.letter(color)) is the closest green to it. Tap color \(Self.letter(color))."
        case .guidedRoot:
            return
                "Now the second word. Something vintage has aged, and verdigris is the crust on old copper. Tap “Verdigris.”"
        case .nextName: return "That is one name read. Mabel’s is next. Tap “Sunrise Spring.”"
        case .ownReading:
            return
                "Read this one yourself. Which color looks like a sunrise? Which real name belongs to spring? A wrong match costs nothing."
        case .handInMatches: return "Both halves are matched. Change them if you like, and then hand them in."
        case .points:
            let mine = game.round.guesses[0]?.first { $0.label == Lesson.ownLabel }
            let right = mine.map { [game.round.colorIsRight($0), game.round.rootIsRight($0)].count { $0 } } ?? 0
            let reading = [
                "You missed both halves of Mabel’s name.", "You read half of Mabel’s name.",
                "You read both halves of Mabel’s name.",
            ]
            return
                "\(reading[right]) Each half you read right is a point for you and a point for its writer. Your rivals read three halves of “Tusk Gunpowder,” so it earned you three points."
        }
    }

    private static func letter(_ place: Int) -> String { String(Character(UnicodeScalar(UInt8(65 + place)))) }
}
