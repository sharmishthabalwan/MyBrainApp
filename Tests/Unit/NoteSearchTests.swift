import XCTest
@testable import MyBrainApp

@MainActor
final class NoteSearchTests: XCTestCase {
    private func makeRepository() async throws -> NoteRepository {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MyBrainSearchTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        let repository = try await NoteRepository.open(at: directory.appendingPathComponent("Library.sqlite"))
        addTeardownBlock { try await repository.close() }
        return repository
    }

    func testTitleBodyCaseAccentsAndWordsAcrossFields() async throws {
        let repo = try await makeRepository()
        let cafe = try await repo.save(id: UUID(), title: "Café planning", content: "Discuss astronomy and stars.", expectedRevision: nil)
        let garden = try await repo.save(id: UUID(), title: "Weekend", content: "Visit a cafe garden.", expectedRevision: nil)
        let hindi = try await repo.save(id: UUID(), title: "", content: "नमस्ते — an ordinary thought 🧠", expectedRevision: nil)
        let accent = try await repo.notes(matching: "CAFE")
        XCTAssertEqual(Set(accent.map(\.id)), Set([cafe.id, garden.id]))
        let both = try await repo.notes(matching: "  ASTRONOMY\n cafe  ")
        XCTAssertEqual(both.map(\.id), [cafe.id])
        let native = try await repo.notes(matching: "नमस्ते")
        XCTAssertEqual(native.map(\.id), [hindi.id])
        let emoji = try await repo.notes(matching: "🧠")
        XCTAssertEqual(emoji.map(\.id), [hindi.id])
        let none = try await repo.notes(matching: "not-found-anywhere")
        XCTAssertTrue(none.isEmpty)
    }

    func testLiteralPunctuationAndURLCharactersAreNotSearchOperators() async throws {
        let repo = try await makeRepository()
        let text = "Literal * [brackets] 100% O'Reilly https://example.com/A%20B?x=1&y=2#Case"
        let note = try await repo.save(id: UUID(), title: "", content: text, expectedRevision: nil)
        _ = try await repo.save(id: UUID(), title: "Other", content: "Ordinary unrelated text", expectedRevision: nil)
        for query in ["*", "[brackets]", "100%", "O'Reilly", "A%20B?x=1&y=2#Case"] {
            let result = try await repo.notes(matching: query)
            XCTAssertEqual(result.map(\.id), [note.id], query)
        }
    }

    func testEditsSearchCurrentContentRatherThanOriginalCapture() async throws {
        let repo = try await makeRepository()
        let id = UUID()
        _ = try await repo.save(id: id, title: "Oldtitle", content: "Oldtopic original", expectedRevision: nil)
        let changed = try await repo.save(id: id, title: "Newtitle", content: "Newtopic edited", expectedRevision: 1)
        let old = try await repo.notes(matching: "oldtopic")
        XCTAssertTrue(old.isEmpty)
        let removedTitle = try await repo.notes(matching: "oldtitle")
        XCTAssertTrue(removedTitle.isEmpty)
        let current = try await repo.notes(matching: "newtitle newtopic")
        XCTAssertEqual(current, [changed])
        XCTAssertEqual(changed.capturedText, "Oldtopic original")
    }

    func testImportedCapturesAreSearchableAndOrderingIsPreserved() async throws {
        let repo = try await makeRepository()
        _ = try await repo.save(id: UUID(), title: "Shared topic", content: "Typed note", expectedRevision: nil)
        let capture = try CaptureEnvelope(payload: CapturePayload(sourceText: "Shared topic from another app", sourceURLs: ["https://example.com/Source"]))
        _ = try await repo.importCapture(capture)
        let all = try await repo.notes()
        let result = try await repo.notes(matching: "shared topic")
        XCTAssertEqual(result.map(\.id), all.map(\.id))
        let empty = try await repo.notes(matching: " \n\t ")
        XCTAssertEqual(empty, all)
    }

    func testOversizeSearchCannotModifyOrEraseNotes() async throws {
        let repo = try await makeRepository()
        let saved = try await repo.save(id: UUID(), title: "Keep", content: "Saved content", expectedRevision: nil)
        for query in [String(repeating: "x", count: 257), Array(repeating: "word", count: 33).joined(separator: " ")] {
            do { _ = try await repo.notes(matching: query); XCTFail("Oversize query must be rejected") }
            catch { XCTAssertTrue(error is NoteSearchError) }
        }
        let all = try await repo.notes()
        XCTAssertEqual(all, [saved])
    }

    func testPreviewAndAccessibleSummaryAreBoundedWithoutChangingContent() {
        let body = String(repeating: "Long body 🧠 ", count: 200)
        let note = Note(id: UUID(), title: "", content: body, capturedText: body, sourceURLs: [], createdAt: .now,
                        updatedAt: .now, captureMethod: "text", sourcePlatform: "iOS", revision: 1,
                        schemaVersion: 1, capturePayloadDigest: nil)
        XCTAssertEqual(note.previewText, String(body.prefix(280)) + "…")
        XCTAssertEqual(note.accessibilitySummary, note.previewText)
        XCTAssertEqual(note.content, body)
    }
}
