import ColorBook
import Foundation
import Observation
import TradeNamesCore
import TradeNamesTable

/// The game on the table, the name books on hand, and saving between launches.
@MainActor @Observable
final class AppModel {
    /// The books this copy of the game may use. The first is always the public-domain one.
    let catalogs: [Catalog]
    private(set) var session: TableSession?
    private(set) var hasSavedGame = false
    /// Whether the player has been through the first game that explains itself. Until then, nothing else is offered.
    private(set) var hasFinishedLesson: Bool
    let online: Online
    private let launch = LaunchOptions()

    init() {
        catalogs = [.ridgway] + Self.licensedCatalogs()
        if launch.isUITest {
            try? FileManager.default.removeItem(at: Self.saveFile)
            UserDefaults.standard.set(!launch.isNewPlayer, forKey: Self.lessonKey)
        }
        hasFinishedLesson = UserDefaults.standard.bool(forKey: Self.lessonKey)
        online = Online(launch: launch)
        hasSavedGame = FileManager.default.fileExists(atPath: Self.saveFile.path)
        online.post.didReceive = { [weak self] game in
            guard let self else { return }
            session?.receive(game, names: online.post.names(in: game.id))
        }
        online.didChoose = { [weak self] id in
            // A notice never takes the player away from a turn that is half finished.
            guard let self, session == nil || session?.isWaiting == true else { return }
            openFar(id)
        }
    }

    // MARK: - The lesson

    private static let lessonKey = "finishedLesson"

    func startLesson() { session = TableSession(lesson: Lesson()) }

    /// Teaches a new player their first game.
    func startLessonIfNeeded() {
        if !hasFinishedLesson, session == nil { startLesson() }
    }

    func finishLesson() {
        UserDefaults.standard.set(true, forKey: Self.lessonKey)
        hasFinishedLesson = true
        session = nil
    }

    // MARK: - Far away

    /// Sits down at a far game, if there is something of it to show.
    func openFar(_ id: String) {
        guard hasFinishedLesson, let game = online.post.games[id], online.post.row(id)?.canOpen == true else { return }
        let table = TableSession(far: game, names: online.post.names(in: id))
        table.didPlayFar = { [online] in online.post.keep($0) }
        session = table
    }

    // MARK: - One device

    func start(mode: GameMode, seats: [SeatSetup], rounds: Int, bookID: String) {
        let setup = GameSetup(mode: mode, seats: seats, rounds: rounds, seed: launch.seed ?? .random(in: .min ... .max))
        let catalog = catalogs.first { $0.book.id == bookID } ?? .ridgway
        session = try? TableSession(setup: setup, catalog: catalog)
        save()
    }

    func resume() {
        guard let data = try? Data(contentsOf: Self.saveFile) else { return clearSave() }
        session = catalogs.lazy.compactMap { TableSession(saved: data, catalog: $0) }.first
        if session == nil { clearSave() }
    }

    /// Writes the game down. Call it after every turn.
    func save() {
        guard let session, session.lesson == nil, session.far == nil, let data = try? session.save() else { return }
        try? FileManager.default.createDirectory(
            at: Self.saveFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        hasSavedGame = (try? data.write(to: Self.saveFile, options: .atomic)) != nil
    }

    /// Leaves the table. The game can be resumed unless it is over.
    func leaveTable() {
        if let session, session.lesson == nil, session.far == nil, session.game.phase == .finished {
            clearSave()
        } else {
            save()
        }
        session = nil
    }

    private func clearSave() {
        try? FileManager.default.removeItem(at: Self.saveFile)
        hasSavedGame = false
    }

    private static let saveFile = URL.applicationSupportDirectory.appending(path: "table.json")

    /// A licensed book, if this copy was built with one and the permission is in order.
    private static func licensedCatalogs() -> [Catalog] {
        #if LICENSED_BOOK
            let isBuiltIn = true
        #else
            let isBuiltIn = false
        #endif
        let folder = Bundle.main.url(forResource: "LicensedBook", withExtension: nil)
        let today = Date.now.formatted(.iso8601.year().month().day())
        let licensed = try? LicensedBook.open(folder: folder, isBuiltIn: isBuiltIn, today: today)
        return licensed.map { [$0.catalog] } ?? []
    }
}

/// Settings that the UI tests pass when they launch the app.
struct LaunchOptions {
    let isUITest = ProcessInfo.processInfo.arguments.contains("--ui-test")
    /// Begins with the lesson, as the first launch does.
    let isNewPlayer = ProcessInfo.processInfo.arguments.contains("--new-player")
    /// Uses a stand-in for Game Center, whose players answer by themselves.
    let isFar = ProcessInfo.processInfo.arguments.contains("--far")
    let seed = UserDefaults.standard.string(forKey: "seed").flatMap(UInt64.init)
}
