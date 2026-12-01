import CoreData
import CryptoKit
import XCTest
@testable import MyBrainApp

/// Delete (to Recently deleted) and Restore, built on the version 7 deletion marker.
/// Deleting is recoverable: nothing in the note is removed and nothing is purged.
@MainActor
final class NoteActionsTests: XCTestCase {
    private func root() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("JotNoteActions-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func recording(_ repo: NoteRepository, title: String) async throws -> Note {
        let draft = try await repo.audioVault.begin()
        try AudioStorageTests.fixture(at: await repo.audioVault.recordingURL(draft))
        let finished = try await repo.audioVault.finish(draft)
        let published = try await repo.audioVault.publish(finished, title: title)
        let asset = try XCTUnwrap(published.asset)
        let note = try await repo.saveRecording(asset, title: title)
        try await repo.audioVault.acknowledge(published)
        return note
    }

    private func sha256(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    /// A voice note with title, body, transcript, two Areas, pin and a photo.
    private func fullNote(_ repo: NoteRepository) async throws -> (note: Note, audioURL: URL, audioHash: String) {
        _ = try await repo.areaPersistence.load(legacy: nil)
        var note = try await recording(repo, title: "Trip")
        let asset = try XCTUnwrap(note.audio)
        note = try await repo.save(id: note.id, title: "Trip", content: "Pack the tent", expectedRevision: note.revision)
        note = try await repo.setPinned(id: note.id, isPinned: true)
        note = try await repo.addMedia(try ModelV7Tests.mediaFile(repo.mediaVault, noteID: note.id))
        _ = try await repo.areaPersistence.assign(noteID: note.id, areaIDs: ["initial-lavender", "initial-mint"])
        let attempt = try await repo.transcriptPersistence.begin(asset: asset, locale: "en-US", engine: "fixture", runtimeVersion: "1")
        try await repo.transcriptPersistence.markRunning(attempt)
        _ = try await repo.transcriptPersistence.finish(attempt, text: "synthetic campfire transcript")
        let audioURL = try await repo.audioVault.verifiedURL(asset)
        return (note, audioURL, try sha256(audioURL))
    }

    func testDeleteHidesNoteKeepsEverythingAndRestoreIsExactAcrossRelaunch() async throws {
        let url = try root().appendingPathComponent("Library.sqlite")
        let repo = try await NoteRepository.open(at: url)
        let kept = try await repo.save(id: UUID(), title: "Keep", content: "Stays in the library", expectedRevision: nil)
        let (original, audioURL, audioHash) = try await fullNote(repo)
        let asset = try XCTUnwrap(original.audio)

        let deleted = try await repo.delete(noteID: original.id)
        XCTAssertNotNil(deleted.deletedAt)
        let repeated = try await repo.delete(noteID: original.id)
        XCTAssertEqual(repeated, deleted, "Deleting twice changes nothing")
        // Hidden from the library, text search, transcript search and Areas.
        let live = try await repo.notes()
        XCTAssertEqual(live.map(\.id), [kept.id])
        let byText = try await repo.notes(matching: "tent")
        XCTAssertTrue(byText.isEmpty)
        let byTranscript = try await repo.notes(matching: "campfire")
        XCTAssertTrue(byTranscript.isEmpty)
        let hiddenCatalog = try await repo.areaPersistence.load(legacy: nil)
        XCTAssertNil(hiddenCatalog.memberships[original.id])
        // Nothing is removed from disk.
        XCTAssertEqual(try sha256(audioURL), audioHash)
        try await repo.close()

        let reopened = try await NoteRepository.open(at: url)
        let bin = try await reopened.recentlyDeletedNotes()
        XCTAssertEqual(bin, [deleted])
        // A deleted note's audio is not stray, and it refuses changes and new transcriptions.
        let referenced = try await reopened.referencedAudioIDs()
        XCTAssertTrue(referenced.contains(asset.id))
        let stray = try await reopened.audioVault.hasUnreferencedFiles(knownIDs: referenced)
        XCTAssertFalse(stray)
        do { _ = try await reopened.save(id: original.id, title: "x", content: "y", expectedRevision: deleted.revision); XCTFail("Edited a deleted note") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        do { _ = try await reopened.transcriptPersistence.begin(asset: asset, locale: "en-GB", engine: "fixture", runtimeVersion: "1"); XCTFail("Transcribed a deleted note") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }

        let restored = try await reopened.restore(noteID: original.id)
        XCTAssertEqual(restored, original, "Restore puts back every field exactly")
        try await reopened.close()

        let final = try await NoteRepository.open(at: url)
        let finalNotes = try await final.notes(matching: "campfire")
        XCTAssertEqual(finalNotes, [original])
        let finalCatalog = try await final.areaPersistence.load(legacy: nil)
        XCTAssertEqual(finalCatalog.memberships[original.id], ["initial-lavender", "initial-mint"])
        let transcripts = try await final.transcriptPersistence.transcripts(noteID: original.id)
        XCTAssertEqual(transcripts.map(\.text), ["synthetic campfire transcript"])
        let media = try await final.media(noteID: original.id)
        XCTAssertEqual(media, original.media)
        let finalAudio = try await final.audioVault.verifiedURL(asset)
        XCTAssertEqual(try sha256(finalAudio), audioHash)
        let emptyBin = try await final.recentlyDeletedNotes()
        XCTAssertTrue(emptyBin.isEmpty)
        try await final.close()
    }

    func testFailedDeleteAndRestoreKeepCommittedState() async throws {
        let url = try root().appendingPathComponent("Library.sqlite")
        let gate = ActionFaultGate()
        let repo = try await NoteRepository.open(at: url, beforeCommit: { @Sendable in try gate.check() })
        let note = try await repo.save(id: UUID(), title: "Fragile", content: "Text", expectedRevision: nil)
        gate.arm()
        do { _ = try await repo.delete(noteID: note.id); XCTFail("Delete should fail") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let unchanged = try await repo.notes()
        XCTAssertEqual(unchanged, [note])
        let deleted = try await repo.delete(noteID: note.id)
        gate.arm()
        do { _ = try await repo.restore(noteID: note.id); XCTFail("Restore should fail") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let bin = try await repo.recentlyDeletedNotes()
        XCTAssertEqual(bin, [deleted])
        do { _ = try await repo.delete(noteID: UUID()); XCTFail("Deleted a missing note") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        try await repo.close()
    }

    func testBackupExportThenRestoreKeepsDeletedNoteRestorable() async throws {
        let base = try root()
        let libraryID = UUID()
        let repo = try await NoteRepository.open(at: base.appendingPathComponent("Source/Library.sqlite"))
        let live = try await repo.save(id: UUID(), title: "", content: "Live note", expectedRevision: nil)
        let (original, _, audioHash) = try await fullNote(repo)
        let deleted = try await repo.delete(noteID: original.id)
        let backup = base.appendingPathComponent("Backup")
        let exported = try await LocalBackup.export(repo, libraryID: libraryID, to: backup)
        try await repo.close()
        XCTAssertEqual(exported.notes.first { $0.id == original.id }?.deletedAt, deleted.deletedAt)

        let destination = base.appendingPathComponent("Restored")
        _ = try await LocalBackup.restore(from: backup, to: destination)
        let target = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
        let visible = try await target.notes()
        XCTAssertEqual(visible, [live])
        let bin = try await target.recentlyDeletedNotes()
        XCTAssertEqual(bin, [deleted])
        let restored = try await target.restore(noteID: original.id)
        XCTAssertEqual(restored, original)
        let asset = try XCTUnwrap(restored.audio)
        let restoredAudio = try await target.audioVault.verifiedURL(asset)
        XCTAssertEqual(try sha256(restoredAudio), audioHash)
        let catalog = try await target.areaPersistence.load(legacy: nil)
        XCTAssertEqual(catalog.memberships[original.id], ["initial-lavender", "initial-mint"])
        try await target.close()
    }
}

private final class ActionFaultGate: @unchecked Sendable {
    private let lock = NSLock()
    private var armed = false
    func arm() { lock.withLock { armed = true } }
    func check() throws {
        try lock.withLock {
            if armed { armed = false; throw NoteStoreError.saveFailed }
        }
    }
}
