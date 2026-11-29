import XCTest
@testable import MyBrainApp

@MainActor
final class BackupControlsTests: XCTestCase {
    private struct Fixture {
        let root: URL
        let repository: NoteRepository
        let defaults: UserDefaults
        let scope: String
        let shelf: BackupShelf
        let model: BackupModel
        let selected: URL
        let note: Note
        let audio: AudioAsset?
    }
    private func fixture(audio: Bool = false) async throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("BackupControls-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        let selected = root.appendingPathComponent("Selected")
        try FileManager.default.createDirectory(at: selected, withIntermediateDirectories: false)
        let scope = UUID().uuidString, suite = "BackupControls." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let repository = try await NoteRepository.open(at: root.appendingPathComponent("Source/Library.sqlite"))
        _ = try await repository.areaPersistence.load(legacy: nil)
        let note = try await repository.save(id: UUID(), title: "Saved reference", content: "Café 🧠 exact text", expectedRevision: nil)
        _ = try await repository.setPinned(id: note.id, isPinned: true)
        _ = try await repository.areaPersistence.assign(noteID: note.id, areaIDs: ["initial-lavender"])
        var asset: AudioAsset?
        if audio {
            let draft = try await repository.audioVault.begin()
            try AudioStorageTests.fixture(at: await repository.audioVault.recordingURL(draft))
            let finished = try await repository.audioVault.finish(draft)
            let published = try await repository.audioVault.publish(finished, title: "Synthetic audio")
            let value = try XCTUnwrap(published.asset)
            _ = try await repository.saveRecording(value, title: "Synthetic audio")
            try await repository.audioVault.acknowledge(published)
            let attempt = try await repository.transcriptPersistence.begin(asset: value, locale: "en-IN", engine: "fixture.controls", runtimeVersion: "fixture-1")
            try await repository.transcriptPersistence.markRunning(attempt)
            _ = try await repository.transcriptPersistence.finish(attempt, text: "Synthetic folder-transfer transcript 🧠")
            asset = value
        }
        let shelf = BackupShelf(scope: scope, root: root.appendingPathComponent("Recovered"))
        let model = BackupModel(scope: scope, defaults: defaults, locations: shelf) { url in
            try await LocalBackup.export(repository, libraryID: BackupPreferences.libraryID(scope: scope, defaults: defaults), to: url)
        }
        return Fixture(root: root, repository: repository, defaults: defaults, scope: scope, shelf: shelf, model: model, selected: selected, note: note, audio: asset)
    }
    private func backup(_ f: Fixture) async throws -> URL {
        await f.model.export(to: f.selected)
        XCTAssertNil(f.model.error)
        let name = try XCTUnwrap(f.model.lastExport?.folderName)
        return f.selected.appendingPathComponent(name)
    }

    func testSelectedFolderExportStableIdentityHistoryAndFreshRestoreSurviveReopen() async throws {
        let f = try await fixture(audio: true)
        let sourceID = try BackupPreferences.libraryID(scope: f.scope, defaults: f.defaults)
        let folder = try await backup(f)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("complete.json").path))
        _ = try await f.repository.save(id: f.note.id, title: "Newer active title", content: "Keep my current edits", expectedRevision: f.note.revision)
        await f.model.restore(from: folder)
        XCTAssertNil(f.model.error)
        XCTAssertEqual(f.model.recovered.count, 1)
        let copy = try XCTUnwrap(f.model.recovered.first)
        XCTAssertEqual(copy.receipt.libraryID, sourceID)
        let repo = try await NoteRepository.open(at: copy.directory.appendingPathComponent("Library.sqlite"))
        let notes = try await repo.notes()
        XCTAssertEqual(notes.first(where: { $0.id == f.note.id })?.title, f.note.title)
        XCTAssertEqual(notes.first(where: { $0.id == f.note.id })?.isPinned, true)
        let audio = try XCTUnwrap(f.audio)
        let restoredBytes = try Data(contentsOf: await repo.audioVault.verifiedURL(audio))
        let sourceBytes = try Data(contentsOf: await f.repository.audioVault.verifiedURL(audio))
        XCTAssertEqual(restoredBytes, sourceBytes)
        let transcripts = try await repo.transcriptPersistence.transcripts(noteID: audio.noteID)
        XCTAssertEqual(transcripts.first?.text, "Synthetic folder-transfer transcript 🧠")
        let areas = try await repo.areaPersistence.load(legacy: nil)
        XCTAssertEqual(areas.memberships[f.note.id], ["initial-lavender"])
        try await repo.close()
        let reopened = BackupModel(scope: f.scope, defaults: f.defaults, locations: f.shelf) { _ in throw PortableError.invalidSnapshot }
        await reopened.load()
        XCTAssertEqual(reopened.lastExport?.folderName, folder.lastPathComponent)
        XCTAssertEqual(reopened.recovered.count, 1)
        XCTAssertEqual(try BackupPreferences.libraryID(scope: f.scope, defaults: f.defaults), sourceID)
        let active = try await f.repository.notes()
        XCTAssertEqual(active.first(where: { $0.id == f.note.id })?.title, "Newer active title")
        try await f.repository.close()
    }

    func testTransferNeverOverwritesOrFollowsSymlinkAndKeepsUnrelatedFiles() async throws {
        let f = try await fixture(), source = try await backup(f)
        let transfer = BackupFolderTransfer()
        do { _ = try await transfer.deliver(source, into: source, name: "Nested"); XCTFail("Changed an immutable snapshot") }
        catch BackupAccessError.snapshotDestination {}
        let sentinel = f.selected.appendingPathComponent("keep.md"), bytes = Data("Keep this file".utf8)
        try bytes.write(to: sentinel)
        _ = try await transfer.deliver(source, into: f.selected, name: "Another")
        do { _ = try await transfer.deliver(source, into: f.selected, name: "Another"); XCTFail("Overwrote a folder") }
        catch PortableError.destinationExists {}
        let note = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: source.appendingPathComponent("Notes"), includingPropertiesForKeys: nil).first)
        let outside = f.root.appendingPathComponent("outside.md")
        try Data(contentsOf: note).write(to: outside)
        try FileManager.default.removeItem(at: note)
        try FileManager.default.createSymbolicLink(at: note, withDestinationURL: outside)
        let incoming = f.root.appendingPathComponent("Incoming")
        do { _ = try await transfer.receive(source, into: incoming); XCTFail("Followed a symbolic link") } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: incoming.path))
        XCTAssertEqual(try Data(contentsOf: sentinel), bytes)
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: f.root.path).contains { $0.hasPrefix(".jot-folder-") })
        try await f.repository.close()
    }

    func testFailedTransferAndCancelledSelectionKeepLastSuccessfulExportAndActiveLibrary() async throws {
        let f = try await fixture(), source = try await backup(f)
        let last = try XCTUnwrap(f.model.lastExport?.folderName)
        f.model.cancelled()
        XCTAssertEqual(f.model.message, "Folder selection cancelled.")
        XCTAssertNil(f.model.error)
        await f.model.export(to: f.root.appendingPathComponent("Missing-folder"))
        XCTAssertNotNil(f.model.error)
        XCTAssertEqual(f.model.lastExport?.folderName, last)
        f.model.cancelled()
        XCTAssertNil(f.model.error)
        XCTAssertEqual(f.model.lastExport?.folderName, last)
        try Data("corrupt".utf8).write(to: source.appendingPathComponent("manifest.json"))
        await f.model.restore(from: source)
        XCTAssertNotNil(f.model.error)
        XCTAssertTrue(f.model.recovered.isEmpty)
        let notes = try await f.repository.notes()
        XCTAssertEqual(notes.first?.content, f.note.content)
        XCTAssertFalse(f.model.busy)
        try await f.repository.close()
    }

    func testBusyOperationDoesNotStartSecondExport() async throws {
        let f = try await fixture()
        let started = expectation(description: "Export paused")
        var continuation: CheckedContinuation<Void, Never>?
        var count = 0
        let model = BackupModel(scope: f.scope, defaults: f.defaults, locations: f.shelf) { url in
            count += 1
            await withCheckedContinuation { value in continuation = value; started.fulfill() }
            return try await LocalBackup.export(f.repository, libraryID: UUID(), to: url)
        }
        let task = Task { await model.export(to: f.selected) }
        await fulfillment(of: [started], timeout: 5)
        XCTAssertTrue(model.busy)
        await model.export(to: f.selected)
        XCTAssertEqual(count, 1)
        continuation?.resume()
        await task.value
        XCTAssertFalse(model.busy)
        XCTAssertNil(model.error)
        try await f.repository.close()
    }

    func testUnreadableRecoveredCopyDoesNotHideOtherCopiesOrDeleteFiles() async throws {
        let f = try await fixture(), source = try await backup(f)
        await f.model.restore(from: source)
        await f.model.restore(from: source)
        XCTAssertEqual(f.model.recovered.count, 2)
        let bad = try XCTUnwrap(f.model.recovered.first)
        let receipt = bad.directory.appendingPathComponent("restore-source.json")
        try Data("broken receipt".utf8).write(to: receipt)
        await f.model.load()
        XCTAssertEqual(f.model.recovered.count, 1)
        XCTAssertEqual(f.model.unavailableRecovered, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: bad.directory.appendingPathComponent("Library.sqlite").path))
        try await f.repository.close()
    }

    func testInvalidLibraryIdentityIsNotSilentlyRegenerated() async throws {
        let f = try await fixture()
        let key = "backup.library-id.v1." + f.scope
        f.defaults.set("not-an-id", forKey: key)
        XCTAssertThrowsError(try BackupPreferences.libraryID(scope: f.scope, defaults: f.defaults))
        XCTAssertEqual(f.defaults.string(forKey: key), "not-an-id")
        try await f.repository.close()
    }
}
