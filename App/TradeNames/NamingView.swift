import SwiftUI
import TradeNamesCore
import TradeNamesTable

/// A player builds a new name for each secret color.
struct NamingView: View {
    @Environment(AppModel.self) private var model
    let session: TableSession
    let view: SeatView
    @State private var lookedUp: Int?

    var body: some View {
        TurnLayout {
            VStack(spacing: 14) {
                ForEach(view.secrets.indices, id: \.self) { secret in secretCard(secret) }
                SectionTitle("Your words")
                FlowLayout {
                    ForEach(view.rack, id: \.id) { word in tile(word) }
                }
            }
        } trailing: {
            VStack(spacing: 14) {
                SectionTitle("The whole shelf")
                ShelfView(
                    view: view, caption: { place in view.secrets.contains { $0.color == place } ? "Yours" : nil },
                    isChosen: { place in view.secrets.contains { $0.color == place } }, chipHeight: 76)
                SectionTitle("The real names, without their color words")
                RootSlips(
                    view: view, isChosen: { root in view.secrets.contains { $0.root == root } },
                    action: { lookedUp = $0 })
                GlossLine(view: view, root: lookedUp)
                BookNotice(catalog: session.catalog)
            }
        } bottom: {
            LessonCard(session: session)
            Button(view.secrets.count == 1 ? "Use This Name" : "Use These Names") {
                try? session.submitNames()
                model.save()
            }
            .buttonStyle(.primary)
            .disabled(!session.canSubmitNames)
            .accessibilityIdentifier("naming.submit")
        }
    }

    private func secretCard(_ index: Int) -> some View {
        let secret = view.secrets[index]
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Rectangle().fill(Color(view.colors[secret.color].srgb))
                    .frame(width: view.secrets.count == 1 ? 96 : 64, height: view.secrets.count == 1 ? 72 : 56)
                    .accessibilityLabel(view.colors[secret.color].point.spokenDescription)
                VStack(alignment: .leading, spacing: 3) {
                    Text(secret.fullName).font(.printed(.title3)).fixedSize(horizontal: false, vertical: true)
                    Text(view.roots[secret.root].gloss).font(.subheadline).foregroundStyle(Palette.faded)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                slot(TableSession.Slot(name: index, word: 0), prompt: "Shows the color")
                Button {
                    session.swapWords(of: index)
                } label: {
                    Image(systemName: "arrow.left.arrow.right").frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Trade places")
                .accessibilityIdentifier("swap.\(index)")
                slot(TableSession.Slot(name: index, word: 1), prompt: "Hints at the name")
            }
        }
        .padding(12)
        .background(Palette.card)
    }

    private func slot(_ slot: TableSession.Slot, prompt: String) -> some View {
        let word = session.tile(in: slot).map { session.catalog.tiles[$0].word }
        let isActive = session.activeSlot == slot && !session.canSubmitNames
        return Button {
            if let id = session.tile(in: slot) {
                session.tap(tile: id)
            } else {
                session.select(slot: slot)
            }
        } label: {
            VStack(spacing: 2) {
                Text(word ?? " ").font(.printed(.title3)).foregroundStyle(Palette.labelText)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(prompt).font(.caption).foregroundStyle(Palette.labelFaded)
                    .multilineTextAlignment(.center)
            }
            .padding(8)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(Palette.label)
            .overlay { Rectangle().strokeBorder(Palette.labelText, lineWidth: isActive ? 2 : 0).padding(3) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(prompt): \(word ?? "empty")")
        .accessibilityHint(word == nil ? "Chooses which word to fill next" : "Takes the word back")
        .accessibilityIdentifier("slot.\(slot.name).\(slot.word)")
    }

    private func tile(_ word: SeatView.Rack) -> some View {
        let isUsed = session.slot(of: word.id) != nil
        return Button {
            session.tap(tile: word.id)
        } label: {
            Text(word.tile.word)
                .font(.body.weight(.medium))
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .background(isUsed ? Palette.well : Palette.card)
                .foregroundStyle(isUsed ? Palette.faded : Palette.ink)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isUsed ? .isSelected : [])
        .accessibilityIdentifier("tile.\(word.id)")
        .lessonTarget(.tile(word.id))
    }
}
