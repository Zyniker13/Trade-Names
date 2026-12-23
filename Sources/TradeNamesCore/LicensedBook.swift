import ColorBook
import Foundation

/// Written permission to show another company's color names.
public struct LicenseGrant: Codable, Hashable, Sendable {
    /// Who gave permission.
    public let owner: String
    /// How the agreement is identified between the two parties.
    public let agreement: String
    /// The one book this permission covers.
    public let bookID: String
    /// The owner's mark, exactly as it must stand before every name.
    public let mark: String
    /// The last day the names may be shown, as `YYYY-MM-DD`, or nil when the permission has no end.
    public let lastDay: String?
    /// Whether the owner lets the game show a name without its color word.
    public let allowsShortNames: Bool

    public init(
        owner: String, agreement: String, bookID: String, mark: String, lastDay: String?, allowsShortNames: Bool
    ) {
        self.owner = owner
        self.agreement = agreement
        self.bookID = bookID
        self.mark = mark
        self.lastDay = lastDay
        self.allowsShortNames = allowsShortNames
    }
}

/// The place for a licensed name book, such as Pantone's, beside the public-domain one.
///
/// The slot is closed unless the app was built with it on and the permission, the book, and its words are all
/// there and agree. No part of a licensed book belongs in this repository; see `docs/LICENSED_BOOK.md`.
public struct LicensedBook: Sendable {
    public let catalog: Catalog
    public let grant: LicenseGrant

    public enum Refusal: Error, Equatable, Sendable {
        /// The app was not built with the slot on.
        case off
        case missingFile(String)
        case unreadable(String)
        /// The files do not agree with one another, or break one of the owner's marking rules.
        case problems([String])
        case expired
    }

    public static let files = (grant: "grant.json", book: "book.json", words: "words.json")

    /// Opens the slot. `today` is the player's date as `YYYY-MM-DD`.
    public static func open(folder: URL?, isBuiltIn: Bool, today: String) throws(Refusal) -> LicensedBook {
        guard isBuiltIn else { throw .off }
        guard let folder else { throw .missingFile(files.grant) }
        let grant = try read(LicenseGrant.self, files.grant, in: folder)
        let book = try read(NameBook.self, files.book, in: folder)
        let words = try read(Words.self, files.words, in: folder)
        if let lastDay = grant.lastDay, today > lastDay { throw .expired }
        let catalog = Catalog(book: book, words: words, showsFullNames: !grant.allowsShortNames)
        let problems = markingProblems(book: book, grant: grant) + catalog.problems()
        guard problems.isEmpty else { throw .problems(problems) }
        return LicensedBook(catalog: catalog, grant: grant)
    }

    /// Ways in which a book would show its owner's names wrongly.
    static func markingProblems(book: NameBook, grant: LicenseGrant) -> [String] {
        var found: [String] = []
        if grant.owner.isEmpty || grant.agreement.isEmpty {
            found.append("the grant does not name its owner and agreement")
        }
        if grant.bookID != book.id { found.append("the grant is for \(grant.bookID), not \(book.id)") }
        if book.terms.status != .licensed { found.append("the book does not say that it is licensed") }
        if grant.mark.isEmpty || book.terms.namePrefix != grant.mark {
            found.append("the book does not put the owner's mark before each name")
        }
        // The notice carries the registered-trademark sign, and every screen that shows a name shows the notice.
        if !book.terms.notice.contains(grant.mark + "®") || !book.terms.notice.contains(grant.owner) {
            found.append("the notice does not show the registered mark and its owner")
        }
        if let lastDay = grant.lastDay, lastDay.wholeMatch(of: /\d{4}-\d{2}-\d{2}/) == nil {
            found.append("the last day is not written as YYYY-MM-DD")
        }
        return found
    }

    private static func read<Value: Decodable>(_ type: Value.Type, _ name: String, in folder: URL) throws(Refusal)
        -> Value
    {
        guard let data = try? Data(contentsOf: folder.appending(path: name)) else { throw .missingFile(name) }
        guard let value = try? JSONDecoder().decode(type, from: data) else { throw .unreadable(name) }
        return value
    }
}
