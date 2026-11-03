import SwiftUI
import XCTest
@testable import MyBrainApp

final class NotePresentationTests: XCTestCase {
    func testWebLinksAreStyledWithoutChangingLiteralText() throws {
        let source = "  **Keep literal Markdown**, café 🧠\nhttps://example.com/A%20B?x=1&y=%2F#Case\nand http://example.org/Other.  "
        let formatted = NoteLinkFormatter.format(source)
        XCTAssertEqual(Array(String(formatted.characters).utf8), Array(source.utf8))
        let linked = formatted.runs.filter { $0.link != nil }
        XCTAssertEqual(linked.compactMap { $0.link?.absoluteString }, [
            "https://example.com/A%20B?x=1&y=%2F#Case", "http://example.org/Other"
        ])
        for run in linked {
            XCTAssertEqual(run.foregroundColor, Color.indigo)
            XCTAssertEqual(run.underlineStyle, .single)
        }
    }

    func testNonWebSchemesAndPlainTextAreNotTurnedIntoWebLinks() {
        let source = "Email: person@example.com\nfile:///private/example.txt\nNothing else to open."
        let formatted = NoteLinkFormatter.format(source)
        XCTAssertEqual(String(formatted.characters), source)
        XCTAssertTrue(formatted.runs.allSatisfy { $0.link == nil })
    }

    func testOptionalTitleUsesBodyForDisplayWithoutGeneratingSavedTitle() {
        let body = "Body first.\nSecond line with https://example.com"
        func note(title: String) -> Note {
            Note(id: UUID(), title: title, content: body, capturedText: body, sourceURLs: [], createdAt: .now,
                 updatedAt: .now, captureMethod: "text", sourcePlatform: "iOS", revision: 1,
                 schemaVersion: 1, capturePayloadDigest: nil)
        }
        let untitled = note(title: "")
        XCTAssertFalse(untitled.hasTitle)
        XCTAssertEqual(untitled.displayTitle, body)
        XCTAssertEqual(untitled.title, "")
        XCTAssertFalse(note(title: " \n ").hasTitle)
        let titled = note(title: "A chosen title")
        XCTAssertTrue(titled.hasTitle)
        XCTAssertEqual(titled.displayTitle, "A chosen title")
        XCTAssertEqual(titled.content, body)
    }
}
