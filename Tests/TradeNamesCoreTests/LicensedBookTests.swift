import ColorBook
import Foundation
import Testing

@testable import TradeNamesCore

/// Exercises the licensed slot with a made-up owner. No real licensed name may appear here.
@Suite struct LicensedBookTests {
    static let notice = "ACME® is the property of Acme Colors."

    /// A pretend licensed book: the public-domain colors under invented terms.
    static func book(status: BookTerms.Status = .licensed, notice: String = notice, prefix: String? = "ACME")
        -> NameBook
    {
        let real = NameBook.ridgway1912
        return NameBook(
            id: "acme", title: "Acme", source: "Test",
            terms: BookTerms(status: status, notice: notice, namePrefix: prefix),
            entries: real.entries)
    }

    static func grant(bookID: String = "acme", lastDay: String? = "2030-12-31", short: Bool = true) -> LicenseGrant {
        LicenseGrant(
            owner: "Acme Colors", agreement: "Test 1", bookID: bookID, mark: "ACME", lastDay: lastDay,
            allowsShortNames: short)
    }

    static func folder(book: NameBook? = book(), grant: LicenseGrant? = grant(), words: Words? = .standard) throws
        -> URL
    {
        let folder = FileManager.default.temporaryDirectory.appending(path: "licensed-\(UInt64.random(in: 0 ... .max))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let book { try JSONEncoder().encode(book).write(to: folder.appending(path: "book.json")) }
        if let grant { try JSONEncoder().encode(grant).write(to: folder.appending(path: "grant.json")) }
        if let words { try JSONEncoder().encode(words).write(to: folder.appending(path: "words.json")) }
        return folder
    }

    func refusal(folder: URL?, isBuiltIn: Bool = true, today: String = "2027-01-01") -> LicensedBook.Refusal? {
        do throws(LicensedBook.Refusal) {
            _ = try LicensedBook.open(folder: folder, isBuiltIn: isBuiltIn, today: today)
            return nil
        } catch { return error }
    }

    @Test func theSlotIsShutUnlessEverythingAgrees() throws {
        #expect(try refusal(folder: Self.folder()) == nil)
        #expect(try refusal(folder: Self.folder(), isBuiltIn: false) == .off)
        #expect(refusal(folder: nil) == .missingFile("grant.json"))
        #expect(try refusal(folder: Self.folder(grant: nil)) == .missingFile("grant.json"))
        #expect(try refusal(folder: Self.folder(book: nil)) == .missingFile("book.json"))
        #expect(try refusal(folder: Self.folder(words: nil)) == .missingFile("words.json"))
        #expect(try refusal(folder: Self.folder(), today: "2030-12-31") == nil)
        #expect(try refusal(folder: Self.folder(), today: "2031-01-01") == .expired)
    }

    @Test func wrongMarkingIsRefused() throws {
        let wrong: [(NameBook, LicenseGrant)] = [
            (Self.book(status: .open), Self.grant()),
            (Self.book(prefix: nil), Self.grant()),
            (Self.book(prefix: "Acme"), Self.grant()),
            (Self.book(notice: "ACME is the property of Acme Colors."), Self.grant()),
            (Self.book(notice: "ACME® is a trademark."), Self.grant()),
            (Self.book(), Self.grant(bookID: "other")),
            (Self.book(), Self.grant(lastDay: "soon")),
        ]
        for (book, grant) in wrong {
            let refused = try refusal(folder: Self.folder(book: book, grant: grant))
            guard case .problems(let problems) = refused else {
                Issue.record("Accepted a wrongly marked book: \(book.terms), \(grant)")
                continue
            }
            #expect(problems.count == 1)
        }
    }

    @Test func everyNameCarriesTheMark() throws {
        for short in [true, false] {
            let open = try LicensedBook.open(
                folder: Self.folder(grant: Self.grant(short: short)), isBuiltIn: true, today: "2027-01-01")
            var game = try Game(setup: GameSetup(seats: people(3), rounds: 1, seed: 5), catalog: open.catalog)
            let view = SeatView(game: game, seat: 0, catalog: open.catalog)
            #expect(view.roots.allSatisfy { $0.root.hasPrefix("ACME ") })
            #expect(view.secrets.allSatisfy { $0.fullName.hasPrefix("ACME ") })
            // Without leave to shorten names, players match whole names.
            #expect((view.roots[view.secrets[0].root].root == view.secrets[0].fullName) == !short)
            for seat in 0..<3 {
                let rack = game.round.racks[seat]
                try game.apply(
                    .name(seat: seat, names: [TradeName(first: rack[0], second: rack[1])]), catalog: open.catalog)
            }
            for seat in 0..<3 { try game.apply(.guess(seat: seat, guesses: []), catalog: open.catalog) }
            #expect(game.paintCard(catalog: open.catalog).allSatisfy { $0.realName.hasPrefix("ACME ") })
        }
    }

    @Test func theShippedBookIsPublicDomain() {
        #expect(Catalog.ridgway.book.terms.status == .publicDomain)
        #expect(Catalog.ridgway.book.terms.namePrefix == nil)
        #expect(!Catalog.ridgway.showsFullNames)
    }
}
