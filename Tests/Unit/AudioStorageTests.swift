import AVFoundation
import CoreData
import XCTest
@testable import MyBrainApp

@MainActor
final class AudioStorageTests: XCTestCase {
    private func location() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MyBrainAudioTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }

    static func fixture(at url: URL) throws {
        try autoreleasepool {
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000,
                                          AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000]
            let file = try AVAudioFile(forWriting: url, settings: settings)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 12000))
            buffer.frameLength = 12000
            let samples = try XCTUnwrap(buffer.floatChannelData?[0])
            for i in 0..<12000 { samples[i] = Float(sin(Double(i) * 2 * .pi * 440 / 48000)) * 0.1 }
            try file.write(from: buffer)
        }
    }

    private func recording(_ vault: AudioVault) async throws -> AudioDraft {
        let draft = try await vault.begin()
        try Self.fixture(at: await vault.recordingURL(draft))
        return try await vault.finish(draft)
    }

    func testRecordingSaveReplayEditAndReopenPreserveOriginalBytes() async throws {
        let root = try location()
        let url = root.appendingPathComponent("Library.sqlite")
        let repo = try await NoteRepository.open(at: url)
        let vault = repo.audioVault
        let draft = try await recording(vault)
        let original = try Data(contentsOf: await vault.previewURL(draft))
        let published = try await vault.publish(draft, title: "Voice café")
        let asset = try XCTUnwrap(published.asset)
        let saved = try await repo.saveRecording(asset, title: published.title)
        XCTAssertEqual(saved.content, "")
        XCTAssertEqual(saved.audio, asset)
        XCTAssertEqual(saved.captureMethod, "voice")
        let edited = try await repo.save(id: saved.id, title: "Changed title", content: "", expectedRevision: 1)
        let replay = try await repo.saveRecording(asset, title: "Stale draft title")
        XCTAssertEqual(replay, edited)
        try await vault.acknowledge(published)
        let recovered = try await AudioVault(root: vault.root).recover() // as on the next launch
        XCTAssertTrue(recovered.drafts.isEmpty)
        try await repo.close()
        let reopened = try await NoteRepository.open(at: url)
        let notes = try await reopened.notes(matching: "changed TITLE")
        XCTAssertEqual(notes, [edited])
        let finalURL = try await reopened.audioVault.verifiedURL(asset)
        XCTAssertEqual(try Data(contentsOf: finalURL), original)
        let player = try AVAudioPlayer(contentsOf: finalURL)
        XCTAssertGreaterThan(player.duration, 0)
        try await reopened.close()
    }

    func testFailedDatabaseSaveKeepsPublishedFileAndJournalForRetry() async throws {
        let root = try location()
        let failure = FailOnce()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"), beforeCommit: { try failure.check() })
        let draft = try await recording(repo.audioVault)
        let published = try await repo.audioVault.publish(draft, title: "Retry me")
        let asset = try XCTUnwrap(published.asset)
        do { _ = try await repo.saveRecording(asset, title: published.title); XCTFail("Injected failure must fail") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let empty = try await repo.notes()
        XCTAssertTrue(empty.isEmpty)
        let recovered = try await AudioVault(root: repo.audioVault.root).recover() // as on the next launch
        XCTAssertEqual(recovered.drafts, [published])
        _ = try await repo.audioVault.verifiedURL(asset)
        _ = try await repo.saveRecording(asset, title: published.title)
        let committed = try await repo.recordingIsCommitted(published)
        XCTAssertTrue(committed)
        try await repo.audioVault.acknowledge(published)
        try await repo.close()
    }

    func testCrashWindowsRecoverUnfinalizedAndCommittedJournals() async throws {
        let root = try location()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let active = try await repo.audioVault.begin()
        try Self.fixture(at: await repo.audioVault.recordingURL(active))
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let recovered = try await AudioVault(root: vault.root).recover() // as on the next launch
        XCTAssertEqual(recovered.drafts.count, 1)
        let ready = try XCTUnwrap(recovered.drafts.first)
        XCTAssertNotNil(ready.asset)
        let published = try await vault.publish(ready, title: "Recovered")
        _ = try await repo.saveRecording(XCTUnwrap(published.asset), title: published.title)
        // A crash after DB commit but before acknowledgment must not duplicate or erase the note.
        let afterCommit = try await AudioVault(root: vault.root).recover() // as on the next launch
        let committed = try await repo.recordingIsCommitted(XCTUnwrap(afterCommit.drafts.first))
        XCTAssertTrue(committed)
        try await vault.acknowledge(published)
        let notes = try await repo.notes()
        XCTAssertEqual(notes.count, 1)
        try await repo.close()
    }

    func testMissingChangedAndUnsafeAssetsCannotBeSavedOrPlayed() async throws {
        let root = try location()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let draft = try await recording(repo.audioVault)
        let published = try await repo.audioVault.publish(draft, title: "")
        let asset = try XCTUnwrap(published.asset)
        let final = try await repo.audioVault.verifiedURL(asset)
        try Data("damaged fixture".utf8).write(to: final)
        do { _ = try await repo.saveRecording(asset, title: ""); XCTFail("Changed file must fail") } catch { }
        do { _ = try await repo.audioVault.verifiedURL(asset); XCTFail("Changed audio must fail") } catch { }
        try FileManager.default.removeItem(at: final)
        do { _ = try await repo.audioVault.verifiedURL(asset); XCTFail("Missing audio must fail") } catch { }
        let notes = try await repo.notes()
        XCTAssertTrue(notes.isEmpty)
        let recovery = try await AudioVault(root: repo.audioVault.root).recover() // as on the next launch
        XCTAssertEqual(recovery.drafts.count, 1)
        try await repo.close()
    }

    func testUnplayableSessionIsRetainedAndUnsavedDiscardIsExplicit() async throws {
        let root = try location()
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let draft = try await vault.begin()
        let file = try await vault.recordingURL(draft)
        try Data("partial recording".utf8).write(to: file)
        let recovery = try await AudioVault(root: vault.root).recover() // as on the next launch
        XCTAssertEqual(recovery.drafts, [draft])
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        try await vault.discard(draft)
        let after = try await AudioVault(root: vault.root).recover() // as on the next launch
        XCTAssertTrue(after.drafts.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testV2MigrationPreservesExactTextAndAllowsAudioAlongsideIt() async throws {
        let root = try location()
        let url = root.appendingPathComponent("Library.sqlite")
        let modelRoot = try XCTUnwrap(Bundle(for: NoteRepository.self).url(forResource: "MyBrainModel", withExtension: "momd"))
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: modelRoot.appendingPathComponent("MyBrainModelV2.mom")))
        let container = NSPersistentContainer(name: "V2Fixture", managedObjectModel: model)
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            container.loadPersistentStores { _, error in if let error { c.resume(throwing: error) } else { c.resume() } }
        }
        let id = UUID(); let date = Date(timeIntervalSince1970: 1700000000)
        let text = "  Existing café\nनमस्ते 🧠 https://example.com/A%20B  "
        let object = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: container.viewContext)
        let fields: [String: Any] = ["id": id, "title": "", "content": text, "capturedText": text, "sourceURLsJSON": "[]",
            "createdAt": date, "updatedAt": date, "captureMethod": "text", "sourcePlatform": "iOS", "revision": Int64(7), "schemaVersion": Int64(2)]
        for (key, value) in fields { object.setValue(value, forKey: key) }
        try container.viewContext.save()
        container.viewContext.reset()
        for store in container.persistentStoreCoordinator.persistentStores { try container.persistentStoreCoordinator.remove(store) }
        let repo = try await NoteRepository.open(at: url)
        let before = try await repo.notes()
        XCTAssertEqual(before.count, 1)
        XCTAssertEqual(before[0].id, id); XCTAssertEqual(before[0].content, text)
        XCTAssertEqual(before[0].createdAt, date); XCTAssertEqual(before[0].revision, 7)
        XCTAssertNil(before[0].audio)
        let draft = try await recording(repo.audioVault)
        let published = try await repo.audioVault.publish(draft, title: "")
        _ = try await repo.saveRecording(XCTUnwrap(published.asset), title: "")
        let after = try await repo.notes()
        XCTAssertEqual(after.count, 2)
        XCTAssertEqual(after.first(where: { $0.id == id }), before[0])
        try await repo.close()
    }
    func testPublishedCopyBeforeJournalUpdateCanBeDiscardedWithoutLeavingAnOrphan() async throws {
        let root = try location()
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let ready = try await recording(vault)
        let source = try await vault.previewURL(ready)
        let asset = try XCTUnwrap(ready.asset)
        let final = root.appendingPathComponent("Audio").appendingPathComponent(asset.relativePath)
        try FileManager.default.copyItem(at: source, to: final)
        try await vault.discard(ready)
        XCTAssertFalse(FileManager.default.fileExists(atPath: final.path))
        let recovery = try await AudioVault(root: vault.root).recover() // as on the next launch
        XCTAssertTrue(recovery.drafts.isEmpty)
    }

    func testMissingSavedAudioKeepsLibraryVisibleAndDuplicateAssetIdentityIsRejected() async throws {
        let root = try location()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let draft = try await recording(repo.audioVault)
        let published = try await repo.audioVault.publish(draft, title: "Keep audio note")
        let asset = try XCTUnwrap(published.asset)
        let saved = try await repo.saveRecording(asset, title: published.title)
        let otherIdentity = AudioAsset(id: asset.id, noteID: UUID(), relativePath: asset.relativePath,
            createdAt: asset.createdAt, duration: asset.duration, codec: asset.codec, sampleRate: asset.sampleRate,
            channels: asset.channels, byteCount: asset.byteCount, checksum: asset.checksum)
        do { _ = try await repo.saveRecording(otherIdentity, title: "Duplicate"); XCTFail("Asset ID cannot belong to two notes") }
        catch { XCTAssertEqual(error as? NoteStoreError, .conflict) }
        let typed = try await repo.save(id: UUID(), title: "Text", content: "Still readable", expectedRevision: nil)
        let file = try await repo.audioVault.verifiedURL(asset)
        try FileManager.default.removeItem(at: file)
        let notes = try await repo.notes()
        XCTAssertEqual(Set(notes.map(\.id)), Set([saved.id, typed.id]))
        XCTAssertEqual(notes.first(where: { $0.id == saved.id })?.audio, asset)
        do { _ = try await repo.audioVault.verifiedURL(asset); XCTFail("Missing saved file must report an error") } catch { }
        try await repo.close()
    }

    func testMalformedJournalsOrphanFilesAndUnsafeMetadataArePreservedAndReported() async throws {
        let root = try location()
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let draft = try await recording(vault)
        let published = try await vault.publish(draft, title: "")
        let asset = try XCTUnwrap(published.asset)
        let unsafe = AudioAsset(id: asset.id, noteID: asset.noteID, relativePath: "../outside.m4a", createdAt: asset.createdAt,
            duration: asset.duration, codec: asset.codec, sampleRate: asset.sampleRate, channels: asset.channels,
            byteCount: asset.byteCount, checksum: asset.checksum)
        do { _ = try await vault.verifiedURL(unsafe); XCTFail("Path escape must fail") } catch { }
        let badMetadata = AudioAsset(id: asset.id, noteID: asset.noteID, relativePath: asset.relativePath, createdAt: asset.createdAt,
            duration: asset.duration + 1, codec: asset.codec, sampleRate: asset.sampleRate, channels: asset.channels,
            byteCount: asset.byteCount, checksum: asset.checksum)
        do { _ = try await vault.verifiedURL(badMetadata); XCTFail("Decoder metadata mismatch must fail") } catch { }
        let journal = root.appendingPathComponent("Audio/Staging/\(draft.id.uuidString).json")
        let future = try JSONEncoder().encode(published)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: future) as? [String: Any])
        object["version"] = 99
        let bytes = try JSONSerialization.data(withJSONObject: object)
        try bytes.write(to: journal)
        let recovery = try await AudioVault(root: vault.root).recover() // as on the next launch
        XCTAssertNotNil(recovery.issue)
        XCTAssertEqual(try Data(contentsOf: journal), bytes)
        let orphan = try await vault.hasUnreferencedFiles(knownIDs: [])
        XCTAssertTrue(orphan)
        _ = try await vault.verifiedURL(asset)
    }

    func testNativePlaybackAndCancelledResolutionCannotStartAfterClosing() async throws {
        let root = try location()
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let draft = try await recording(vault)
        let url = try await vault.previewURL(draft)
        let model = AudioPlaybackModel()
        await model.toggle { url }
        XCTAssertTrue(model.isPlaying, model.error ?? "Native playback did not start")
        model.stop()
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let pending = Task { await model.toggle {
            for await _ in stream { break }
            return url
        } }
        while !model.isLoading { await Task.yield() }
        model.stop()
        continuation.yield(()); continuation.finish()
        await pending.value
        XCTAssertFalse(model.isPlaying)
        XCTAssertNil(model.error)
    }

    func testOptionalAudioTitleAndWhitespaceAnnotationKeepAnHonestPreview() async throws {
        let root = try location()
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let draft = try await recording(repo.audioVault)
        let published = try await repo.audioVault.publish(draft, title: "")
        let saved = try await repo.saveRecording(XCTUnwrap(published.asset), title: "")
        let edited = try await repo.save(id: saved.id, title: "  ", content: " \n ", expectedRevision: 1)
        XCTAssertFalse(edited.hasTitle)
        XCTAssertEqual(edited.displayTitle, "Audio recording")
        XCTAssertTrue(edited.previewText.hasPrefix("Audio recording ·"))
        XCTAssertEqual(edited.content, " \n ")
        XCTAssertEqual(edited.title, "  ")
        XCTAssertEqual(edited.audio, saved.audio)
        try await repo.close()
    }

}
