import CoreData
import CryptoKit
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

/// Model version 7: migration from a version 6 store, text-edit ordering, several recordings,
/// media records and the deletion marker. Every fixture here is synthetic.
@MainActor
final class ModelV7Tests: XCTestCase {
    private struct Legacy {
        let container: NSPersistentContainer
        let context: NSManagedObjectContext
    }

    private func root() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("JotModelV7Tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    /// Opens the store with one compiled model version and no migration helpers beyond Core Data's own.
    private func container(_ root: URL, version: Int) async throws -> Legacy {
        let compiled = try XCTUnwrap(Bundle(for: NoteRepository.self).url(forResource: "MyBrainModel", withExtension: "momd"))
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: compiled.appendingPathComponent("MyBrainModelV\(version).mom")))
        let container = NSPersistentContainer(name: "ModelV7Fixture", managedObjectModel: model)
        let description = NSPersistentStoreDescription(url: root.appendingPathComponent("Library.sqlite"))
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            container.loadPersistentStores { _, error in
                if let error { c.resume(throwing: error) } else { c.resume() }
            }
        }
        let context = container.newBackgroundContext()
        context.mergePolicy = NSErrorMergePolicy
        context.undoManager = nil
        return Legacy(container: container, context: context)
    }

    private func close(_ legacy: Legacy) async throws {
        await legacy.context.perform { legacy.context.reset() }
        for store in legacy.container.persistentStoreCoordinator.persistentStores {
            try legacy.container.persistentStoreCoordinator.remove(store)
        }
    }

    /// A real AAC file published in the vault. `noteID` re-targets the asset to an existing note,
    /// standing in for the feature work that will let a recording start for a chosen note.
    static func recording(_ vault: AudioVault, noteID: UUID? = nil) async throws -> AudioAsset {
        let draft = try await vault.begin()
        try AudioStorageTests.fixture(at: await vault.recordingURL(draft))
        let finished = try await vault.finish(draft)
        let published = try await vault.publish(finished, title: "")
        try await vault.acknowledge(published)
        let a = try XCTUnwrap(published.asset)
        return AudioAsset(id: a.id, noteID: noteID ?? a.noteID, relativePath: a.relativePath, createdAt: a.createdAt,
                          duration: a.duration, codec: a.codec, sampleRate: a.sampleRate, channels: a.channels,
                          byteCount: a.byteCount, checksum: a.checksum)
    }

    /// Synthetic bytes placed in the media folder. Storage checks size and checksum, not image decoding.
    static func mediaFile(_ vault: MediaVault, noteID: UUID, kind: MediaKind = .photo, seed: String = "photo") throws -> MediaAsset {
        let id = UUID()
        let type = kind == .photo ? "public.jpeg" : "com.apple.quicktime-movie"
        let data = Data(("synthetic " + seed + " " + id.uuidString).utf8)
        let checksum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let asset = MediaAsset(id: id, noteID: noteID, kind: kind,
                               relativePath: try XCTUnwrap(MediaAsset.relativePath(id: id, kind: kind, uniformType: type)),
                               originalFilename: kind == .photo ? "IMG_0001.JPG" : "clip.MOV", uniformType: type,
                               createdAt: Date(timeIntervalSinceReferenceDate: 800_000_000), byteCount: Int64(data.count),
                               checksum: checksum, pixelWidth: 4032, pixelHeight: 3024, orientation: kind == .photo ? 6 : 1,
                               duration: kind == .photo ? 0 : 12.5)
        let url = vault.url(for: asset)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return asset
    }

    /// No app action sets the marker yet; tests write it directly into a closed library, as a later feature would.
    static func markDeleted(storeURL: URL, id: UUID, at date: Date) async throws {
        let compiled = try XCTUnwrap(Bundle(for: NoteRepository.self).url(forResource: "MyBrainModel", withExtension: "momd"))
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: compiled.appendingPathComponent("MyBrainModelV7.mom")))
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let store = try coordinator.addPersistentStore(type: .sqlite, at: storeURL)
        let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
            request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
            let row = try XCTUnwrap(try context.fetch(request).first)
            row.setValue(date, forKey: "deletedAt")
            try context.save()
            context.reset()
        }
        try coordinator.remove(store)
    }

    private func setDeleted(_ root: URL, id: UUID, at date: Date) async throws {
        try await Self.markDeleted(storeURL: root.appendingPathComponent("Library.sqlite"), id: id, at: date)
    }

    // MARK: Migration

    func testVersion6StoreMigratesToVersion7WithEverythingIntact() async throws {
        let root = try root()
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let voice = try await Self.recording(vault)
        let audioBytes = try Data(contentsOf: await vault.verifiedURL(voice))
        let textID = UUID(), shareID = UUID(), mixedID = UUID()
        let textDate = Date(timeIntervalSinceReferenceDate: 780_000_000.25)
        let shareDate = Date(timeIntervalSinceReferenceDate: 781_000_000.5)
        let mixedDate = Date(timeIntervalSinceReferenceDate: 782_000_000.75)
        let mixed = try await Self.recording(vault, noteID: mixedID)

        let old = try await container(root, version: 6)
        try await old.context.perform {
            func note(_ fields: [String: Any]) -> NSManagedObject {
                let row = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: old.context)
                for (key, value) in fields { row.setValue(value, forKey: key) }
                return row
            }
            func audio(_ a: AudioAsset, _ owner: NSManagedObject) {
                let row = NSEntityDescription.insertNewObject(forEntityName: "AudioAsset", into: old.context)
                let fields: [String: Any] = ["id": a.id, "noteID": a.noteID, "relativePath": a.relativePath, "createdAt": a.createdAt,
                    "duration": a.duration, "codec": a.codec, "sampleRate": a.sampleRate, "channels": Int64(a.channels),
                    "byteCount": a.byteCount, "checksum": a.checksum]
                for (key, value) in fields { row.setValue(value, forKey: key) }
                owner.setValue(row, forKey: "audio")
            }
            _ = note(["id": textID, "title": "Pinned plan", "content": "Café 🧠 https://example.com/a", "capturedText": "Café",
                      "sourceURLsJSON": "[]", "createdAt": textDate, "updatedAt": textDate.addingTimeInterval(60),
                      "captureMethod": "text", "sourcePlatform": "iOS", "revision": Int64(4), "schemaVersion": Int64(1),
                      "isPinned": true])
            _ = note(["id": shareID, "title": "Shared link", "content": "Read later", "capturedText": "Read later https://example.com/b",
                      "sourceURLsJSON": "[\"https://example.com/b\"]", "createdAt": shareDate, "updatedAt": shareDate,
                      "captureMethod": "shareSheet", "sourcePlatform": "iOS", "revision": Int64(1), "schemaVersion": Int64(2),
                      "capturePayloadDigest": "synthetic-digest"])
            let voiceRow = note(["id": voice.noteID, "title": "", "content": "", "capturedText": "", "sourceURLsJSON": "[]",
                      "createdAt": voice.createdAt, "updatedAt": voice.createdAt, "captureMethod": "voice", "sourcePlatform": "iOS",
                      "revision": Int64(1), "schemaVersion": Int64(3)])
            audio(voice, voiceRow)
            let mixedRow = note(["id": mixedID, "title": "Text with audio", "content": "Both", "capturedText": "Both",
                      "sourceURLsJSON": "[]", "createdAt": mixedDate, "updatedAt": mixedDate, "captureMethod": "text",
                      "sourcePlatform": "iOS", "revision": Int64(2), "schemaVersion": Int64(1)])
            audio(mixed, mixedRow)
            try old.context.save()
        }
        let transcripts = TranscriptPersistence(context: old.context, vault: vault)
        let attempt = try await transcripts.begin(asset: voice, locale: "en-IN", engine: "fixture.generated", runtimeVersion: "test-1")
        try await transcripts.markRunning(attempt)
        let transcript = try await transcripts.finish(attempt, text: "Synthetic migration transcript")
        let areas = AreaPersistence(context: old.context, beforeCommit: nil)
        let catalog = try await areas.load(legacy: nil)
        let areaIDs = Set(catalog.areas.prefix(2).map(\.id))
        XCTAssertEqual(areaIDs.count, 2)
        _ = try await areas.assign(noteID: textID, areaIDs: areaIDs)
        _ = try await areas.assign(noteID: voice.noteID, areaIDs: [try XCTUnwrap(areaIDs.first)])
        try await close(old)

        for pass in 0..<2 { // Open once to migrate, then close and reopen to prove it persisted.
            let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
            let notes = try await repo.notes()
            XCTAssertEqual(notes.count, 4, "pass \(pass)")
            for note in notes {
                XCTAssertEqual(note.textEditedAt, note.updatedAt, "pass \(pass)")
                XCTAssertNil(note.deletedAt)
                XCTAssertTrue(note.media.isEmpty)
            }
            let text = try XCTUnwrap(notes.first { $0.id == textID })
            XCTAssertEqual(text.title, "Pinned plan")
            XCTAssertEqual(text.content, "Café 🧠 https://example.com/a")
            XCTAssertEqual(text.createdAt, textDate)
            XCTAssertEqual(text.updatedAt, textDate.addingTimeInterval(60))
            XCTAssertEqual(text.revision, 4)
            XCTAssertEqual(text.schemaVersion, 1)
            XCTAssertTrue(text.isPinned)
            XCTAssertTrue(text.recordings.isEmpty)
            let share = try XCTUnwrap(notes.first { $0.id == shareID })
            XCTAssertEqual(share.captureMethod, "shareSheet")
            XCTAssertEqual(share.capturePayloadDigest, "synthetic-digest")
            XCTAssertEqual(share.sourceURLs, ["https://example.com/b"])
            XCTAssertEqual(share.schemaVersion, 2)
            XCTAssertFalse(share.isPinned)
            let voiceNote = try XCTUnwrap(notes.first { $0.id == voice.noteID })
            XCTAssertEqual(voiceNote.recordings, [voice])
            XCTAssertEqual(voiceNote.audio, voice)
            XCTAssertEqual(voiceNote.schemaVersion, 3)
            XCTAssertEqual(notes.first { $0.id == mixedID }?.recordings, [mixed])
            let savedTranscripts = try await repo.transcriptPersistence.transcripts(noteID: voice.noteID)
            XCTAssertEqual(savedTranscripts, [transcript])
            let search = try await repo.notes(matching: "migration transcript")
            XCTAssertEqual(search.map(\.id), [voice.noteID])
            let loaded = try await repo.areaPersistence.load(legacy: nil)
            XCTAssertEqual(loaded.areas, catalog.areas)
            XCTAssertEqual(loaded.memberships[textID], areaIDs)
            XCTAssertEqual(loaded.memberships[voice.noteID], [try XCTUnwrap(areaIDs.first)])
            let voiceURL = try await repo.audioVault.verifiedURL(voice)
            XCTAssertEqual(try Data(contentsOf: voiceURL), audioBytes)
            try await repo.close()
        }

        // The fill is stored in the database, not only computed on read.
        let raw = try await container(root, version: 7)
        let stored = try await raw.context.perform {
            try raw.context.fetch(NSFetchRequest<NSManagedObject>(entityName: "StoredNote")).map {
                ($0.value(forKey: "textEditedAt") as? Date, $0.value(forKey: "updatedAt") as? Date, $0.value(forKey: "deletedAt") as? Date)
            }
        }
        XCTAssertEqual(stored.count, 4)
        for (edited, updated, deleted) in stored {
            XCTAssertNotNil(edited)
            XCTAssertEqual(edited, updated)
            XCTAssertNil(deleted)
        }
        let positions = try await raw.context.perform {
            try raw.context.fetch(NSFetchRequest<NSManagedObject>(entityName: "AudioAsset")).map { ($0.value(forKey: "position") as? NSNumber)?.int64Value }
        }
        XCTAssertEqual(positions, [0, 0])
        try await close(raw)
    }

    // MARK: Ordering

    func testOnlyTextEditsMoveANoteInTheLibraryOrder() async throws {
        let root = try root()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let first = try await repo.save(id: UUID(), title: "First", content: "One", expectedRevision: nil)
        try await Task.sleep(for: .milliseconds(20))
        let second = try await repo.save(id: UUID(), title: "Second", content: "Two", expectedRevision: nil)
        XCTAssertEqual(first.textEditedAt, first.updatedAt)
        var order = try Note.orderedForLibrary(await repo.notes(), oldestFirst: false).map(\.id)
        XCTAssertEqual(order, [second.id, first.id])

        // Adding a recording, adding media and pinning/unpinning do not move the older note up.
        try await Task.sleep(for: .milliseconds(20))
        let asset = try await Self.recording(repo.audioVault, noteID: first.id)
        let withAudio = try await repo.appendRecording(asset, toNote: first.id)
        XCTAssertEqual(withAudio.textEditedAt, first.textEditedAt)
        XCTAssertGreaterThan(withAudio.updatedAt, first.updatedAt)
        XCTAssertEqual(withAudio.revision, first.revision)
        let photo = try Self.mediaFile(repo.mediaVault, noteID: first.id)
        let withPhoto = try await repo.addMedia(photo)
        XCTAssertEqual(withPhoto.textEditedAt, first.textEditedAt)
        _ = try await repo.setPinned(id: second.id, isPinned: true)
        let unpinned = try await repo.setPinned(id: second.id, isPinned: false)
        XCTAssertEqual(unpinned.textEditedAt, second.textEditedAt)
        // Finishing a transcription does not change the note either.
        let attempt = try await repo.transcriptPersistence.begin(asset: asset, locale: "en-IN", engine: "fixture.generated", runtimeVersion: "test-1")
        try await repo.transcriptPersistence.markRunning(attempt)
        _ = try await repo.transcriptPersistence.finish(attempt, text: "Synthetic words")
        let afterNotes = try await repo.notes()
        let afterTranscript = try XCTUnwrap(afterNotes.first { $0.id == first.id })
        XCTAssertEqual(afterTranscript.textEditedAt, first.textEditedAt)
        XCTAssertEqual(afterTranscript.updatedAt, withPhoto.updatedAt)
        order = try Note.orderedForLibrary(await repo.notes(), oldestFirst: false).map(\.id)
        XCTAssertEqual(order, [second.id, first.id])

        // A title-only edit is a text edit and moves the note to the top.
        let renamed = try await repo.save(id: first.id, title: "First renamed", content: "One", expectedRevision: first.revision)
        XCTAssertGreaterThan(renamed.textEditedAt, second.textEditedAt)
        XCTAssertEqual(renamed.recordings, [asset])
        XCTAssertEqual(renamed.media, [photo])
        order = try Note.orderedForLibrary(await repo.notes(), oldestFirst: false).map(\.id)
        XCTAssertEqual(order, [first.id, second.id])
        // Saving unchanged text is not an edit.
        let same = try await repo.save(id: first.id, title: "First renamed", content: "One", expectedRevision: renamed.revision)
        XCTAssertEqual(same, renamed)
        try await repo.close()
    }

    // MARK: Several recordings

    func testAppendRecordingKeepsOrderTranscriptsAndSurvivesReopen() async throws {
        let root = try root(), url = root.appendingPathComponent("Library.sqlite")
        var repo = try await NoteRepository.open(at: url)
        let firstAsset = try await Self.recording(repo.audioVault)
        let note = try await repo.saveRecording(firstAsset, title: "Voice")
        XCTAssertEqual(note.schemaVersion, 3)
        let second = try await Self.recording(repo.audioVault, noteID: note.id)
        let third = try await Self.recording(repo.audioVault, noteID: note.id)
        let afterSecond = try await repo.appendRecording(second, toNote: note.id)
        XCTAssertEqual(afterSecond.recordings, [firstAsset, second])
        XCTAssertEqual(afterSecond.schemaVersion, 4)
        XCTAssertEqual(afterSecond.revision, note.revision)
        // Replay of a completed append changes nothing.
        let replay = try await repo.appendRecording(second, toNote: note.id)
        XCTAssertEqual(replay, afterSecond)
        let afterThird = try await repo.appendRecording(third, toNote: note.id)
        XCTAssertEqual(afterThird.recordings.map(\.id), [firstAsset.id, second.id, third.id])
        // Each recording keeps its own transcript.
        for (asset, words) in [(firstAsset, "Alpha words"), (third, "Gamma words")] {
            let attempt = try await repo.transcriptPersistence.begin(asset: asset, locale: "en-IN", engine: "fixture.generated", runtimeVersion: "test-1")
            try await repo.transcriptPersistence.markRunning(attempt)
            _ = try await repo.transcriptPersistence.finish(attempt, text: words)
        }
        // The recovery check sees the appended draft as committed.
        let draft = AudioDraft(id: third.id, noteID: note.id, createdAt: third.createdAt, title: "", asset: third, published: true)
        let committed = try await repo.recordingIsCommitted(draft)
        XCTAssertTrue(committed)
        try await repo.close()

        repo = try await NoteRepository.open(at: url)
        let savedNotes = try await repo.notes()
        let saved = try XCTUnwrap(savedNotes.first)
        XCTAssertEqual(saved, afterThird)
        let transcripts = try await repo.transcriptPersistence.transcripts(noteID: note.id)
        XCTAssertEqual(Dictionary(uniqueKeysWithValues: transcripts.map { ($0.audioAssetID, $0.text) }),
                       [firstAsset.id: "Alpha words", third.id: "Gamma words"])
        let gamma = try await repo.notes(matching: "gamma")
        XCTAssertEqual(gamma.map(\.id), [note.id])
        try await repo.close()
    }

    func testAppendRecordingRefusesWrongMissingOrChangedTargets() async throws {
        let root = try root()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let text = try await repo.save(id: UUID(), title: "", content: "Text first", expectedRevision: nil)
        let other = try await Self.recording(repo.audioVault)
        do { _ = try await repo.appendRecording(other, toNote: text.id); XCTFail("Different note") }
        catch { XCTAssertEqual(error as? NoteStoreError, .invalidData) }
        let missing = UUID()
        let orphan = try await Self.recording(repo.audioVault, noteID: missing)
        do { _ = try await repo.appendRecording(orphan, toNote: missing); XCTFail("Missing note") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        // A text note can take its first recording; it stays a version 1 shape.
        let asset = try await Self.recording(repo.audioVault, noteID: text.id)
        let withAudio = try await repo.appendRecording(asset, toNote: text.id)
        XCTAssertEqual(withAudio.recordings, [asset])
        XCTAssertEqual(withAudio.schemaVersion, 1)
        // Same recording id with different metadata is a conflict, not an overwrite.
        let altered = AudioAsset(id: asset.id, noteID: text.id, relativePath: asset.relativePath, createdAt: asset.createdAt.addingTimeInterval(1),
                                 duration: asset.duration, codec: asset.codec, sampleRate: asset.sampleRate, channels: asset.channels,
                                 byteCount: asset.byteCount, checksum: asset.checksum)
        do { _ = try await repo.appendRecording(altered, toNote: text.id); XCTFail("Changed replay") }
        catch { XCTAssertEqual(error as? NoteStoreError, .conflict) }
        let notes = try await repo.notes()
        XCTAssertEqual(notes, [withAudio])
        try await repo.close()
    }

    // MARK: Media

    func testMediaAddReorderAndListPersist() async throws {
        let root = try root(), url = root.appendingPathComponent("Library.sqlite")
        var repo = try await NoteRepository.open(at: url)
        let note = try await repo.save(id: UUID(), title: "Trip", content: "Photos", expectedRevision: nil)
        let a = try Self.mediaFile(repo.mediaVault, noteID: note.id, seed: "a")
        let b = try Self.mediaFile(repo.mediaVault, noteID: note.id, kind: .video, seed: "b")
        let c = try Self.mediaFile(repo.mediaVault, noteID: note.id, seed: "c")
        for item in [a, b, c] { _ = try await repo.addMedia(item) }
        let replay = try await repo.addMedia(b)
        XCTAssertEqual(replay.media, [a, b, c])
        XCTAssertEqual(replay.schemaVersion, 4)
        XCTAssertEqual(replay.revision, note.revision)
        let reordered = try await repo.reorderMedia(noteID: note.id, order: [c.id, a.id, b.id])
        XCTAssertEqual(reordered.media, [c, a, b])
        for bad in [[c.id, a.id], [c.id, a.id, a.id], [c.id, a.id, UUID()]] {
            do { _ = try await repo.reorderMedia(noteID: note.id, order: bad); XCTFail("Accepted \(bad)") }
            catch { XCTAssertEqual(error as? NoteStoreError, .conflict) }
        }
        try await repo.close()
        repo = try await NoteRepository.open(at: url)
        let listed = try await repo.media(noteID: note.id)
        XCTAssertEqual(listed, [c, a, b])
        let reopenedNotes = try await repo.notes()
        XCTAssertEqual(reopenedNotes.first?.textEditedAt, note.textEditedAt)
        try await repo.close()
    }

    func testMediaNeedsAMatchingFileAndValidMetadata() async throws {
        let root = try root()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let note = try await repo.save(id: UUID(), title: "", content: "Media checks", expectedRevision: nil)
        let missingFile = try Self.mediaFile(repo.mediaVault, noteID: note.id)
        try FileManager.default.removeItem(at: repo.mediaVault.url(for: missingFile))
        let changed = try Self.mediaFile(repo.mediaVault, noteID: note.id)
        try Data("tampered".utf8).write(to: repo.mediaVault.url(for: changed))
        let good = try Self.mediaFile(repo.mediaVault, noteID: note.id)
        let wrongPath = MediaAsset(id: good.id, noteID: good.noteID, kind: .photo, relativePath: "../escape.jpg",
                                   originalFilename: good.originalFilename, uniformType: good.uniformType, createdAt: good.createdAt,
                                   byteCount: good.byteCount, checksum: good.checksum, pixelWidth: 1, pixelHeight: 1, orientation: 1, duration: 0)
        let photoWithDuration = MediaAsset(id: good.id, noteID: good.noteID, kind: .photo, relativePath: good.relativePath,
                                   originalFilename: good.originalFilename, uniformType: good.uniformType, createdAt: good.createdAt,
                                   byteCount: good.byteCount, checksum: good.checksum, pixelWidth: 1, pixelHeight: 1, orientation: 1, duration: 3)
        for bad in [missingFile, changed, wrongPath, photoWithDuration] {
            do { _ = try await repo.addMedia(bad); XCTFail("Accepted \(bad.relativePath)") }
            catch { XCTAssertEqual(error as? NoteStoreError, .invalidData) }
        }
        let otherNote = try Self.mediaFile(repo.mediaVault, noteID: UUID())
        do { _ = try await repo.addMedia(otherNote); XCTFail("Missing note") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        let listed = try await repo.media(noteID: note.id)
        XCTAssertTrue(listed.isEmpty)
        try await repo.close()
    }

    // MARK: Deletion marker

    func testNotesWithADeletionMarkerAreHiddenAndCannotBeChanged() async throws {
        let root = try root(), url = root.appendingPathComponent("Library.sqlite")
        var repo = try await NoteRepository.open(at: url)
        let kept = try await repo.save(id: UUID(), title: "Kept", content: "Visible words", expectedRevision: nil)
        let hidden = try await repo.save(id: UUID(), title: "Hidden", content: "Visible words too", expectedRevision: nil)
        try await repo.close()
        // No app action sets the marker; the test writes it directly, as a later feature would.
        try await setDeleted(root, id: hidden.id, at: Date(timeIntervalSinceReferenceDate: 790_000_000))
        repo = try await NoteRepository.open(at: url)
        let all = try await repo.notes()
        XCTAssertEqual(all.map(\.id), [kept.id])
        let search = try await repo.notes(matching: "visible")
        XCTAssertEqual(search.map(\.id), [kept.id])
        let ids = try await repo.transcriptPersistence.matchingNoteIDs("visible")
        XCTAssertEqual(ids, [kept.id])
        do { _ = try await repo.save(id: hidden.id, title: "Edit", content: "Edit", expectedRevision: hidden.revision); XCTFail("Edited") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        do { _ = try await repo.setPinned(id: hidden.id, isPinned: true); XCTFail("Pinned") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        do { _ = try await repo.media(noteID: hidden.id); XCTFail("Listed") }
        catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        // The note and its text are still stored; nothing was removed.
        _ = try await repo.areaPersistence.load(legacy: Data("[]".utf8))
        let snapshot = try await repo.portablePersistence.snapshot(libraryID: UUID())
        XCTAssertEqual(snapshot.notes.first { $0.id == hidden.id }?.content, "Visible words too")
        XCTAssertEqual(snapshot.notes.first { $0.id == hidden.id }?.deletedAt, Date(timeIntervalSinceReferenceDate: 790_000_000))
        try await repo.close()
    }

    /// One rule for hidden notes: screens leave them out, changes are refused, and files stay referenced.
    func testHiddenNoteRuleCoversAreasTranscriptsRecoveryAndStrayAudio() async throws {
        let root = try root(), url = root.appendingPathComponent("Library.sqlite")
        var repo = try await NoteRepository.open(at: url)
        let asset = try await Self.recording(repo.audioVault)
        let voice = try await repo.saveRecording(asset, title: "Hidden voice")
        let kept = try await repo.save(id: UUID(), title: "Kept", content: "Words", expectedRevision: nil)
        let catalog = try await repo.areaPersistence.load(legacy: nil)
        let areaID = try XCTUnwrap(catalog.areas.first?.id)
        _ = try await repo.areaPersistence.assign(noteID: voice.id, areaIDs: [areaID])
        _ = try await repo.areaPersistence.assign(noteID: kept.id, areaIDs: [areaID])
        try await repo.close()
        try await setDeleted(root, id: voice.id, at: Date(timeIntervalSinceReferenceDate: 790_000_000))

        repo = try await NoteRepository.open(at: url)
        // Areas: the hidden note is not listed as a member and cannot be filed.
        let reloaded = try await repo.areaPersistence.load(legacy: nil)
        XCTAssertNil(reloaded.memberships[voice.id])
        XCTAssertEqual(reloaded.memberships[kept.id], [areaID])
        do { _ = try await repo.areaPersistence.assign(noteID: voice.id, areaIDs: []); XCTFail("Filed a hidden note") }
        catch { guard case AreaStoreError.invalidArea = error else { return XCTFail("\(error)") } }
        // Transcription cannot start for it.
        do {
            _ = try await repo.transcriptPersistence.begin(asset: asset, locale: "en-IN", engine: "fixture.generated", runtimeVersion: "test-1")
            XCTFail("Started a transcription")
        } catch { XCTAssertEqual(error as? NoteStoreError, .missingNote) }
        // Recovery and the stray-audio check still count its recording, and the file is untouched.
        let draft = AudioDraft(id: asset.id, noteID: voice.id, createdAt: asset.createdAt, title: "", asset: asset, published: true)
        let committed = try await repo.recordingIsCommitted(draft)
        XCTAssertTrue(committed)
        let referenced = try await repo.referencedAudioIDs()
        XCTAssertEqual(referenced, [asset.id])
        let stray = try await repo.audioVault.hasUnreferencedFiles(knownIDs: referenced)
        XCTAssertFalse(stray)
        _ = try await repo.audioVault.verifiedURL(asset)
        // A different recording claimed for an existing note is still a conflict, never "not saved yet",
        // so a recovery draft for it cannot be discarded.
        let other = AudioDraft(id: UUID(), noteID: kept.id, createdAt: asset.createdAt, title: "", asset: nil, published: false)
        do { _ = try await repo.recordingIsCommitted(other); XCTFail("Treated as unsaved") }
        catch { XCTAssertEqual(error as? NoteStoreError, .conflict) }
        try await repo.close()
    }

    /// One note row without an update time must not stop the library opening.
    func testFillingTextEditTimeSkipsRowsWithoutAnUpdateTime() async throws {
        let root = try root(), url = root.appendingPathComponent("Library.sqlite")
        let createdOnly = UUID(), noDates = UUID(), normal = UUID()
        let created = Date(timeIntervalSinceReferenceDate: 780_000_000)
        let updated = Date(timeIntervalSinceReferenceDate: 781_000_000)
        let old = try await container(root, version: 6)
        try await old.context.perform {
            for (id, createdAt, updatedAt) in [(createdOnly, created as Date?, nil as Date?), (noDates, nil, nil), (normal, created, updated)] {
                let row = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: old.context)
                let fields: [String: Any?] = ["id": id, "title": "T", "content": "Body", "capturedText": "Body", "sourceURLsJSON": "[]",
                    "createdAt": createdAt, "updatedAt": updatedAt, "captureMethod": "text", "sourcePlatform": "iOS",
                    "revision": Int64(1), "schemaVersion": Int64(1)]
                for (key, value) in fields { row.setValue(value, forKey: key) }
            }
            try old.context.save()
        }
        try await close(old)

        let repo = try await NoteRepository.open(at: url)
        try await repo.close()
        let current = try await container(root, version: 7)
        let filled: [UUID: Date?] = try await current.context.perform {
            let rows = try current.context.fetch(NSFetchRequest<NSManagedObject>(entityName: "StoredNote"))
            return Dictionary(uniqueKeysWithValues: rows.map { ($0.value(forKey: "id") as! UUID, $0.value(forKey: "textEditedAt") as? Date) })
        }
        try await close(current)
        XCTAssertEqual(filled[createdOnly], created)
        XCTAssertEqual(filled[noDates], .some(nil))
        XCTAssertEqual(filled[normal], updated)
        // Opening again is still fine and changes nothing.
        let again = try await NoteRepository.open(at: url)
        try await again.close()
    }
}
