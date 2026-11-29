import XCTest
@testable import MyBrainApp

@MainActor
final class PinningTests: XCTestCase {
    private func location() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MyBrainPinTests-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root.appendingPathComponent("Library.sqlite")
    }

    func testPinAndUnpinPersistWhileContentDatesAndRevisionArePreserved() async throws {
        let url = try location()
        let repo = try await NoteRepository.open(at: url)
        let original = try await repo.save(id: UUID(), title: "", content: "  Café 🧠\nhttps://example.com  ", expectedRevision: nil)
        let pinned = try await repo.setPinned(id: original.id, isPinned: true)
        var expected = original
        expected.isPinned = true
        XCTAssertEqual(pinned, expected)
        let repeated = try await repo.setPinned(id: original.id, isPinned: true)
        XCTAssertEqual(repeated, pinned)
        try await repo.close()

        let reopened = try await NoteRepository.open(at: url)
        let restored = try await reopened.notes(matching: "café")
        XCTAssertEqual(restored, [pinned])
        let unpinned = try await reopened.setPinned(id: original.id, isPinned: false)
        XCTAssertEqual(unpinned, original)
        try await reopened.close()
        let final = try await NoteRepository.open(at: url)
        let finalNotes = try await final.notes()
        XCTAssertEqual(finalNotes, [original])
        try await final.close()
    }

    func testFailedPinAndUnpinKeepCommittedStateAndCanRetry() async throws {
        let url = try location()
        let gate = PinFaultGate()
        let repo = try await NoteRepository.open(at: url, beforeCommit: { @Sendable in try gate.check() })
        let note = try await repo.save(id: UUID(), title: "Reference", content: "Original", expectedRevision: nil)
        gate.arm()
        do {
            _ = try await repo.setPinned(id: note.id, isPinned: true)
            XCTFail("Pin should fail")
        } catch {
            XCTAssertEqual(error as? NoteStoreError, .saveFailed)
        }
        let unchanged = try await repo.notes()
        XCTAssertEqual(unchanged, [note])
        let pinned = try await repo.setPinned(id: note.id, isPinned: true)
        gate.arm()
        do {
            _ = try await repo.setPinned(id: note.id, isPinned: false)
            XCTFail("Unpin should fail")
        } catch {
            XCTAssertEqual(error as? NoteStoreError, .saveFailed)
        }
        let stillPinned = try await repo.notes()
        XCTAssertEqual(stillPinned, [pinned])
        _ = try await repo.setPinned(id: note.id, isPinned: false)
        try await repo.close()
    }

    func testPinDoesNotInvalidateTextEditorAndMissingNoteCannotBeInserted() async throws {
        let repo = try await NoteRepository.open(at: location())
        let original = try await repo.save(id: UUID(), title: "Draft", content: "Original", expectedRevision: nil)
        _ = try await repo.setPinned(id: original.id, isPinned: true)
        let edited = try await repo.save(id: original.id, title: "Edited", content: "Edited text", expectedRevision: original.revision)
        XCTAssertTrue(edited.isPinned)
        XCTAssertEqual(edited.revision, 2)
        do {
            _ = try await repo.setPinned(id: UUID(), isPinned: true)
            XCTFail("Missing note should fail")
        } catch {
            XCTAssertEqual(error as? NoteStoreError, .missingNote)
        }
        let notes = try await repo.notes()
        XCTAssertEqual(notes, [edited])
        try await repo.close()
    }

    func testPinnedGroupsRespectDateDirectionAndAlreadyFilteredInput() {
        func note(_ title: String, time: Double, pinned: Bool) -> Note {
            Note(id: UUID(), title: title, content: title, capturedText: title, sourceURLs: [],
                 createdAt: Date(timeIntervalSince1970: time), updatedAt: Date(timeIntervalSince1970: time),
                 captureMethod: "text", sourcePlatform: "iOS", revision: 1, schemaVersion: 1,
                 capturePayloadDigest: nil, isPinned: pinned)
        }
        let a = note("Pinned older", time: 1, pinned: true)
        let b = note("Pinned newer", time: 2, pinned: true)
        let c = note("Regular older", time: 3, pinned: false)
        let d = note("Regular newer", time: 4, pinned: false)
        let input = [d, c, b, a]
        XCTAssertEqual(Note.orderedForLibrary(input, oldestFirst: false), [b, a, d, c])
        XCTAssertEqual(Note.orderedForLibrary(input, oldestFirst: true), [a, b, c, d])
        XCTAssertEqual(Note.orderedForLibrary([c, d], oldestFirst: false), [d, c])
        XCTAssertEqual(input, [d, c, b, a])
    }
}

private final class PinFaultGate: @unchecked Sendable {
    private let lock = NSLock()
    private var armed = false

    func arm() { lock.withLock { armed = true } }

    func check() throws {
        try lock.withLock {
            if armed {
                armed = false
                throw NoteStoreError.saveFailed
            }
        }
    }
}

@MainActor
final class InlineNoteDraftTests: XCTestCase {
    private func note(_ title: String = "Original", created: Double = 1, edited: Double = 2, pinned: Bool = false) -> Note {
        Note(id: UUID(), title: title, content: "Original body", capturedText: "Original body", sourceURLs: [],
             createdAt: Date(timeIntervalSince1970: created), updatedAt: Date(timeIntervalSince1970: edited),
             captureMethod: "text", sourcePlatform: "iOS", revision: 1, schemaVersion: 1,
             capturePayloadDigest: nil, isPinned: pinned)
    }

    func testFailedBackSaveKeepsDraftAndRetryPersistsAcrossReopen() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("Library.sqlite")
        let repo = try await NoteRepository.open(at: url)
        let original = try await repo.save(id: UUID(), title: "Original", content: "Original body", expectedRevision: nil)
        let draft = NoteDetailDraft(id: original.id, note: original)
        draft.title = "Edited title"
        draft.body = "Edited café 🧠 https://example.com"
        let failed = await draft.save { _, _, _, _ in throw NoteStoreError.saveFailed }
        XCTAssertFalse(failed)
        XCTAssertTrue(draft.hasChanges)
        XCTAssertNotNil(draft.error)
        draft.refresh(original)
        XCTAssertEqual(draft.title, "Edited title")
        let saved = await draft.save { id, title, body, revision in
            try await repo.save(id: id, title: title, content: body, expectedRevision: revision)
        }
        XCTAssertTrue(saved)
        XCTAssertFalse(draft.hasChanges)
        XCTAssertNil(draft.error)
        try await repo.close()
        let reopened = try await NoteRepository.open(at: url)
        let result = try await reopened.notes()
        XCTAssertEqual(result.first?.title, "Edited title")
        XCTAssertEqual(result.first?.content, draft.body)
        XCTAssertEqual(result.first?.capturedText, original.capturedText)
        try await reopened.close()
    }

    func testNoChangeDoesNotWriteAndChangesDuringSaveStayDirty() async {
        let original = note()
        let draft = NoteDetailDraft(id: original.id, note: original)
        let unchanged = await draft.save { _, _, _, _ in XCTFail("No write needed"); return original }
        XCTAssertTrue(unchanged)
        draft.title = "First edit"
        let success = await draft.save { _, title, _, _ in
            await Task.yield()
            draft.title = "Newer edit"
            var saved = original
            saved.title = title
            return saved
        }
        XCTAssertFalse(success)
        XCTAssertTrue(draft.hasChanges)
        XCTAssertEqual(draft.title, "Newer edit")
    }

    func testLatestEditedOrderingWithinPinnedGroups() {
        let a = note("Pinned edited recently", created: 1, edited: 9, pinned: true)
        let b = note("Pinned created recently", created: 5, edited: 5, pinned: true)
        let c = note("Regular edited recently", created: 2, edited: 10)
        let d = note("Regular created recently", created: 6, edited: 6)
        XCTAssertEqual(Note.orderedForLibrary([d,b,c,a], oldestFirst: false), [a,b,c,d])
    }

    func testInlineLinksPreserveUnicodeAndOnlyLinkWebAddresses() {
        let text = "Café 🧠 https://example.com/A%20B mailto:hello@example.com"
        let value = InlineNoteBody.formatted(text, font: .preferredFont(forTextStyle: .body), includeLinks: true)
        XCTAssertEqual(value.string, text)
        let web = (text as NSString).range(of: "https://example.com/A%20B")
        XCTAssertNotNil(value.attribute(.link, at: web.location, effectiveRange: nil))
        let mail = (text as NSString).range(of: "mailto:")
        XCTAssertNil(value.attribute(.link, at: mail.location, effectiveRange: nil))
        let editing = InlineNoteBody.formatted(text, font: .preferredFont(forTextStyle: .body), includeLinks: false)
        XCTAssertNil(editing.attribute(.link, at: web.location, effectiveRange: nil))
    }
}
