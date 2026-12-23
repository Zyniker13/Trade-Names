import SwiftUI
import TradeNamesCore

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var mode = GameMode.party
    @State private var players: [Player] = [
        Player(name: "You", kind: .person), Player(name: "Mabel", kind: .clerk), Player(name: "Otis", kind: .clerk),
        Player(name: "Pearl", kind: .clerk),
    ]
    @State private var teams = ["Team One", "Team Two"]
    @State private var rounds = 3
    @State private var bookID = Catalog.ridgway.book.id

    struct Player: Identifiable {
        let id = UUID()
        var name: String
        var kind: Kind
    }

    enum Kind: String, CaseIterable, Identifiable {
        case person, apprentice, clerk, colorist
        var id: String { rawValue }

        var title: String {
            switch self {
            case .person: "Person"
            case .apprentice: "Easy Bot"
            case .clerk: "Medium Bot"
            case .colorist: "Hard Bot"
            }
        }

        var controller: Controller {
            switch self {
            case .person: .person
            case .apprentice: .bot(.apprentice)
            case .clerk: .bot(.clerk)
            case .colorist: .bot(.colorist)
            }
        }
    }

    private static let spareNames = ["Mabel", "Otis", "Pearl", "Rufus", "Hazel", "Amos", "Ivy", "Walter"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Game", selection: $mode) {
                        Text("Everyone for Themselves").tag(GameMode.party)
                        Text("Two Teams").tag(GameMode.teams)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("setup.mode")
                } footer: {
                    Text(
                        mode == .party
                            ? "Three to eight players share this device. Bots can fill empty seats."
                            : "One player on each team names three colors, and the rest of the team matches them. Each team needs at least two people."
                    )
                }
                if mode == .party { playerSection } else { teamSection }
                Section {
                    Stepper("Rounds: \(rounds)", value: $rounds, in: GameSetup.roundCounts)
                    if model.catalogs.count > 1 {
                        Picker("Names from", selection: $bookID) {
                            ForEach(model.catalogs, id: \.book.id) { Text($0.book.title).tag($0.book.id) }
                        }
                    }
                }
            }
            .navigationTitle("New Game")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Deal", action: deal).disabled(!canDeal).accessibilityIdentifier("setup.deal")
                }
            }
        }
    }

    private var playerSection: some View {
        Section {
            ForEach($players) { $player in
                HStack {
                    TextField("Name", text: $player.name).textInputAutocapitalization(.words)
                        .accessibilityLabel("Player name")
                    Picker("Played by", selection: $player.kind) {
                        ForEach(Kind.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .accessibilityLabel("Who plays \(player.name)")
                }
            }
            .onDelete { players.remove(atOffsets: $0) }
            if players.count < GameMode.party.seatCounts.upperBound {
                Button("Add a Player") {
                    let name = Self.spareNames.first { name in !players.contains { $0.name == name } }
                    players.append(Player(name: name ?? "Player \(players.count + 1)", kind: .person))
                }
                .accessibilityIdentifier("setup.add")
            }
        } header: {
            Text("Players")
        } footer: {
            if !players.contains(where: { $0.kind == .person }) {
                Text("At least one player must be a person.")
            } else if players.count < GameMode.party.seatCounts.lowerBound {
                Text("Add players until there are at least three.")
            } else {
                Text("Swipe left on a player to remove them.")
            }
        }
    }

    private var teamSection: some View {
        Section("Teams") {
            ForEach(teams.indices, id: \.self) { team in
                TextField("Team name", text: $teams[team]).textInputAutocapitalization(.words)
            }
        }
    }

    private var canDeal: Bool {
        mode == .teams
            || (GameMode.party.seatCounts.contains(players.count) && players.contains { $0.kind == .person })
    }

    private func deal() {
        // "You" fits only the one person at a table of bots.
        if players.count(where: { $0.kind == .person }) > 1 {
            for index in players.indices where players[index].name == "You" {
                players[index].name = "Player \(index + 1)"
            }
        }
        let seats =
            mode == .teams
            ? teams.enumerated().map { SeatSetup(name: tidy($0.element, or: "Team \($0.offset + 1)")) }
            : players.enumerated().map {
                SeatSetup(
                    name: tidy($0.element.name, or: "Player \($0.offset + 1)"), controller: $0.element.kind.controller)
            }
        dismiss()
        model.start(mode: mode, seats: seats, rounds: rounds, bookID: bookID)
    }

    private func tidy(_ name: String, or fallback: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : String(trimmed.prefix(20))
    }
}
