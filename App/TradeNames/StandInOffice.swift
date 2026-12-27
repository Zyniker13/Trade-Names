#if DEBUG
    import Foundation
    import TradeNamesTable

    /// Stands in for Game Center in the UI tests. Everyone else in its matches is a bot that plays after a moment.
    @MainActor
    final class StandInOffice: PostOffice {
        let isOpen: Bool
        /// Called when the others have played, as Game Center tells the app of a turn.
        var didAnswer: @MainActor () -> Void = {}
        private var open: [PostedMatch] = []

        init(isOpen: Bool) { self.isOpen = isOpen }

        func friends() async -> [Friend] { [Friend(id: "alice", name: "Alice"), Friend(id: "bob", name: "Bob")] }

        func matches() async throws -> [PostedMatch] { open }

        func begin(with friends: [Friend], options: FarOptions) async throws -> PostedMatch {
            let names = ["Zoe"] + friends.map(\.name)
            let strangers = Array(repeating: String?.none, count: options.people - names.count)
            let match = PostedMatch(
                id: "match-\(open.count)", seat: 0, names: names + strangers, isPlayersTurn: true)
            open.append(match)
            return match
        }

        func pass(_ id: String, data: Data, to seats: [Int]) async throws {
            guard let index = open.firstIndex(where: { $0.id == id }) else { return }
            open[index].data = data
            open[index].isPlayersTurn = false
            Task {
                // Long enough for a slow simulator to show the screen that waits, and less than the tests wait.
                try? await Task.sleep(for: .seconds(12))
                try answer(id)
                didAnswer()
            }
        }

        private func answer(_ id: String) throws {
            guard let index = open.firstIndex(where: { $0.id == id }) else { return }
            var parcel = try FarParcel(data: open[index].data)
            var next = try FarGame(id: id, seat: 1, parcel: parcel, holdsTurn: false).expected
            while let seat = next, seat != 0 {
                var game = try FarGame(id: id, seat: seat, parcel: parcel, holdsTurn: true)
                game.playItself()
                parcel = game.parcel
                next = game.expected
            }
            open[index].data = try parcel.data()
            open[index].isPlayersTurn = next != nil
            open[index].isOver = next == nil
        }

        func finish(_ id: String, data: Data, winners: Set<Int>) async throws {
            guard let index = open.firstIndex(where: { $0.id == id }) else { return }
            open[index].data = data
            open[index].isPlayersTurn = false
            open[index].isOver = true
        }

        func leave(_ id: String) async throws { open.removeAll { $0.id == id } }
    }
#endif
