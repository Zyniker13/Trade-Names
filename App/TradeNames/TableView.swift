import SwiftUI
import TradeNamesCore
import TradeNamesTable

/// The table: one screen for each stage of a round.
struct TableView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    let session: TableSession
    @State private var isLeaving = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Leave") { isLeaving = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("table.leave")
                Spacer()
                Text("Round \(session.game.rounds.count) of \(session.game.setup.rounds)")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.faded)
            }
            .padding(.horizontal, sizeClass == .regular ? 28 : 16)
            .frame(maxWidth: 1_180)
            stage
        }
        .confirmationDialog("Leave the table?", isPresented: $isLeaving, titleVisibility: .visible) {
            Button("Leave") { model.leaveTable() }
        } message: {
            Text(
                session.game.phase == .finished
                    ? "The game is over, so its paint card will be put away."
                    : "The game is saved. A turn you have not finished will start again.")
        }
    }

    @ViewBuilder private var stage: some View {
        switch session.stage {
        case .handOff(let seat): HandOffView(session: session, seat: seat)
        case .naming: if let view = session.view { NamingView(session: session, view: view) }
        case .guessing: if let view = session.view { GuessingView(session: session, view: view) }
        case .reveal: RevealView(session: session)
        case .paintCard: PaintCardView(session: session)
        }
    }
}

/// Keeps one player's secrets off the screen while the device changes hands.
struct HandOffView: View {
    let session: TableSession
    let seat: Int

    private var name: String { session.name(of: seat) }

    private var instruction: String {
        guard session.game.setup.mode == .teams else { return "Everyone else, look away." }
        return session.game.phase == .naming
            ? "Only the namer may look. The rest of the team, look away."
            : "The namer must keep quiet from here on. The rest of the team, take the device."
    }

    private var button: String {
        guard session.game.setup.mode == .teams else { return "I’m \(name)" }
        return session.game.phase == .naming ? "I’m the Namer" : "We’re Ready"
    }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            TradeLabel(text: "Pass to \(name)", byline: instruction)
            Button(button) { session.takeDevice() }.buttonStyle(.primary).accessibilityIdentifier("handoff.ready")
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: 480)
    }
}

/// Two columns where there is room, and one where there is not. The button stays in reach at the bottom.
struct TurnLayout<Leading: View, Trailing: View, Bottom: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let bottom: Bottom

    var body: some View {
        Group {
            if sizeClass == .regular {
                HStack(alignment: .top, spacing: 32) {
                    ScrollView { leading.padding(.vertical, 12) }
                    ScrollView { trailing.padding(.vertical, 12) }
                }
                .padding(.horizontal, 28)
                .frame(maxWidth: 1_180)
            } else {
                ScrollView {
                    VStack(spacing: 22) {
                        leading
                        trailing
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) { bottom }
                .frame(maxWidth: 560)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(Palette.board)
        }
    }
}

/// What the last real name tapped is, for a player who has not met it.
struct GlossLine: View {
    let view: SeatView
    let root: Int?

    var body: some View {
        Text(root.map { "\(view.roots[$0].root): \(view.roots[$0].gloss)" } ?? "Tap a name to see what it is.")
            .font(.subheadline)
            .foregroundStyle(Palette.faded)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("gloss")
    }
}
