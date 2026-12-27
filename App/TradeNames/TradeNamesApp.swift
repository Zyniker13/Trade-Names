import SwiftUI
import TradeNamesTable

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
                .launchAgeCheck()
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
                HomeView().disabled(!model.hasFinishedLesson)
            }
        }
        .foregroundStyle(Palette.ink)
        .task {
            await LaunchAgeCheck.shared.waitUntilFinished()
            model.startLessonIfNeeded()
        }
        .task(id: model.hasFinishedLesson) {
            // Game Center may show something of its own, so it comes after the age check and the first lesson.
            await LaunchAgeCheck.shared.waitUntilFinished()
            if model.hasFinishedLesson { model.online.watch() }
        }
        .onChange(of: scenePhase) { _, phase in
            // The app switcher takes a picture of the screen, so nobody's secret may be on it.
            if phase != .active { model.session?.cover() }
            if phase == .active { Task { await model.online.post.refresh() } }
        }
    }
}
