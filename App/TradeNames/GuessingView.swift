import SwiftUI
import TradeNamesCore
import TradeNamesTable

/// A player matches each trade name to a color and to a real name.
struct GuessingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    let session: TableSession
    let view: SeatView
    @State private var lookedUp: Int?
    @State private var isConfirming = false

    var body: some View {
        TurnLayout {
            VStack(spacing: 14) {
                SectionTitle(session.game.setup.mode == .teams ? "Your namer’s new names" : "Your rivals’ trade names")
                VStack(spacing: 6) {
                    ForEach(view.labels, id: \.id) { label in row(label) }
                }
            }
        } trailing: {
            VStack(spacing: 14) {
                // On a narrow screen the list of names scrolls away, so the one in hand comes along.
                if sizeClass != .regular && view.labels.count > 1 { stepper }
                SectionTitle("Which color does \(chosenName) show?")
                ShelfView(
                    view: view, caption: colorCaption,
                    isChosen: { session.label(withColor: $0) == session.selectedLabel },
                    isDimmed: { place in view.secrets.contains { $0.color == place } }, chipHeight: 84,
                    action: { session.choose(color: $0) })
                SectionTitle("Which real name does \(chosenName) hint at?")
                RootSlips(
                    view: view, isChosen: { session.label(withRoot: $0) == session.selectedLabel },
                    isUsed: { session.label(withRoot: $0) != nil },
                    isOwn: { root in view.secrets.contains { $0.root == root } },
                    action: { root in
                        lookedUp = root
                        session.choose(root: root)
                    })
                GlossLine(view: view, root: lookedUp)
                BookNotice(catalog: session.catalog)
            }
        } bottom: {
            LessonCard(session: session)
            Button("Hand In Matches") {
                if session.blankHalves > 0 { isConfirming = true } else { submit() }
            }
            .buttonStyle(.primary)
            .disabled(!session.canSubmitGuesses)
            .accessibilityIdentifier("guessing.submit")
        }
        .confirmationDialog("Some matches are blank.", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Hand In Anyway", action: submit)
        } message: {
            Text("A blank scores nothing, and a wrong match costs nothing.")
        }
    }

    private var stepper: some View {
        let place = view.labels.firstIndex { $0.id == session.selectedLabel } ?? 0
        return HStack(spacing: 6) {
            step(to: place - 1, icon: "chevron.left", spoken: "Previous name")
            TradeLabel(text: view.labels[place].text, byline: "\(place + 1) of \(view.labels.count)")
            step(to: place + 1, icon: "chevron.right", spoken: "Next name")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func step(to place: Int, icon: String, spoken: String) -> some View {
        let count = view.labels.count
        return Button {
            session.select(label: view.labels[(place + count) % count].id)
        } label: {
            Image(systemName: icon).font(.headline)
                .frame(width: 48).frame(maxHeight: .infinity)
                .background(Palette.card)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(icon)
    }

    private var chosenName: String {
        view.labels.first { $0.id == session.selectedLabel }.map { "“\($0.text)”" } ?? "it"
    }

    private func submit() {
        try? session.submitGuesses()
        model.save()
    }

    /// The first letters of the trade name a color was given to.
    private func colorCaption(_ place: Int) -> String? {
        if view.secrets.contains(where: { $0.color == place }) { return "Yours" }
        guard let label = session.label(withColor: place) else { return nil }
        return view.labels.first { $0.id == label }?.text
    }

    private func row(_ label: SeatView.Label) -> some View {
        let guess = session.draftGuesses[label.id]
        let isChosen = session.selectedLabel == label.id
        let color = guess?.color.map { "Color \(shelfLetter($0))" } ?? "No color yet"
        let root = guess?.root.map { view.roots[$0].root } ?? "No name yet"
        return Button {
            session.select(label: label.id)
        } label: {
            HStack(spacing: 0) {
                TradeLabel(
                    text: label.text,
                    byline: session.game.setup.mode == .teams ? nil : "by \(session.name(of: label.author))",
                    isChosen: isChosen, fillsHeight: true)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Rectangle()
                            .fill(guess?.color.map { Color(view.colors[$0].srgb) } ?? Palette.well)
                            .frame(width: 26, height: 20)
                        Text(color).font(.footnote)
                    }
                    Text(root).font(.printed(.footnote)).fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(width: 138, alignment: .leading)
                .frame(maxHeight: .infinity)
                .background(Palette.card)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label.text). \(color). \(root).")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("label.\(label.id)")
        .lessonTarget(.label(label.id))
    }
}
