import CoreData
import UniformTypeIdentifiers
import XCTest
@testable import MyBrainApp

@MainActor
final class ShareCaptureTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MyBrainShareTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: url) }
        return url
    }

    private func open(_ url: URL, failure: (@Sendable () throws -> Void)? = nil) async throws -> NoteRepository {
        let repo = try await NoteRepository.open(at: url, beforeCommit: failure)
        addTeardownBlock { try await repo.close() }
        return repo
    }

    func testV1LibraryMigratesWithoutChangingExistingNote() async throws {
        let directory = try temporaryDirectory()
        let url = directory.appendingPathComponent("Library.sqlite")
        let compiled = try XCTUnwrap(Bundle(for: NoteRepository.self).url(forResource: "MyBrainModel", withExtension: "momd"))
        let model = try XCTUnwrap(NSManagedObjectModel(contentsOf: compiled.appendingPathComponent("MyBrainModelV1.mom")))
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let persistent = try coordinator.addPersistentStore(type: .sqlite, at: url)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let text = "  café, नमस्ते\nhttps://example.com/A%20B?X=1#Case  "
        let fields: [String: Any] = ["id": id, "title": "Before migration", "content": text,
            "capturedText": "Original before manual edit", "sourceURLsJSON": "[]", "createdAt": date,
            "updatedAt": date.addingTimeInterval(10), "captureMethod": "text", "sourcePlatform": "iOS",
            "revision": Int64(3), "schemaVersion": Int64(1)]
        let object = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: context)
        for (key, value) in fields { object.setValue(value, forKey: key) }
        try context.save()
        context.reset()
        try coordinator.remove(persistent)
        let repo = try await open(url)
        let notes = try await repo.notes()
        let note = try XCTUnwrap(notes.first)
        XCTAssertEqual(notes.count, 1)
        XCTAssertEqual(note.id, id)
        XCTAssertEqual(note.content, text)
        XCTAssertEqual(note.title, "Before migration")
        XCTAssertEqual(note.capturedText, "Original before manual edit")
        XCTAssertEqual(note.createdAt, date)
        XCTAssertEqual(note.updatedAt, date.addingTimeInterval(10))
        XCTAssertEqual(note.revision, 3)
        XCTAssertEqual(note.schemaVersion, 1)
        XCTAssertNil(note.capturePayloadDigest)
        try await repo.close()
        let reopened = try await open(url)
        let restored = try await reopened.notes()
        XCTAssertEqual(restored, [note])
    }

    func testDurableInboxAndImportReplayDoNotOverwriteManualEdit() async throws {
        let directory = try temporaryDirectory()
        let inbox = CaptureInbox(directory: directory.appendingPathComponent("Inbox"))
        let payload = CapturePayload(sourceText: "  Exact café\nSecond line  ", sourceURLs: ["https://example.com/A%20B?x=1#Keep"], title: "Shared note")
        let envelope = try CaptureEnvelope(payload: payload)
        let name = payload.id.uuidString + ".json"
        try await inbox.enqueue(envelope)
        try await inbox.enqueue(envelope)
        let names = try await inbox.names()
        XCTAssertEqual(names, [name])
        let freshInbox = CaptureInbox(directory: directory.appendingPathComponent("Inbox"))
        let read = try await freshInbox.read(name: name)
        XCTAssertEqual(read, envelope)
        let repo = try await open(directory.appendingPathComponent("Library.sqlite"))
        let imported = try await repo.importCapture(read)
        XCTAssertEqual(imported.capturedText, payload.sourceText)
        XCTAssertEqual(imported.sourceURLs, payload.sourceURLs)
        XCTAssertEqual(imported.captureMethod, "shareSheet")
        XCTAssertEqual(imported.capturePayloadDigest, envelope.digest)
        let edited = try await repo.save(id: imported.id, title: "Manual title", content: "Manual edit", expectedRevision: 1)
        // Simulates death after database commit but before queue cleanup.
        let replay = try await repo.importCapture(read)
        XCTAssertEqual(replay, edited)
        try await freshInbox.acknowledge(name: name, digest: envelope.digest)
        let remaining = try await freshInbox.names()
        XCTAssertTrue(remaining.isEmpty)
        let notes = try await repo.notes()
        XCTAssertEqual(notes, [edited])
    }

    func testConflictingReplayIsRejectedByBothInboxAndRepository() async throws {
        let directory = try temporaryDirectory()
        let inbox = CaptureInbox(directory: directory.appendingPathComponent("Inbox"))
        let original = CapturePayload(sourceText: "Original", sourceURLs: [])
        let first = try CaptureEnvelope(payload: original)
        let changed = try CaptureEnvelope(payload: CapturePayload(id: original.id, capturedAt: original.capturedAt,
            sourceText: "Different", sourceURLs: [], title: "Changed"))
        try await inbox.enqueue(first)
        do { try await inbox.enqueue(changed); XCTFail("Must not replace committed payload") }
        catch { XCTAssertEqual(error as? CaptureError, .conflict) }
        let repo = try await open(directory.appendingPathComponent("Library.sqlite"))
        let note = try await repo.importCapture(first)
        do { _ = try await repo.importCapture(changed); XCTFail("Must not overwrite existing capture") }
        catch { XCTAssertEqual(error as? CaptureError, .conflict) }
        let notes = try await repo.notes()
        XCTAssertEqual(notes, [note])
        let kept = try await inbox.read(name: original.id.uuidString + ".json")
        XCTAssertEqual(kept, first)
    }

    func testFailedImportKeepsCaptureForRetry() async throws {
        let directory = try temporaryDirectory()
        let inbox = CaptureInbox(directory: directory.appendingPathComponent("Inbox"))
        let envelope = try CaptureEnvelope(payload: CapturePayload(sourceText: "Keep this capture", sourceURLs: []))
        try await inbox.enqueue(envelope)
        let fault = FailOnce()
        let repo = try await open(directory.appendingPathComponent("Library.sqlite"), failure: { try fault.check() })
        do { _ = try await repo.importCapture(envelope); XCTFail("Injected save failure") }
        catch { XCTAssertEqual(error as? NoteStoreError, .saveFailed) }
        let empty = try await repo.notes()
        XCTAssertTrue(empty.isEmpty)
        let names = try await inbox.names()
        XCTAssertEqual(names.count, 1)
        _ = try await repo.importCapture(envelope)
        let notes = try await repo.notes()
        XCTAssertEqual(notes.count, 1)
    }

    func testConcurrentWritersProduceOnlyCompleteCaptures() async throws {
        let directory = try temporaryDirectory()
        let first = CaptureInbox(directory: directory.appendingPathComponent("Inbox"))
        let second = CaptureInbox(directory: directory.appendingPathComponent("Inbox"))
        let envelopes = try (0..<12).map { try CaptureEnvelope(payload: CapturePayload(sourceText: "Capture \($0)", sourceURLs: [])) }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for (index, capture) in envelopes.enumerated() {
                group.addTask { try await (index.isMultiple(of: 2) ? first : second).enqueue(capture) }
            }
            try await group.waitForAll()
        }
        let names = try await first.names()
        XCTAssertEqual(names.count, envelopes.count)
        for envelope in envelopes {
            let saved = try await second.read(name: envelope.payload.id.uuidString + ".json")
            XCTAssertEqual(saved, envelope)
        }
    }

    func testCorruptOversizeAndSymlinkEntriesStayUnacknowledged() async throws {
        let directory = try temporaryDirectory()
        let inboxURL = directory.appendingPathComponent("Inbox")
        let inbox = CaptureInbox(directory: inboxURL)
        _ = try await inbox.names()
        let name = UUID().uuidString + ".json"
        let file = inboxURL.appendingPathComponent(name)
        try Data("Partial JSON".utf8).write(to: file)
        do { _ = try await inbox.read(name: name); XCTFail("Partial file must be rejected") }
        catch { XCTAssertEqual(error as? CaptureError, .invalidData) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        let largeName = UUID().uuidString + ".json"
        try Data(repeating: 65, count: CaptureEnvelope.maximumBytes + 1).write(to: inboxURL.appendingPathComponent(largeName))
        do { _ = try await inbox.read(name: largeName); XCTFail("Oversize file must be rejected before decode") }
        catch { XCTAssertEqual(error as? CaptureError, .tooLarge) }
        let target = directory.appendingPathComponent("ExternalFixture")
        let bytes = Data("Do not follow me".utf8)
        try bytes.write(to: target)
        let linkName = UUID().uuidString + ".json"
        try FileManager.default.createSymbolicLink(at: inboxURL.appendingPathComponent(linkName), withDestinationURL: target)
        do { _ = try await inbox.read(name: linkName); XCTFail("Symlink must be rejected") }
        catch { XCTAssertEqual(error as? CaptureError, .invalidData) }
        XCTAssertEqual(try Data(contentsOf: target), bytes)
        do { _ = try await inbox.read(name: "../ExternalFixture"); XCTFail("Unexpected filename must be rejected") }
        catch { XCTAssertEqual(error as? CaptureError, .invalidData) }
    }

    func testEnvelopeValidationAndProviderRepresentations() async throws {
        let url = "https://example.com/A%20B?x=1&y=%2F#Case"
        let text = "  Keep café\nOriginal text  "
        let textProvider = NSItemProvider(item: text as NSString, typeIdentifier: UTType.plainText.identifier)
        let urlProvider = NSItemProvider(item: url as NSString, typeIdentifier: UTType.url.identifier)
        let input = try await SharePayloadLoader.load([textProvider, urlProvider])
        XCTAssertEqual(input.text, text)
        XCTAssertEqual(input.urls, [url])
        let alternative = NSItemProvider(item: url as NSString, typeIdentifier: UTType.url.identifier)
        alternative.registerDataRepresentation(forTypeIdentifier: UTType.plainText.identifier, visibility: .all) { completion in
            completion(Data(url.utf8), nil)
            return nil
        }
        let urlOnly = try await SharePayloadLoader.load([alternative])
        XCTAssertEqual(urlOnly, SharedInput(text: "", urls: [url]))
        let image = NSItemProvider(item: Data() as NSData, typeIdentifier: UTType.png.identifier)
        do { _ = try await SharePayloadLoader.load([textProvider, image]); XCTFail("Do not partially accept text and drop an image") }
        catch { XCTAssertEqual(error as? CaptureError, .unsupported) }
        let envelope = try CaptureEnvelope(payload: CapturePayload(sourceText: input.text, sourceURLs: input.urls))
        XCTAssertEqual(try CaptureEnvelope.decode(envelope.encoded()), envelope)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: envelope.encoded()) as? [String: Any])
        var payload = try XCTUnwrap(json["payload"] as? [String: Any])
        payload["version"] = 99
        json["payload"] = payload
        XCTAssertThrowsError(try CaptureEnvelope.decode(JSONSerialization.data(withJSONObject: json))) {
            XCTAssertEqual($0 as? CaptureError, .unsupportedVersion)
        }
        json["payload"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(envelope.payload))
        json["digest"] = "tampered"
        XCTAssertThrowsError(try CaptureEnvelope.decode(JSONSerialization.data(withJSONObject: json))) {
            XCTAssertEqual($0 as? CaptureError, .invalidData)
        }
        XCTAssertThrowsError(try CaptureEnvelope(payload: CapturePayload(sourceText: "", sourceURLs: ["file:///private/fixture"])))
        XCTAssertThrowsError(try CaptureEnvelope(payload: CapturePayload(sourceText: String(repeating: "x", count: 1_048_577), sourceURLs: [])))
        let fileProvider = NSItemProvider(item: Data() as NSData, typeIdentifier: UTType.pdf.identifier)
        do { _ = try await SharePayloadLoader.load([fileProvider]); XCTFail("Unsupported file must not be silently dropped") }
        catch { XCTAssertEqual(error as? CaptureError, .unsupported) }
    }
}
