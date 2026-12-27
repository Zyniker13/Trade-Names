import SwiftUI
import TradeNamesCore
import TradeNamesTable

/// The answers for the round, and the score.
struct RevealView: View {
    @Environment(AppModel.self) private var model
    let session: TableSession
    /// Counted from zero. In a far game, later rounds may already be under way.
    let round: Int

    private var entries: [PaintCardEntry] {
        session.game.paintCard(catalog: session.catalog).filter { $0.round == round }
    }

    var body: some View {
        TurnLayout {
            VStack(spacing: 14) {
                SectionTitle("What they really were")
                ForEach(entries) { entry in
                    PaintCardRow(entry: entry, session: session, showsReaders: true)
                }
                BookNotice(catalog: session.catalog)
            }
        } trailing: {
            ScoreList(session: session, roundPoints: session.game.rounds[round].points)
        } bottom: {
            LessonCard(session: session)
            Button(button) {
                if session.lesson != nil {
                    model.finishLesson()
                } else {
                    try? session.nextRound()
                    model.save()
                }
            }
            .buttonStyle(.primary)
            .accessibilityIdentifier("reveal.next")
        }
    }
}

extension RevealView {
    private var button: String {
        if session.lesson != nil { return "Open the Shop" }
        return round + 1 == session.game.setup.rounds ? "See the Paint Card" : "Next Round"
    }
}

struct ScoreList: View {
    let session: TableSession
    var roundPoints: [Int]?

    var body: some View {
        let scores = session.scores
        let order = scores.indices.sorted { (-scores[$0], $0) < (-scores[$1], $1) }
        VStack(spacing: 10) {
            SectionTitle("Score")
            VStack(spacing: 0) {
                ForEach(order, id: \.self) { seat in
                    HStack {
                        Text(session.name(of: seat)).font(.headline)
                        Spacer()
                        if let roundPoints { Text("+\(roundPoints[seat])").foregroundStyle(Palette.faded) }
                        Text("\(scores[seat])").font(.title3.weight(.bold)).frame(minWidth: 44, alignment: .trailing)
                    }
                    .monospacedDigit()
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .accessibilityElement(children: .combine)
                    if seat != order.last { Divider().padding(.leading, 14) }
                }
            }
            .background(Palette.card)
        }
    }
}

/// One color under both of its names.
struct PaintCardRow: View {
    let entry: PaintCardEntry
    let session: TableSession
    var showsReaders = false

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Color(entry.srgb)).frame(width: 92)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.tradeName).font(.printed(.title3))
                Text(entry.realName).font(.system(.body, design: .serif))
                Text(entry.gloss).font(.footnote).foregroundStyle(Palette.faded)
                Text(credit).font(.footnote).foregroundStyle(Palette.faded)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.card)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.tradeName) was \(entry.realName), \(entry.point.spokenDescription). \(credit)")
    }

    private var credit: String {
        let author = "Named by \(author(entry.author))."
        guard showsReaders else { return author }
        if session.game.setup.mode == .teams {
            switch (entry.foundColor.isEmpty, entry.foundRoot.isEmpty) {
            case (false, false): return "\(author) The team found both."
            case (false, true): return "\(author) The team found the color."
            case (true, false): return "\(author) The team found the name."
            case (true, true): return "\(author) The team missed both."
            }
        }
        return "\(author) Color: \(readers(entry.foundColor)). Name: \(readers(entry.foundRoot))."
    }

    private func author(_ seat: Int) -> String {
        let name = session.name(of: seat)
        return name == "You" ? "you" : name
    }

    private func readers(_ seats: [Int]) -> String {
        if seats.isEmpty { return "nobody" }
        if seats.count == session.game.seatCount - 1 { return "everyone" }
        return seats.map(session.name(of:)).formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
    }
}

/// The end of the game: every color of the evening under both of its names.
struct PaintCardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    let session: TableSession
    @State private var picture: Image?

    private var entries: [PaintCardEntry] { session.game.paintCard(catalog: session.catalog) }

    private var headline: String {
        let winners = session.game.leaders.map(session.name(of:))
        let names = winners.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
        return winners.count == 1 ? "\(names) \(names == "You" ? "win" : "wins")" : "\(names) tie"
    }

    var body: some View {
        TurnLayout {
            VStack(spacing: 14) {
                TradeLabel(text: headline, byline: "The evening’s paint card")
                ScoreList(session: session)
            }
        } trailing: {
            VStack(spacing: 8) {
                ForEach(entries) { PaintCardRow(entry: $0, session: session) }
                BookNotice(catalog: session.catalog)
            }
        } bottom: {
            if let picture {
                ShareLink(item: picture, preview: SharePreview("Paint card", image: picture)) {
                    Text("Share the Paint Card")
                }
                .buttonStyle(.secondary)
                .accessibilityIdentifier("card.share")
            }
            Button("Back to the Shop") {
                session.putAway()
                model.leaveTable()
            }
            .buttonStyle(.primary)
            .accessibilityIdentifier("card.done")
        }
        .onAppear(perform: draw)
    }

    private func draw() {
        let renderer = ImageRenderer(content: SharedPaintCard(entries: entries, session: session))
        renderer.scale = displayScale
        picture = renderer.uiImage.map(Image.init(uiImage:))
    }
}

/// The paint card as a picture to send.
struct SharedPaintCard: View {
    let entries: [PaintCardEntry]
    let session: TableSession

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Trade Names").font(.printed(.title)).foregroundStyle(Palette.labelText)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Palette.label)
            ForEach(entries) { PaintCardRow(entry: $0, session: session) }
            BookNotice(catalog: session.catalog)
        }
        .padding(16)
        .frame(width: 420)
        .background(Palette.board)
        .foregroundStyle(Palette.ink)
        .environment(\.colorScheme, .light)
    }
}
