import Foundation

/// Literal, case/diacritic-insensitive AND matching across current title/body.
struct NoteSearchQuery: Sendable {
    let terms: [String]

    init(_ source: String) throws {
        guard source.count <= 256 else { throw NoteSearchError.queryTooLong }
        let words = source.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count <= 32 else { throw NoteSearchError.queryTooLong }
        terms = words
    }
}

enum NoteSearchError: LocalizedError {
    case queryTooLong, unavailable

    var errorDescription: String? {
        switch self {
        case .queryTooLong: "Use up to 256 characters and 32 words to search."
        case .unavailable: "Search could not be completed. Your notes are still saved. Try again."
        }
    }
}
