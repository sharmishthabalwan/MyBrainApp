import XCTest
@testable import MyBrainApp

@MainActor
final class NoteRepositoryTests: XCTestCase {
    private func makeURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("MyBrainRepositoryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("Library.sqlite")
    }

    private func open(_ url: URL, beforeCommit: (@Sendable () throws -> Void)? = nil) async throws -> NoteRepository {
        let repository = try await NoteRepository.open(at: url, beforeCommit: beforeCommit)
        addTeardownBlock { try await repository.close() }
        return repository
    }

    func testExactTextAndEditSurviveReopeningStore() async throws {
        let url = try makeURL()
        let repository = try await open(url)
        let text = "  A thought: café, नमस्ते, 🧠.\n\nKeep the whitespace.  \n"
        let id = UUID()
        let original = try await repository.save(id: id, title: "", content: text, expectedRevision: nil)
        XCTAssertEqual(original.id, id)
        XCTAssertEqual(original.content, text)
        XCTAssertEqual(original.capturedText, text)
        XCTAssertEqual(original.revision, 1)
        XCTAssertEqual(original.captureMethod, "text")
        let edited = try await repository.save(id: id, title: "An edited title", content: text + "Another thought.", expectedRevision: 1)
        XCTAssertEqual(edited.createdAt, original.createdAt)
        XCTAssertGreaterThanOrEqual(edited.updatedAt, original.updatedAt)
        XCTAssertEqual(edited.revision, 2)
        XCTAssertEqual(edited.capturedText, text)
        try await repository.close()
        let reopened = try await open(url)
        let notes = try await reopened.notes()
        XCTAssertEqual(notes, [edited])
    }

    func testDuplicateCreateRetryDoesNotDuplicateOrOverwrite() async throws {
        let repository = try await open(makeURL())
        let id = UUID()
        let first = try await repository.save(id: id, title: "One", content: "Original", expectedRevision: nil)
        let retried = try await repository.save(id: id, title: "One", content: "Original", expectedRevision: nil)
        XCTAssertEqual(first, retried)
        do {
            _ = try await repository.save(id: id, title: "One", content: "Different", expectedRevision: nil)
            XCTFail("A conflicting create must not overwrite content")
        } catch { XCTAssertEqual(error as? NoteStoreError, .conflict) }
        let notes = try await repository.notes()
        XCTAssertEqual(notes, [first])
    }

    func testStaleEditIsRejectedWithoutChangingCommittedNote() async throws {
        let repository = try await open(makeURL())
        let id = UUID()
        _ = try await repository.save(id: id, title: "", content: "First", expectedRevision: nil)
        let latest = try await repository.save(id: id, title: "", content: "Latest", expectedRevision: 1)
        do {
            _ = try await repository.save(id: id, title: "", content: "Stale draft", expectedRevision: 1)
            XCTFail("A stale revision must not silently replace a newer edit")
        } catch { XCTAssertEqual(error as? NoteStoreError, .conflict) }
        let notes = try await repository.notes()
        XCTAssertEqual(notes, [latest])
    }

    func testFailedCreateRollsBackAndCanRetryWithSameID() async throws {
        let url = try makeURL()
        let fault = CommitFault()
        fault.arm()
        let repository = try await open(url, beforeCommit: { try fault.check() })
        let id = UUID()
        do {
            _ = try await repository.save(id: id, title: "Draft", content: "Keep this", expectedRevision: nil)
            XCTFail("Injected failure should reject the save")
        } catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let afterFailure = try await repository.notes()
        XCTAssertTrue(afterFailure.isEmpty)
        let saved = try await repository.save(id: id, title: "Draft", content: "Keep this", expectedRevision: nil)
        let reopened = try await open(url)
        let durable = try await reopened.notes()
        XCTAssertEqual(durable, [saved])
        XCTAssertEqual(saved.revision, 1)
    }

    func testFailedEditPreservesPreviousContentAndRevision() async throws {
        let url = try makeURL()
        let fault = CommitFault()
        let repository = try await open(url, beforeCommit: { try fault.check() })
        let id = UUID()
        let original = try await repository.save(id: id, title: "", content: "Before", expectedRevision: nil)
        fault.arm()
        do {
            _ = try await repository.save(id: id, title: "", content: "After", expectedRevision: 1)
            XCTFail("Injected edit failure should reject the save")
        } catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let reopened = try await open(url)
        let unchanged = try await reopened.notes()
        XCTAssertEqual(unchanged, [original])
        let saved = try await repository.save(id: id, title: "", content: "After", expectedRevision: 1)
        XCTAssertEqual(saved.revision, 2)
        XCTAssertEqual(saved.capturedText, "Before")
    }

    func testEmptyContentAndMissingEditDoNotInsertNotes() async throws {
        let repository = try await open(makeURL())
        do {
            _ = try await repository.save(id: UUID(), title: "Title alone", content: " \n\t", expectedRevision: nil)
            XCTFail("Whitespace is not note content")
        } catch { XCTAssertEqual(error as? NoteStoreError, .emptyContent) }
        do {
            _ = try await repository.save(id: UUID(), title: "", content: "Missing edit", expectedRevision: 1)
            XCTFail("A missing note must not be recreated as an edit")
        } catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        let notes = try await repository.notes()
        XCTAssertTrue(notes.isEmpty)
    }

    func testUnreadableStoreIsNotReplacedWithEmptyLibrary() async throws {
        let url = try makeURL()
        let originalBytes = Data("Synthetic invalid SQLite fixture — preserve me".utf8)
        try originalBytes.write(to: url)
        do {
            _ = try await open(url)
            XCTFail("An invalid store should surface an error")
        } catch { XCTAssertEqual(error as? NoteStoreError, .storeUnavailable) }
        XCTAssertEqual(try Data(contentsOf: url), originalBytes)
    }
}

private final class CommitFault: @unchecked Sendable {
    private let lock = NSLock()
    private var failNext = false

    func arm() {
        lock.lock()
        defer { lock.unlock() }
        failNext = true
    }

    func check() throws {
        lock.lock()
        defer { lock.unlock() }
        if failNext {
            failNext = false
            throw NoteStoreError.saveFailed
        }
    }
}
