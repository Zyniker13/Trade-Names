import Foundation
import Testing
import TradeNamesCore

@testable import TradeNamesTable

@MainActor @Suite struct TableSessionTests {
    func session(people: Int, bots: Int = 0, mode: GameMode = .party, rounds: Int = 1, seed: UInt64 = 3) throws
        -> TableSession
    {
        let seats =
            (0..<people).map { SeatSetup(name: "Player \($0 + 1)") }
            + (0..<bots).map { SeatSetup(name: "Bot \($0 + 1)", controller: .bot(.clerk)) }
        return try TableSession(setup: GameSetup(mode: mode, seats: seats, rounds: rounds, seed: seed))
    }

    func nameTurn(_ session: TableSession) throws {
        let rack = try #require(session.view).rack
        for word in rack.prefix(session.draftNames.count * 2) { session.tap(tile: word.id) }
        #expect(session.canSubmitNames)
        try session.submitNames()
    }

    @Test func onePersonNeverHandsTheDeviceOver() throws {
        let session = try session(people: 1, bots: 3, rounds: 2)
        for round in 0..<2 {
            #expect(session.stage == .naming(seat: 0))
            try nameTurn(session)
            #expect(session.stage == .guessing(seat: 0))
            #expect(session.view?.labels.count == 3)
            try session.submitGuesses()
            #expect(session.stage == .reveal(round: round))
            try session.nextRound()
            #expect(session.stage == (round == 0 ? .naming(seat: 0) : .paintCard))
        }
    }

    /// A screen can draw a turn's slots once more after the turn is handed in.
    @Test func slotsReadEmptyAfterTheTurn() throws {
        let session = try session(people: 1, bots: 3, rounds: 1)
        let slot = TableSession.Slot(name: 0, word: 1)
        #expect(session.tile(in: slot) == nil)
        try nameTurn(session)
        #expect(session.tile(in: slot) == nil)
    }

    @Test func aPartyPassesTheDeviceRound() throws {
        let session = try session(people: 3)
        for seat in 0..<3 {
            #expect(session.stage == .handOff(seat: seat))
            #expect(session.view == nil)
            session.takeDevice()
            try nameTurn(session)
        }
        for seat in 0..<3 {
            #expect(session.stage == .handOff(seat: seat))
            session.takeDevice()
            try session.submitGuesses()
        }
        #expect(session.stage == .reveal(round: 0))
    }

    @Test func aTeamsReadersAlwaysTakeTheDevice() throws {
        let session = try session(people: 2, mode: .teams)
        for seat in 0..<2 {
            session.takeDevice()
            #expect(session.activeSeat == seat && session.draftNames.count == 3)
            try nameTurn(session)
        }
        #expect(session.stage == .handOff(seat: 0))
        session.takeDevice()
        #expect(session.view?.secrets.isEmpty == true && session.draftGuesses.count == 3)
        try session.submitGuesses()
        #expect(session.stage == .handOff(seat: 1))
    }

    @Test func coveringTheScreenKeepsTheDraft() throws {
        let session = try session(people: 3)
        session.takeDevice()
        let word = try #require(session.view).rack[0].id
        session.tap(tile: word)
        session.cover()
        #expect(session.stage == .handOff(seat: 0) && session.view == nil)
        session.takeDevice()
        #expect(session.draftNames[0].first == word)
    }

    @Test func wordsGoInAndComeOut() throws {
        let session = try session(people: 1, bots: 2)
        let rack = try #require(session.view).rack.map(\.id)
        session.tap(tile: rack[0])
        #expect(session.activeSlot == TableSession.Slot(name: 0, word: 1))
        session.tap(tile: rack[1])
        #expect(session.canSubmitNames)
        session.swapWords(of: 0)
        #expect(session.draftNames[0].first == rack[1])
        session.tap(tile: rack[1])
        #expect(session.draftNames[0].first == nil && !session.canSubmitNames)
        session.tap(tile: rack[2])
        #expect(session.draftNames[0] == TableSession.DraftName(first: rack[2], second: rack[0]))
        session.select(slot: TableSession.Slot(name: 0, word: 1))
        session.tap(tile: rack[3])
        #expect(session.draftNames[0].second == rack[3] && session.slot(of: rack[0]) == nil)
    }

    @Test func aMatchMovesInsteadOfRepeating() throws {
        let session = try session(people: 1, bots: 3)
        try nameTurn(session)
        let view = try #require(session.view)
        let labels = view.labels.map(\.id)
        let free = (0..<9).filter { color in !view.secrets.contains { $0.color == color } }
        #expect(session.selectedLabel == labels[0] && session.blankHalves == 6)
        session.choose(color: free[0])
        session.select(label: labels[1])
        session.choose(color: free[0])
        #expect(session.draftGuesses[labels[0]]?.color == nil)
        #expect(session.label(withColor: free[0]) == labels[1])
        session.choose(color: free[0])
        #expect(session.label(withColor: free[0]) == nil)
        session.choose(color: view.secrets[0].color)
        session.choose(root: view.secrets[0].root)
        #expect(session.blankHalves == 6)
    }

    @Test func aSavedTableReopensCovered() throws {
        let first = try session(people: 3, bots: 1)
        first.takeDevice()
        try nameTurn(first)
        let second = try #require(TableSession(saved: first.save()))
        #expect(second.game == first.game)
        #expect(second.stage == .handOff(seat: 1))
        #expect(TableSession(saved: Data("{}".utf8)) == nil)
    }
}
