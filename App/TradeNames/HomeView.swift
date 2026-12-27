import SwiftUI
import TradeNamesCore

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case newGame, howToPlay, settings
        var id: String { rawValue }
    }

    /// Nine colors from the book to dress the front of the shop.
    private let window = [
        "old-gold", "peacock-blue", "coral-red", "sage-green", "mummy-brown", "forget-me-not-blue",
        "carrot-red", "yew-green", "dahlia-purple",
    ].compactMap { Catalog.ridgway.book.entry(id: $0) }

    var body: some View {
        GeometryReader { screen in
            ScrollView {
                VStack(spacing: 24) {
                    Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(0..<3, id: \.self) { row in
                            GridRow {
                                ForEach(window.dropFirst(row * 3).prefix(3)) { entry in
                                    Rectangle().fill(Color(entry.srgb)).frame(height: sizeClass == .regular ? 128 : 84)
                                        .padding(6).background(Palette.card)
                                }
                            }
                        }
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Trade Names").font(.printed(.largeTitle)).foregroundStyle(Palette.labelText)
                            .accessibilityAddTraits(.isHeader)
                        Text("Give a color a new name, so good that your rivals can work out what it really is.")
                            .foregroundStyle(Palette.labelFaded)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.label)

                    VStack(spacing: 10) {
                        if model.hasSavedGame {
                            Button("Resume Game") { model.resume() }.buttonStyle(.primary)
                                .accessibilityIdentifier("home.resume")
                            Button("New Game") { sheet = .newGame }.buttonStyle(.secondary)
                                .accessibilityIdentifier("home.new")
                        } else {
                            Button("New Game") { sheet = .newGame }.buttonStyle(.primary)
                                .accessibilityIdentifier("home.new")
                        }
                        Button("How to Play") { sheet = .howToPlay }.buttonStyle(.secondary)
                            .accessibilityIdentifier("home.how")
                        Button("Settings and Credits") { sheet = .settings }.buttonStyle(.secondary)
                            .accessibilityIdentifier("home.settings")
                    }
                    FarSection()
                }
                .padding(20)
                .frame(maxWidth: sizeClass == .regular ? 680 : 560)
                .frame(maxWidth: .infinity, minHeight: screen.size.height)
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .newGame: SetupView()
            case .howToPlay: HowToPlayView()
            case .settings: SettingsView()
            }
        }
    }
}

struct HowToPlayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private let steps: [(title: String, text: String)] = [
        (
            "The shelf",
            "Nine colors sit on a shelf in three families of three. Beside them are their nine real names, in alphabetical order. Color words are left off, so Prussian Blue is only “Prussian.”"
        ),
        (
            "Your secret",
            "You are given one color and its real name. Build a new name for it from two of your twelve words."
        ),
        (
            "One job for each word",
            "The first word shows the color. The second word hints at the real name. “Midnight Regiment” is a dark blue named after something military, so it could be Prussian."
        ),
        (
            "Match them up",
            "When every new name is on the table, match each rival’s name to a color and to a real name."
        ),
        (
            "Points",
            "You score a point for each half you get right. You also score a point each time a rival gets half of yours right, so an honest name pays."
        ),
        (
            "Two teams",
            "One player on each team names three colors, and the rest of that team matches them. The team scores a point for each half it gets right."
        ),
        (
            "Far away",
            "Two to five people can play on their own devices through Game Center. You take turns, and bots can fill the table."
        ),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TradeLabel(text: "Midnight Regiment", byline: "a dark blue, named after something military")
                    ForEach(steps, id: \.title) { step in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title).font(.headline).accessibilityAddTraits(.isHeader)
                            Text(step.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button("Play the Lesson Again") {
                        dismiss()
                        model.startLesson()
                    }
                    .buttonStyle(.secondary)
                    .accessibilityIdentifier("how.lesson")
                }
                .padding(20)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.board)
            .navigationTitle("How to Play")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("how.done")
                }
            }
        }
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @AppStorage("readOut") private var readOut = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Describe Colors in Words", isOn: $readOut)
                } footer: {
                    Text(
                        "Each color says how light it is, how bold it is, and its hue, such as “dark, soft blue.” VoiceOver always reads this."
                    )
                }
                Section("The Names") {
                    ForEach(model.catalogs, id: \.book.id) { catalog in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(catalog.book.title).font(.printed(.body))
                            Text(
                                [catalog.book.author, catalog.book.year.map { String($0) }].compactMap { $0 }.joined(
                                    separator: ", "))
                            Text("\(catalog.book.source). \(catalog.book.terms.notice)")
                                .font(.footnote).foregroundStyle(Palette.faded)
                        }
                    }
                }
            }
            .navigationTitle("Settings and Credits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
