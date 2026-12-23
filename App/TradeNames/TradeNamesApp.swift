import SwiftUI

@main
struct TradeNamesApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                // The surroundings change how a color looks, so every player sees the same neutral board.
                .preferredColorScheme(.light)
                .tint(Palette.ink)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Palette.board.ignoresSafeArea()
            if let session = model.session {
                TableView(session: session)
            } else {
                HomeView()
            }
        }
        .foregroundStyle(Palette.ink)
        .onChange(of: scenePhase) { _, phase in
            // The app switcher takes a picture of the screen, so nobody's secret may be on it.
            if phase != .active { model.session?.cover() }
        }
    }
}
