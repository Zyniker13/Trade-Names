import SwiftUI
import TradeNamesTable

/// Games with people far away, at home.
struct FarSection: View {
    @Environment(AppModel.self) private var model
    @State private var isBeginning = false
    @State private var leaving: Correspondence.Row?

    private var post: Correspondence { model.online.post }

    var body: some View {
        VStack(spacing: 10) {
            SectionTitle("Play with friends far away")
            if post.isOpen {
                ForEach(Array(post.rows.enumerated()), id: \.element.id) { index, row in game(row, index) }
                if post.isInTrouble { TroubleNotice(post: post) }
                Button("New Game Far Away") { isBeginning = true }.buttonStyle(.secondary)
                    .accessibilityIdentifier("far.new")
            } else if model.online.canSignIn {
                Button("Sign In to Game Center") { model.online.signIn() }.buttonStyle(.secondary)
            } else {
                Text(
                    model.online.isRestricted
                        ? "Online play is turned off for this player."
                        : "Game Center carries the turns. To use it, sign in to Game Center in the Settings app."
                )
                .font(.subheadline).foregroundStyle(Palette.faded)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sheet(isPresented: $isBeginning) { BeginFarView() }
        .confirmationDialog(
            leaving?.canOpen == true ? "Give up this game?" : "Put this game away?",
            isPresented: Binding {
                leaving != nil
            } set: {
                if !$0 { leaving = nil }
            }, titleVisibility: .visible, presenting: leaving
        ) { row in
            Button(row.canOpen ? "Give Up This Game" : "Put It Away", role: .destructive) {
                Task { await post.leave(row.id) }
            }
        } message: { row in
            Text(
                row.canOpen ? "If others are still playing, a bot takes your place." : "It can’t be played any further."
            )
        }
    }

    private func game(_ row: Correspondence.Row, _ index: Int) -> some View {
        HStack(spacing: 0) {
            Button {
                model.openFar(row.id)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title(row)).font(.headline)
                    Text(detail(row)).font(.subheadline).foregroundStyle(
                        row.state == .yours ? Palette.ink : Palette.faded)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!row.canOpen)
            .accessibilityIdentifier("far.\(index)")
            Button {
                leaving = row
            } label: {
                Image(systemName: "xmark").frame(width: 48, height: 48).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.canOpen ? "Give up this game" : "Put this game away")
            .accessibilityIdentifier("far.leave.\(index)")
        }
        .background(Palette.card, in: .rect(cornerRadius: 6))
        .overlay(alignment: .leading) {
            if row.state == .yours { Rectangle().fill(Palette.label).frame(width: 5) }
        }
        .clipShape(.rect(cornerRadius: 6))
    }

    private func title(_ row: Correspondence.Row) -> String {
        let named = row.others.compactMap { $0 }
        let missing = row.others.count - named.count
        let strangers = missing == 0 ? [] : [missing == 1 ? "someone new" : "\(missing) new players"]
        let everyone = (named + strangers).formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
        return "With \(everyone)"
    }

    private func detail(_ row: Correspondence.Row) -> String {
        switch row.state {
        case .yours: "Something new for you"
        case .waiting(let name?): "Waiting for \(name)"
        case .waiting(nil): "Waiting for the others"
        case .unsent: "Your turn is saved, and not yet sent"
        case .everyoneLeft: "Everyone else has left"
        case .otherVersion: "Needs the same version of the game for everyone. Look for an update."
        case .unreadable: "This game can’t be opened"
        }
    }
}

/// Says that Game Center did not answer, and offers to ask again.
struct TroubleNotice: View {
    let post: Correspondence

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Game Center didn’t answer. Everything you did is saved here.")
                .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            Button("Try Again") { Task { await post.refresh() } }.buttonStyle(.secondary)
        }
        .padding(14)
        .background(Palette.well, in: .rect(cornerRadius: 6))
    }
}

/// Sets up a game with people far away.
struct BeginFarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var options = FarOptions()
    @State private var invited: [Friend] = []

    private var post: Correspondence { model.online.post }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("People: \(options.people)", value: people, in: FarOptions.peopleCounts)
                        .accessibilityIdentifier("far.people")
                    Stepper("Bots: \(options.bots)", value: bots, in: FarOptions.fewestBots(with: options.people)...3)
                    Stepper("Rounds: \(options.rounds)", value: rounds, in: 1...5)
                } footer: {
                    Text(
                        "Everyone plays on their own device, one turn at a time. Each turn may take about a week. After that, a bot may play it."
                    )
                }
                Section {
                    ForEach(post.friends) { friend in
                        let isInvited = invited.contains(friend)
                        Button {
                            if isInvited { invited.removeAll { $0 == friend } } else { invited.append(friend) }
                        } label: {
                            HStack {
                                Text(friend.name)
                                Spacer()
                                if isInvited { Image(systemName: "checkmark").fontWeight(.semibold) }
                            }
                            .contentShape(.rect)
                        }
                        .disabled(!isInvited && invited.count >= options.people - 1)
                        .accessibilityAddTraits(isInvited ? .isSelected : [])
                        .accessibilityIdentifier("far.friend.\(friend.id)")
                    }
                } header: {
                    Text("Friends")
                } footer: {
                    Text(seating)
                }
                if post.isInTrouble {
                    Section { Text("Game Center didn’t answer. Try again in a moment.") }
                }
            }
            .disabled(post.isBeginning)
            .overlay { if post.isBeginning { ProgressView() } }
            .navigationTitle("New Game Far Away")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Begin", action: begin).disabled(post.isBeginning).accessibilityIdentifier("far.begin")
                }
            }
        }
        .task { await post.loadFriends() }
    }

    private var seating: String {
        let open = options.people - 1 - invited.count
        let seats =
            switch open {
            case 0: "Every seat is taken."
            case 1: "One seat is open. Game Center finds someone who wants the same kind of game."
            default: "\(open) seats are open. Game Center finds people who want the same kind of game."
            }
        return post.friends.isEmpty ? "Your Game Center friends would be listed here. \(seats)" : seats
    }

    private var people: Binding<Int> {
        Binding {
            options.people
        } set: {
            options = FarOptions(people: $0, bots: options.bots, rounds: options.rounds)
            invited = Array(invited.prefix(options.people - 1))
        }
    }

    private var bots: Binding<Int> {
        Binding {
            options.bots
        } set: {
            options = FarOptions(people: options.people, bots: $0, rounds: options.rounds)
        }
    }

    private var rounds: Binding<Int> {
        Binding {
            options.rounds
        } set: {
            options = FarOptions(people: options.people, bots: options.bots, rounds: $0)
        }
    }

    private func begin() {
        Task {
            let game = await post.begin(with: invited, options: options)
            // Someone else's match may be joined before it is this player's turn. Then it only shows in the list.
            guard game != nil || !post.isInTrouble else { return }
            dismiss()
            if let game { model.openFar(game.id) }
        }
    }
}

/// The table while someone far away has the turn.
struct WaitingView: View {
    @Environment(AppModel.self) private var model
    let session: TableSession
    let seat: Int?

    private var post: Correspondence { model.online.post }
    private var isDeserted: Bool { session.far.flatMap { post.row($0.id) }?.state == .everyoneLeft }

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            if isDeserted {
                TradeLabel(text: "Everyone else has left", byline: "This game can’t go on.")
            } else {
                TradeLabel(
                    text: "Waiting for \(seat.map(session.name(of:)) ?? "the others")",
                    byline: "Game Center tells you when there is something new.")
            }
            if post.isInTrouble { TroubleNotice(post: post) }
            if session.game.completedRounds > 0 { ScoreList(session: session) }
            Button("Back to the Shop") { model.leaveTable() }.buttonStyle(.primary)
                .accessibilityIdentifier("waiting.leave")
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: 480)
    }
}
