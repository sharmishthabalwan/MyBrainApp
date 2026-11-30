import CoreData
import XCTest
@testable import MyBrainApp

/// Star, Recently deleted, Restore, Delete permanently and the V6→V7 upgrade.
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

    func testStarPersistsWithoutChangingTextDateOrRevision() async throws {
        let url = try root().appendingPathComponent("Library.sqlite")
        let repo = try await NoteRepository.open(at: url)
        let original = try await repo.save(id: UUID(), title: "Idea", content: "Review later", expectedRevision: nil)
        let starred = try await repo.setStarred(id: original.id, isStarred: true)
        XCTAssertTrue(starred.isStarred)
        XCTAssertEqual(starred.revision, original.revision)
        XCTAssertEqual(starred.updatedAt, original.updatedAt)
        XCTAssertEqual(starred.content, original.content)
        let repeated = try await repo.setStarred(id: original.id, isStarred: true)
        XCTAssertEqual(repeated, starred)
        try await repo.close()

        let reopened = try await NoteRepository.open(at: url)
        let afterRelaunch = try await reopened.notes()
        XCTAssertEqual(afterRelaunch, [starred])
        let unstarred = try await reopened.setStarred(id: original.id, isStarred: false)
        XCTAssertEqual(unstarred, original)
        try await reopened.close()
        let final = try await NoteRepository.open(at: url)
        let finalNotes = try await final.notes()
        XCTAssertEqual(finalNotes, [original])
        try await final.close()
    }

    func testDeleteMovesToRecentlyDeletedAndRestoreKeepsEverything() async throws {
        let url = try root().appendingPathComponent("Library.sqlite")
        let repo = try await NoteRepository.open(at: url)
        _ = try await repo.areaPersistence.load(legacy: nil)
        let kept = try await repo.save(id: UUID(), title: "Keep", content: "Stays in the library", expectedRevision: nil)
        var note = try await repo.save(id: UUID(), title: "Trip", content: "Pack the tent", expectedRevision: nil)
        note = try await repo.setPinned(id: note.id, isPinned: true)
        note = try await repo.setStarred(id: note.id, isStarred: true)
        _ = try await repo.areaPersistence.assign(noteID: note.id, areaIDs: ["initial-lavender", "initial-mint"])

        let deleted = try await repo.moveToRecentlyDeleted(id: note.id)
        XCTAssertNotNil(deleted.deletedAt)
        let live = try await repo.notes()
        XCTAssertEqual(live.map(\.id), [kept.id])
        let searched = try await repo.notes(matching: "tent")
        XCTAssertTrue(searched.isEmpty)
        try await repo.close()

        let reopened = try await NoteRepository.open(at: url)
        let bin = try await reopened.deletedNotes()
        XCTAssertEqual(bin, [deleted])
        let restored = try await reopened.restoreDeleted(id: note.id)
        XCTAssertNil(restored.deletedAt)
        XCTAssertTrue(restored.isPinned)
        XCTAssertTrue(restored.isStarred)
        XCTAssertEqual(restored.content, "Pack the tent")
        XCTAssertEqual(restored.revision, note.revision)
        let catalog = try await reopened.areaPersistence.load(legacy: nil)
        XCTAssertEqual(catalog.memberships[note.id], ["initial-lavender", "initial-mint"])
        try await reopened.close()

        let final = try await NoteRepository.open(at: url)
        let finalNotes = try await final.notes(matching: "tent")
        XCTAssertEqual(finalNotes, [restored])
        let emptyBin = try await final.deletedNotes()
        XCTAssertTrue(emptyBin.isEmpty)
        try await final.close()
    }

    func testDeleteNeverRemovesAudioAndPermanentDeleteNeedsRecentlyDeleted() async throws {
        let base = try root()
        let url = base.appendingPathComponent("Library.sqlite")
        let repo = try await NoteRepository.open(at: url)
        _ = try await repo.areaPersistence.load(legacy: nil)
        let voice = try await recording(repo, title: "Voice memo")
        let asset = try XCTUnwrap(voice.audio)
        _ = try await repo.areaPersistence.assign(noteID: voice.id, areaIDs: ["initial-lavender"])
        let attempt = try await repo.transcriptPersistence.begin(asset: asset, locale: "en-US", engine: "fixture", runtimeVersion: "1")
        try await repo.transcriptPersistence.markRunning(attempt)
        _ = try await repo.transcriptPersistence.finish(attempt, text: "synthetic transcript")
        let file = base.appendingPathComponent("Audio").appendingPathComponent(asset.relativePath)

        // A live note cannot be deleted permanently.
        do {
            try await repo.deletePermanently(id: voice.id)
            XCTFail("Permanent delete must need Recently deleted first")
        } catch {
            XCTAssertEqual(error as? NoteStoreError, .notInRecentlyDeleted)
        }
        _ = try await repo.moveToRecentlyDeleted(id: voice.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "Moving to Recently deleted keeps the original")
        let referenced = try await repo.referencedAudioIDs()
        XCTAssertEqual(referenced, [asset.id])
        try await repo.close()

        let reopened = try await NoteRepository.open(at: url)
        try await reopened.deletePermanently(id: voice.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        let remainingTranscripts = try await reopened.transcriptPersistence.transcripts(noteID: voice.id)
        XCTAssertTrue(remainingTranscripts.isEmpty)
        let catalog = try await reopened.areaPersistence.load(legacy: nil)
        XCTAssertNil(catalog.memberships[voice.id])
        let remaining = try await reopened.referencedAudioIDs()
        XCTAssertTrue(remaining.isEmpty)
        try await reopened.close()

        let final = try await NoteRepository.open(at: url)
        let live = try await final.notes()
        let bin = try await final.deletedNotes()
        XCTAssertTrue(live.isEmpty)
        XCTAssertTrue(bin.isEmpty)
        let recovery = try await final.audioVault.recover()
        XCTAssertTrue(recovery.drafts.isEmpty, "Recovery must not bring a permanently deleted recording back")
        try await final.close()
    }

    func testFailedStarAndDeleteKeepCommittedState() async throws {
        let url = try root().appendingPathComponent("Library.sqlite")
        let gate = ActionFaultGate()
        let repo = try await NoteRepository.open(at: url, beforeCommit: { @Sendable in try gate.check() })
        let note = try await repo.save(id: UUID(), title: "Fragile", content: "Text", expectedRevision: nil)
        gate.arm()
        do { _ = try await repo.setStarred(id: note.id, isStarred: true); XCTFail("Star should fail") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        gate.arm()
        do { _ = try await repo.moveToRecentlyDeleted(id: note.id); XCTFail("Delete should fail") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let unchanged = try await repo.notes()
        XCTAssertEqual(unchanged, [note])
        _ = try await repo.moveToRecentlyDeleted(id: note.id)
        gate.arm()
        do { try await repo.deletePermanently(id: note.id); XCTFail("Permanent delete should fail") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let bin = try await repo.deletedNotes()
        XCTAssertEqual(bin.map(\.id), [note.id])
        try await repo.close()
    }

    func testV6StoreUpgradesToV7WithoutChangingNotes() async throws {
        let base = try root()
        let url = base.appendingPathComponent("Library.sqlite")
        let compiled = try XCTUnwrap(Bundle(for: NoteRepository.self).url(forResource: "MyBrainModel", withExtension: "momd"))
        let v6 = try XCTUnwrap(NSManagedObjectModel(contentsOf: compiled.appendingPathComponent("MyBrainModelV6.mom")))
        XCTAssertNil(v6.entitiesByName["StoredNote"]?.attributesByName["starredAt"])
        let container = NSPersistentContainer(name: "V6Fixture", managedObjectModel: v6)
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            container.loadPersistentStores { _, error in if let error { c.resume(throwing: error) } else { c.resume() } }
        }
        let id = UUID(), date = Date(timeIntervalSince1970: 1_700_000_000)
        let context = container.newBackgroundContext()
        try await context.perform {
            let note = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: context)
            let fields: [String: Any] = ["id": id, "title": "Old", "content": "Café 🧠 https://example.com", "capturedText": "",
                "sourceURLsJSON": "[]", "createdAt": date, "updatedAt": date, "captureMethod": "text",
                "sourcePlatform": "iOS", "revision": Int64(4), "schemaVersion": Int64(1), "isPinned": true]
            for (key, value) in fields { note.setValue(value, forKey: key) }
            try context.save()
        }
        for store in container.persistentStoreCoordinator.persistentStores {
            try container.persistentStoreCoordinator.remove(store)
        }

        let repo = try await NoteRepository.open(at: url)
        let upgraded = try await repo.notes()
        let note = try XCTUnwrap(upgraded.first)
        XCTAssertEqual(upgraded.count, 1)
        XCTAssertEqual(note.id, id)
        XCTAssertEqual(note.title, "Old")
        XCTAssertEqual(note.content, "Café 🧠 https://example.com")
        XCTAssertEqual(note.updatedAt, date)
        XCTAssertEqual(note.revision, 4)
        XCTAssertTrue(note.isPinned)
        XCTAssertFalse(note.isStarred)
        XCTAssertNil(note.deletedAt)
        let starred = try await repo.setStarred(id: id, isStarred: true)
        XCTAssertTrue(starred.isStarred)
        try await repo.close()
    }

    func testBackupKeepsStarAndRecentlyDeletedAndReadsOlderBackups() async throws {
        let base = try root()
        let repo = try await NoteRepository.open(at: base.appendingPathComponent("Source/Library.sqlite"))
        _ = try await repo.areaPersistence.load(legacy: nil)
        let starred = try await repo.setStarred(id: try await repo.save(id: UUID(), title: "", content: "Starred", expectedRevision: nil).id, isStarred: true)
        let deleted = try await repo.moveToRecentlyDeleted(id: try await repo.save(id: UUID(), title: "", content: "Binned", expectedRevision: nil).id)
        let snapshot = try await repo.portablePersistence.snapshot(libraryID: UUID())
        try await repo.close()

        let encoded = try JSONEncoder().encode(snapshot)
        let decoded = try JSONDecoder().decode(PortableLibrary.self, from: encoded)
        let target = try await NoteRepository.open(at: base.appendingPathComponent("Restored/Library.sqlite"))
        try await target.portablePersistence.install(decoded)
        let live = try await target.notes()
        let bin = try await target.deletedNotes()
        XCTAssertEqual(live, [starred])
        XCTAssertEqual(bin, [deleted])
        try await target.close()

        // A note written before version 7 has neither key and decodes as live and unstarred.
        var plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(starred)) as! [String: Any]
        plain.removeValue(forKey: "starredAt")
        let old = try JSONDecoder().decode(Note.self, from: JSONSerialization.data(withJSONObject: plain))
        XCTAssertFalse(old.isStarred)
        XCTAssertNil(old.deletedAt)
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
