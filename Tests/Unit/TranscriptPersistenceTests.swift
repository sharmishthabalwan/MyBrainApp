import AVFoundation
import CoreData
import XCTest
@testable import MyBrainApp

@MainActor
final class TranscriptPersistenceTests: XCTestCase {
    private struct Stack {
        let container: NSPersistentContainer
        let context: NSManagedObjectContext
        let writer: TranscriptPersistence
    }

    private func root() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MyBrainTranscriptTests-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    private func open(_ root: URL, version: Int = 7, gate: TranscriptFaultGate? = nil) async throws -> Stack {
        let compiled = try XCTUnwrap(Bundle(for: NoteRepository.self).url(forResource: "MyBrainModel", withExtension: "momd"))
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: compiled.appendingPathComponent("MyBrainModelV\(version).mom")))
        let container = NSPersistentContainer(name: "TranscriptFixture", managedObjectModel: model)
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
        let writer = TranscriptPersistence(context: context, vault: AudioVault(root: root.appendingPathComponent("Audio")),
            beforeCommit: gate.map { gate in { @Sendable in try gate.check() } })
        return Stack(container: container, context: context, writer: writer)
    }

    private func close(_ stack: Stack) async throws {
        await stack.context.perform { stack.context.reset() }
        for store in stack.container.persistentStoreCoordinator.persistentStores {
            try stack.container.persistentStoreCoordinator.remove(store)
        }
    }

    private func recording(_ root: URL) async throws -> AudioAsset {
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let draft = try await repo.audioVault.begin()
        try AudioStorageTests.fixture(at: await repo.audioVault.recordingURL(draft))
        let finished = try await repo.audioVault.finish(draft)
        let published = try await repo.audioVault.publish(finished, title: "Reference")
        let asset = try XCTUnwrap(published.asset)
        _ = try await repo.saveRecording(asset, title: "Reference")
        try await repo.audioVault.acknowledge(published)
        try await repo.close()
        return asset
    }

    private func begin(_ writer: TranscriptPersistence, _ asset: AudioAsset, engine: String = "fixture.generated") async throws -> TranscriptionAttempt {
        try await writer.begin(asset: asset, locale: "en-IN", engine: engine, runtimeVersion: "fixture-1")
    }

    func testExactTranscriptReopenSearchAndOriginalNoteRemainIntact() async throws {
        let root = try root(), asset = try await recording(root)
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let original = try Data(contentsOf: await vault.verifiedURL(asset))
        let stack = try await open(root)
        let attempt = try await begin(stack.writer, asset)
        try await stack.writer.markRunning(attempt)
        let text = "  Café project\nनमस्ते 🧠 42%\nhttps://example.com/A%20B  "
        let saved = try await stack.writer.finish(attempt, text: text)
        let replay = try await stack.writer.finish(attempt, text: text)
        XCTAssertEqual(saved, replay)
        XCTAssertTrue(saved.onDevice)
        XCTAssertEqual(saved.locale, "en-IN")
        try await close(stack)
        let reopened = try await open(root)
        let transcripts = try await reopened.writer.transcripts(noteID: asset.noteID)
        XCTAssertEqual(transcripts, [saved])
        let matches = try await reopened.writer.matchingNoteIDs("reference CAFE नमस्ते")
        XCTAssertEqual(matches, [asset.noteID])
        let absent = try await reopened.writer.matchingNoteIDs("missing café")
        XCTAssertTrue(absent.isEmpty)
        try await close(reopened)
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let notes = try await repo.notes(matching: "reference CAFE नमस्ते")
        let note = try XCTUnwrap(notes.first)
        let migratedTranscripts = try await repo.transcriptPersistence.transcripts(noteID: note.id)
        XCTAssertEqual(migratedTranscripts, [saved])
        let areas = try await repo.areaPersistence.load(legacy: nil)
        XCTAssertTrue(areas.memberships.isEmpty)
        XCTAssertEqual(note.title, "Reference")
        XCTAssertEqual(note.content, "")
        XCTAssertEqual(note.capturedText, "")
        XCTAssertEqual(note.revision, 1)
        XCTAssertEqual(note.audio, asset)
        let originalURL = try await vault.verifiedURL(asset)
        XCTAssertEqual(try Data(contentsOf: originalURL), original)
        try await repo.close()
    }

    func testFailedCommitRetryRetainsPreviousFinalTextAndAttemptIdentity() async throws {
        let root = try root(), asset = try await recording(root), gate = TranscriptFaultGate()
        let stack = try await open(root, gate: gate)
        let first = try await begin(stack.writer, asset)
        try await stack.writer.markRunning(first)
        _ = try await stack.writer.finish(first, text: "Original final words")
        let retry = try await begin(stack.writer, asset)
        XCTAssertEqual(retry.transcriptID, first.transcriptID)
        try await stack.writer.markRunning(retry)
        gate.arm()
        do { _ = try await stack.writer.finish(retry, text: "Replacement words"); XCTFail("Expected database failure") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let afterFailure = try await stack.writer.transcripts(noteID: asset.noteID)
        XCTAssertEqual(afterFailure.first?.text, "Original final words")
        XCTAssertEqual(afterFailure.first?.status, .running)
        let oldMatch = try await stack.writer.matchingNoteIDs("original final")
        XCTAssertEqual(oldMatch, [asset.noteID])
        try await stack.writer.fail(retry, reason: .recognizerFailed)
        let third = try await begin(stack.writer, asset)
        try await stack.writer.markRunning(third)
        _ = try await stack.writer.finish(third, text: "Replacement words")
        try await close(stack)
    }

    func testCancelledOldAttemptCannotOverwriteNewerSuccess() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let old = try await begin(stack.writer, asset)
        try await stack.writer.markRunning(old)
        try await stack.writer.fail(old, reason: .cancelled)
        let newer = try await begin(stack.writer, asset)
        try await stack.writer.markRunning(newer)
        _ = try await stack.writer.finish(newer, text: "New result")
        do { _ = try await stack.writer.finish(old, text: "Late old result"); XCTFail("Stale result accepted") }
        catch { XCTAssertEqual(error as? NoteStoreError, .conflict) }
        let values = try await stack.writer.transcripts(noteID: asset.noteID)
        XCTAssertEqual(values.count, 1)
        XCTAssertEqual(values.first?.text, "New result")
        try await close(stack)
    }

    func testRelaunchRecoversPendingAndRunningWithoutErasingSavedText() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let first = try await begin(stack.writer, asset)
        try await stack.writer.markRunning(first)
        _ = try await stack.writer.finish(first, text: "Keep these words")
        _ = try await begin(stack.writer, asset) // pending retry retains committed text
        let second = try await begin(stack.writer, asset, engine: "fixture.second")
        try await stack.writer.markRunning(second)
        try await close(stack)
        let reopened = try await open(root)
        let recovered = try await reopened.writer.recoverInterrupted()
        XCTAssertEqual(recovered, 2)
        let repeated = try await reopened.writer.recoverInterrupted()
        XCTAssertEqual(repeated, 0)
        let values = try await reopened.writer.transcripts(noteID: asset.noteID)
        XCTAssertTrue(values.allSatisfy { $0.status == .failed && $0.failure == .interrupted })
        XCTAssertEqual(values.first(where: { $0.id == first.transcriptID })?.text, "Keep these words")
        try await close(reopened)
    }

    func testChangedAudioCannotReceiveTranscriptAndOriginalRecordRemains() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let attempt = try await begin(stack.writer, asset)
        try await stack.writer.markRunning(attempt)
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let url = try await vault.verifiedURL(asset)
        var bytes = try Data(contentsOf: url)
        bytes[bytes.count / 2] ^= 1
        try bytes.write(to: url)
        do { _ = try await stack.writer.finish(attempt, text: "Do not save"); XCTFail("Changed source accepted") } catch { }
        let values = try await stack.writer.transcripts(noteID: asset.noteID)
        XCTAssertFalse(try XCTUnwrap(values.first).hasSavedText)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        try await close(stack)
    }

    func testModelIsInstalledOnlyOnRequestAndThenReady() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let engine = InstallableFixtureTranscriber()
        let service = TranscriptionService(engine: engine, persistence: stack.writer,
            vault: AudioVault(root: root.appendingPathComponent("Audio")))
        let before = await service.availability()
        XCTAssertEqual(before, .unavailable(.assetsMissing))
        do { _ = try await service.run(asset: asset); XCTFail("Ran without a model") }
        catch { XCTAssertEqual(error as? TranscriptionFailure, .assetsMissing) }
        let untouched = await engine.installRequests
        XCTAssertEqual(untouched, 0) // Checking readiness and running never start a download.
        let after = try await service.installModel()
        XCTAssertEqual(after, .ready(locale: "en-IN"))
        let requests = await engine.installRequests
        XCTAssertEqual(requests, 1)
        let transcript = try await service.run(asset: asset)
        XCTAssertTrue(transcript.hasSavedText)
        try await close(stack)
    }

    func testUnavailableEngineCreatesNoJobOrPretendTranscript() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let service = TranscriptionService(engine: FixtureTranscriber(availability: .unavailable(.assetsMissing)),
            persistence: stack.writer, vault: AudioVault(root: root.appendingPathComponent("Audio")))
        do { _ = try await service.run(asset: asset); XCTFail("Unavailable engine ran") }
        catch { XCTAssertEqual(error as? TranscriptionFailure, .assetsMissing) }
        let values = try await stack.writer.transcripts(noteID: asset.noteID)
        XCTAssertTrue(values.isEmpty)
        try await close(stack)
    }

    func testFixtureServicePersistsResultAndEmptySpeechFailsHonestly() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let success = TranscriptionService(engine: FixtureTranscriber(text: "Generated reference words"), persistence: stack.writer, vault: vault)
        let result = try await success.run(asset: asset)
        XCTAssertEqual(result.engine, "fixture.generated")
        let empty = TranscriptionService(engine: FixtureTranscriber(text: " \n "), persistence: stack.writer, vault: vault)
        do { _ = try await empty.run(asset: asset); XCTFail("Silence reported as success") }
        catch { XCTAssertEqual(error as? TranscriptionFailure, .noSpeech) }
        let values = try await stack.writer.transcripts(noteID: asset.noteID)
        XCTAssertEqual(values.first?.text, result.text)
        XCTAssertEqual(values.first?.status, .failed)
        try await close(stack)
    }

    func testOversizedResultIsRejectedWithoutSavingText() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let service = TranscriptionService(engine: FixtureTranscriber(text: String(repeating: "a", count: Transcript.maximumTextBytes + 1)),
            persistence: stack.writer, vault: AudioVault(root: root.appendingPathComponent("Audio")))
        do { _ = try await service.run(asset: asset); XCTFail("Oversized text accepted") }
        catch { XCTAssertEqual(error as? TranscriptionFailure, .tooLong) }
        let values = try await stack.writer.transcripts(noteID: asset.noteID)
        XCTAssertFalse(try XCTUnwrap(values.first).hasSavedText)
        try await close(stack)
    }

    func testServiceCancellationAndBusyGuardLeaveRetryableState() async throws {
        let root = try root(), asset = try await recording(root), stack = try await open(root)
        let entered = AsyncStream<Void>.makeStream()
        let engine = BlockingFixtureTranscriber(entered: entered.continuation)
        let service = TranscriptionService(engine: engine, persistence: stack.writer, vault: AudioVault(root: root.appendingPathComponent("Audio")))
        let task = Task {
            do { return try await service.run(asset: asset) }
            catch { entered.continuation.finish(); throw error }
        }
        for await _ in entered.stream { break }
        do { _ = try await service.run(asset: asset); XCTFail("Parallel job accepted") }
        catch { XCTAssertEqual(error as? TranscriptionFailure, .busy) }
        await service.cancel()
        do { _ = try await task.value; XCTFail("Cancelled job succeeded") }
        catch { XCTAssertEqual(error as? TranscriptionFailure, .cancelled) }
        let values = try await stack.writer.transcripts(noteID: asset.noteID)
        XCTAssertEqual(values.first?.failure, .cancelled)
        XCTAssertFalse(try XCTUnwrap(values.first).hasSavedText)
        try await close(stack)
    }

    func testV1ThroughV5MigrateToCurrentModelWithoutChangingNoteFields() async throws {
        for version in 1...5 {
            // Store model versions and individual note schema versions evolve separately.
            let noteVersion = Int64(min(version, 3))
            let root = try root(), legacy = try await open(root, version: version)
            let id = UUID(), date = Date(timeIntervalSince1970: 1700000000)
            let text = "  Café\nमराठी 🧠 https://example.com/A%20B  "
            try await legacy.context.perform {
                let note = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: legacy.context)
                let fields: [String: Any] = ["id": id, "title": "", "content": text, "capturedText": text,
                    "sourceURLsJSON": "[]", "createdAt": date, "updatedAt": date,
                    "captureMethod": "text", "sourcePlatform": "iOS", "revision": Int64(9), "schemaVersion": noteVersion]
                for (key, value) in fields { note.setValue(value, forKey: key) }
                if version >= 2 { note.setValue("original-capture-digest", forKey: "capturePayloadDigest") }
                try legacy.context.save()
            }
            try await close(legacy)
            let migrated = try await open(root)
            let transcriptCount = try await migrated.writer.transcripts(noteID: id).count
            XCTAssertEqual(transcriptCount, 0)
            try await close(migrated)
            let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
            let values = try await repo.notes()
            let note = try XCTUnwrap(values.first)
            XCTAssertEqual(note.id, id)
            XCTAssertEqual(note.title, "")
            XCTAssertEqual(note.content, text)
            XCTAssertEqual(note.capturedText, text)
            XCTAssertEqual(note.createdAt, date)
            XCTAssertEqual(note.updatedAt, date)
            XCTAssertEqual(note.revision, 9)
            XCTAssertEqual(note.schemaVersion, noteVersion)
            XCTAssertFalse(note.isPinned)
            XCTAssertEqual(note.capturePayloadDigest, version >= 2 ? "original-capture-digest" : nil)
            try await repo.close()
        }
    }

    func testAppleSimulatorReadinessDoesNotPretendToTranscribe() async throws {
        #if targetEnvironment(simulator)
        let engine = AppleTranscriptionEngine()
        let availability = await engine.availability(requestedLocale: "en-IN")
        XCTAssertEqual(availability, .unavailable(.unsupportedDevice))
        #endif
    }

    func testFiledV5AudioAndTranscriptSurviveV6Pinning() async throws {
        let root = try root(), vault = AudioVault(root: root.appendingPathComponent("Audio"))
        let draft = try await vault.begin()
        try AudioStorageTests.fixture(at: await vault.recordingURL(draft))
        let finished = try await vault.finish(draft)
        let published = try await vault.publish(finished, title: "Legacy voice")
        let asset = try XCTUnwrap(published.asset)
        let file = try await vault.verifiedURL(asset)
        let bytes = try Data(contentsOf: file)
        let old = try await open(root, version: 3)
        try await old.context.perform {
            let note = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: old.context)
            let fields: [String: Any] = ["id": asset.noteID, "title": "Legacy voice", "content": "", "capturedText": "",
                "sourceURLsJSON": "[]", "createdAt": asset.createdAt, "updatedAt": asset.createdAt,
                "captureMethod": "voice", "sourcePlatform": "iOS", "revision": Int64(1), "schemaVersion": Int64(3)]
            for (key, value) in fields { note.setValue(value, forKey: key) }
            let audio = NSEntityDescription.insertNewObject(forEntityName: "AudioAsset", into: old.context)
            let metadata: [String: Any] = ["id": asset.id, "noteID": asset.noteID, "relativePath": asset.relativePath,
                "createdAt": asset.createdAt, "duration": asset.duration, "codec": asset.codec,
                "sampleRate": asset.sampleRate, "channels": Int64(asset.channels), "byteCount": asset.byteCount, "checksum": asset.checksum]
            for (key, value) in metadata { audio.setValue(value, forKey: key) }
            note.setValue(audio, forKey: "audio")
            try old.context.save()
        }
        try await close(old)
        let migrated = try await open(root, version: 5)
        let attempt = try await begin(migrated.writer, asset)
        try await migrated.writer.markRunning(attempt)
        let saved = try await migrated.writer.finish(attempt, text: "Generated migration fixture")
        let textID = UUID()
        try await migrated.context.perform {
            let note = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: migrated.context)
            let fields: [String: Any] = ["id": textID, "title": "Legacy text", "content": "Preserve café",
                "capturedText": "Preserve café", "sourceURLsJSON": "[]", "createdAt": Date(),
                "updatedAt": Date(), "captureMethod": "text", "sourcePlatform": "iOS",
                "revision": Int64(1), "schemaVersion": Int64(1)]
            for (key, value) in fields { note.setValue(value, forKey: key) }
            try migrated.context.save()
        }
        let areaWriter = AreaPersistence(context: migrated.context, beforeCommit: nil)
        let initialAreas = try await areaWriter.load(legacy: nil)
        let workID = try XCTUnwrap(initialAreas.areas.first?.id)
        _ = try await areaWriter.assign(noteID: asset.noteID, areaIDs: [workID])
        try await close(migrated)
        let repo = try await NoteRepository.open(at: root.appendingPathComponent("Library.sqlite"))
        let notes = try await repo.notes()
        XCTAssertEqual(notes.first(where: { $0.id == textID })?.content, "Preserve café")
        XCTAssertTrue(notes.allSatisfy { !$0.isPinned })
        let pin = try await repo.setPinned(id: asset.noteID, isPinned: true)
        XCTAssertTrue(pin.isPinned)
        XCTAssertEqual(pin.audio, asset)
        let migratedAreas = try await repo.areaPersistence.load(legacy: nil)
        XCTAssertEqual(migratedAreas.areas, initialAreas.areas)
        XCTAssertEqual(migratedAreas.memberships[asset.noteID], [workID])
        let voice = try await repo.notes(matching: "migration fixture")
        XCTAssertEqual(voice.first?.audio, asset)
        XCTAssertEqual(voice.first?.title, "Legacy voice")
        let transcripts = try await repo.transcriptPersistence.transcripts(noteID: asset.noteID)
        XCTAssertEqual(transcripts, [saved])
        XCTAssertEqual(try Data(contentsOf: file), bytes)
        try await repo.close()
    }
}

private actor InstallableFixtureTranscriber: TranscriptionEngine {
    nonisolated let identifier = "fixture.installable"
    private var installed = false
    private(set) var installRequests = 0
    func availability(requestedLocale: String) async -> TranscriptionAvailability {
        installed ? .ready(locale: requestedLocale) : .unavailable(.assetsMissing)
    }
    func transcribe(file: URL, locale: String) async throws -> String { "Generated fixture text" }
    func installAssets(requestedLocale: String) async throws { installRequests += 1; installed = true }
}

private struct FixtureTranscriber: TranscriptionEngine {
    let identifier = "fixture.generated"
    var availability: TranscriptionAvailability = .ready(locale: "en-IN")
    var text: String = "Generated fixture text"
    func availability(requestedLocale: String) async -> TranscriptionAvailability { availability }
    func transcribe(file: URL, locale: String) async throws -> String { text }
}

private actor BlockingFixtureTranscriber: TranscriptionEngine {
    nonisolated let identifier = "fixture.blocking"
    let entered: AsyncStream<Void>.Continuation
    init(entered: AsyncStream<Void>.Continuation) { self.entered = entered }
    func availability(requestedLocale: String) async -> TranscriptionAvailability { .ready(locale: "en-IN") }
    func transcribe(file: URL, locale: String) async throws -> String {
        entered.yield(())
        entered.finish()
        try await Task.sleep(for: .seconds(60))
        return "Never commit cancelled output"
    }
}

private final class TranscriptFaultGate: @unchecked Sendable {
    private let lock = NSLock()
    private var armed = false
    func arm() { lock.lock(); armed = true; lock.unlock() }
    func check() throws {
        lock.lock(); defer { lock.unlock() }
        if armed { armed = false; throw NoteStoreError.saveFailed }
    }
}
