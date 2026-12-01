import CryptoKit
import XCTest
@testable import MyBrainApp

@MainActor
final class LocalBackupTests: XCTestCase {
    private struct Fixture {
        var root: URL
        var repository: NoteRepository
        var libraryID: UUID
        var note: Note
        var audio: AudioAsset?
    }
    private enum Failure: Error { case injected }

    private func directory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JotBackupTests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: root) }
        return root
    }
    private func fixture(audio: Bool = true) async throws -> Fixture {
        let root = try directory()
        let source = root.appendingPathComponent("Source")
        let repository = try await NoteRepository.open(at: source.appendingPathComponent("Library.sqlite"))
        let areas = [AreaPreference(id: "custom-work", name: "Projects", swatch: .coral),
                     AreaPreference(id: "initial-mint", name: "Fitness", swatch: .mint)]
        _ = try await repository.areaPersistence.load(legacy: JSONEncoder().encode(areas))
        let original = try await repository.save(id: UUID(), title: "", content: "  Café 🧠\nhttps://example.com/A%20B?x=1&y=%2F#Case  ", expectedRevision: nil)
        var note = try await repository.save(id: original.id, title: "", content: original.content + "\nEdited", expectedRevision: original.revision)
        note = try await repository.setPinned(id: note.id, isPinned: true)
        _ = try await repository.areaPersistence.assign(noteID: note.id, areaIDs: Set(areas.map(\.id)))
        var asset: AudioAsset?
        if audio {
            let draft = try await repository.audioVault.begin()
            try AudioStorageTests.fixture(at: await repository.audioVault.recordingURL(draft))
            let finished = try await repository.audioVault.finish(draft)
            let published = try await repository.audioVault.publish(finished, title: "Audio reference")
            let value = try XCTUnwrap(published.asset)
            _ = try await repository.saveRecording(value, title: "Audio reference")
            try await repository.audioVault.acknowledge(published)
            let attempt = try await repository.transcriptPersistence.begin(asset: value, locale: "en-IN", engine: "fixture.generated", runtimeVersion: "test-1")
            try await repository.transcriptPersistence.markRunning(attempt)
            _ = try await repository.transcriptPersistence.finish(attempt, text: "  Synthetic transcript. café 🧠\n ")
            asset = value
        }
        return Fixture(root: root, repository: repository, libraryID: UUID(), note: note, audio: asset)
    }
    private func export(_ fixture: Fixture) async throws -> (URL, PortableLibrary) {
        let target = fixture.root.appendingPathComponent("Backup")
        let value = try await LocalBackup.export(fixture.repository, libraryID: fixture.libraryID, to: target)
        return (target, value)
    }
    private func noStaging(_ root: URL, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: root.path).contains { $0.hasPrefix(".jot-staging-") }, file: file, line: line)
    }
    private func equalState(_ a: PortableLibrary, _ b: PortableLibrary, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.libraryID, b.libraryID, file: file, line: line)
        XCTAssertEqual(a.notes, b.notes, file: file, line: line)
        XCTAssertEqual(a.areas, b.areas, file: file, line: line)
        XCTAssertEqual(a.memberships, b.memberships, file: file, line: line)
        XCTAssertEqual(a.transcripts, b.transcripts, file: file, line: line)
    }

    func testExportCleanRestoreRelaunchPreservesAllSavedValuesAndOriginalAudio() async throws {
        let f = try await fixture()
        let audio = try XCTUnwrap(f.audio)
        let second = try await f.repository.transcriptPersistence.begin(asset: audio, locale: "mr-IN", engine: "fixture.alternate", runtimeVersion: "test-1")
        try await f.repository.transcriptPersistence.markRunning(second)
        _ = try await f.repository.transcriptPersistence.finish(second, text: "Synthetic second-language transcript. नमस्कार")
        let (backup, expected) = try await export(f)
        XCTAssertEqual(expected.transcripts.count, 2)
        // Preserve the actual generated portable files as review evidence, using synthetic data only.
        let enumerator = FileManager.default.enumerator(at: backup, includingPropertiesForKeys: [.isRegularFileKey])!
        for case let url as URL in enumerator.allObjects {
            guard try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let relative = String(url.path.dropFirst(backup.path.count + 1))
            let type = url.pathExtension == "json" ? "public.json" : (url.pathExtension == "md" ? "net.daringfireball.markdown" : "public.mpeg-4-audio")
            let attachment = XCTAttachment(data: try Data(contentsOf: url), uniformTypeIdentifier: type)
            attachment.name = "PortableReview__" + relative.replacingOccurrences(of: "/", with: "__")
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        let original = try Data(contentsOf: await f.repository.audioVault.verifiedURL(audio))
        // Close and remove the source before restoring: no dependency on the original library.
        try await f.repository.close()
        try FileManager.default.removeItem(at: f.root.appendingPathComponent("Source"))
        let destination = f.root.appendingPathComponent("Restored")
        let receipt = try await LocalBackup.restore(from: backup, to: destination)
        XCTAssertEqual(receipt, expected)
        var reopened = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
        var actual = try await reopened.portablePersistence.snapshot(libraryID: f.libraryID)
        equalState(actual, expected)
        let restoredAudio = try Data(contentsOf: await reopened.audioVault.verifiedURL(audio))
        XCTAssertEqual(restoredAudio, original)
        XCTAssertEqual(actual.notes.first { $0.id == f.note.id }?.capturedText, "  Café 🧠\nhttps://example.com/A%20B?x=1&y=%2F#Case  ")
        XCTAssertTrue(actual.notes.first { $0.id == f.note.id }?.isPinned == true)
        let search = try await reopened.notes(matching: "Synthetic")
        XCTAssertEqual(search.map(\.id), [audio.noteID])
        try await reopened.close()
        reopened = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
        actual = try await reopened.portablePersistence.snapshot(libraryID: f.libraryID)
        equalState(actual, expected)
        try await reopened.close()
        try noStaging(f.root)
    }

    func testEmptyLibraryAndExplicitEmptyAreaCatalogRemainEmptyAfterRestore() async throws {
        let root = try directory(), id = UUID()
        let repository = try await NoteRepository.open(at: root.appendingPathComponent("Source/Library.sqlite"))
        _ = try await repository.areaPersistence.load(legacy: Data("[]".utf8))
        let backup = root.appendingPathComponent("Empty")
        let expected = try await LocalBackup.export(repository, libraryID: id, to: backup)
        let destination = root.appendingPathComponent("Restored")
        _ = try await LocalBackup.restore(from: backup, to: destination)
        let restored = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
        let areas = try await restored.areaPersistence.load(legacy: nil)
        XCTAssertTrue(areas.areas.isEmpty)
        let actual = try await restored.portablePersistence.snapshot(libraryID: id)
        equalState(actual, expected)
        try await repository.close(); try await restored.close()
    }

    func testExistingDestinationAndReplayNeverOverwriteFiles() async throws {
        let f = try await fixture(audio: false)
        let (backup, _) = try await export(f)
        let destination = f.root.appendingPathComponent("Restored")
        _ = try await LocalBackup.restore(from: backup, to: destination)
        let before = try Data(contentsOf: destination.appendingPathComponent("restore-source.json"))
        do { _ = try await LocalBackup.restore(from: backup, to: destination); XCTFail("Replay overwrote a library") }
        catch PortableError.destinationExists {}
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("restore-source.json")), before)
        let completion = try Data(contentsOf: backup.appendingPathComponent("complete.json"))
        do { _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: backup); XCTFail("Overwrote a snapshot") }
        catch PortableError.destinationExists {}
        XCTAssertEqual(try Data(contentsOf: backup.appendingPathComponent("complete.json")), completion)
        try noStaging(f.root); try await f.repository.close()
    }

    func testIncompleteAndChangedMarkdownOrAudioCannotPublishRestore() async throws {
        let f = try await fixture()
        let (backup, _) = try await export(f)
        let completion = backup.appendingPathComponent("complete.json")
        let completionData = try Data(contentsOf: completion)
        try FileManager.default.removeItem(at: completion)
        let target = f.root.appendingPathComponent("Restored")
        do { _ = try await LocalBackup.restore(from: backup, to: target); XCTFail("Accepted incomplete backup") }
        catch PortableError.incomplete {}
        try completionData.write(to: completion)
        let notes = try FileManager.default.contentsOfDirectory(at: backup.appendingPathComponent("Notes"), includingPropertiesForKeys: nil)
        let note = try XCTUnwrap(notes.first), bytes = try Data(contentsOf: note)
        try Data("Changed Markdown".utf8).write(to: note)
        do { _ = try await LocalBackup.restore(from: backup, to: target); XCTFail("Accepted changed Markdown") } catch {}
        try bytes.write(to: note)
        let audio = backup.appendingPathComponent("Attachments/" + f.audio!.id.uuidString + ".m4a")
        try Data("Corrupt audio".utf8).write(to: audio)
        do { _ = try await LocalBackup.restore(from: backup, to: target); XCTFail("Accepted corrupt audio") } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        try noStaging(f.root); try await f.repository.close()
    }

    func testSymlinkCannotReadOutsideSnapshotAndLeavesSourceUntouched() async throws {
        let f = try await fixture(audio: false)
        let (backup, _) = try await export(f)
        let note = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: backup.appendingPathComponent("Notes"), includingPropertiesForKeys: nil).first)
        let outside = f.root.appendingPathComponent("outside.md")
        let bytes = try Data(contentsOf: note)
        try bytes.write(to: outside)
        try FileManager.default.removeItem(at: note)
        try FileManager.default.createSymbolicLink(at: note, withDestinationURL: outside)
        let target = f.root.appendingPathComponent("Restored")
        do { _ = try await LocalBackup.restore(from: backup, to: target); XCTFail("Followed symlink") }
        catch PortableError.unsafePath {}
        XCTAssertEqual(try Data(contentsOf: outside), bytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        try noStaging(f.root); try await f.repository.close()
    }

    func testFailedExportAndRestoreCanRetryWithoutPublishingPartialLibrary() async throws {
        let f = try await fixture()
        let target = f.root.appendingPathComponent("Backup")
        do {
            _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: target, beforePublish: { throw Failure.injected })
            XCTFail("Failed export published")
        } catch Failure.injected {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path)); try noStaging(f.root)
        _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: target)
        let destination = f.root.appendingPathComponent("Restored")
        let failure: @Sendable () throws -> Void = { throw Failure.injected }
        for commit in [true, false] {
            do {
                _ = try await LocalBackup.restore(from: target, to: destination,
                    beforeCommit: commit ? failure : nil,
                    beforePublish: commit ? nil : failure)
                XCTFail("Failure published a library")
            } catch Failure.injected {}
            XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path)); try noStaging(f.root)
        }
        let expected = try await LocalBackup.restore(from: target, to: destination)
        let repo = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
        equalState(try await repo.portablePersistence.snapshot(libraryID: f.libraryID), expected)
        try await repo.close(); try await f.repository.close()
    }

    func testUnfinishedTranscriptionRestoresAsRetryableAndKeepsLastGoodText() async throws {
        let f = try await fixture()
        let audio = try XCTUnwrap(f.audio)
        let attempt = try await f.repository.transcriptPersistence.begin(asset: audio, locale: "en-IN", engine: "fixture.generated", runtimeVersion: "test-2")
        try await f.repository.transcriptPersistence.markRunning(attempt)
        let (backup, snapshot) = try await export(f)
        let unfinished = try XCTUnwrap(snapshot.transcripts.first)
        XCTAssertEqual(unfinished.status, .running)
        XCTAssertTrue(unfinished.hasSavedText)
        let target = f.root.appendingPathComponent("Restored")
        _ = try await LocalBackup.restore(from: backup, to: target)
        let repo = try await NoteRepository.open(at: target.appendingPathComponent("Library.sqlite"))
        let restoredTranscripts = try await repo.transcriptPersistence.transcripts(noteID: audio.noteID)
        let restored = try XCTUnwrap(restoredTranscripts.first)
        XCTAssertEqual(restored.status, .failed); XCTAssertEqual(restored.failure, .interrupted)
        XCTAssertEqual(restored.text, unfinished.text); XCTAssertEqual(restored.completedAt, unfinished.completedAt)
        XCTAssertEqual(restored.attemptID, unfinished.attemptID)
        let restoredBytes = try Data(contentsOf: await repo.audioVault.verifiedURL(audio))
        let sourceBytes = try Data(contentsOf: await f.repository.audioVault.verifiedURL(audio))
        XCTAssertEqual(restoredBytes, sourceBytes)
        try await repo.close(); try await f.repository.close()
    }

    func testRejectsUnknownFormatsDuplicateIDsAndStaleMetadataInventory() async throws {
        let f = try await fixture(audio: false)
        let (backup, snapshot) = try await export(f)
        let manifestURL = backup.appendingPathComponent("manifest.json")
        let completionURL = backup.appendingPathComponent("complete.json")
        let original = try Data(contentsOf: manifestURL)
        for mode in 0..<4 {
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
            var library = object["library"] as! [String: Any]
            if mode == 0 { library["format"] = "future.v999" }
            if mode == 1 { var notes = library["notes"] as! [[String: Any]]; notes.append(notes[0]); library["notes"] = notes }
            if mode == 2 { var notes = library["notes"] as! [[String: Any]]; notes[0]["isPinned"] = false; library["notes"] = notes }
            if mode == 3 { object["files"] = ["../outside.md": ["byteCount": 0, "sha256": String(repeating: "0", count: 64)]] }
            object["library"] = library
            let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            try data.write(to: manifestURL)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let completion: [String: Any] = ["format":"jot.snapshot.complete.v1", "snapshotID":snapshot.snapshotID.uuidString, "manifestSHA256":digest]
            try JSONSerialization.data(withJSONObject: completion).write(to: completionURL)
            let target = f.root.appendingPathComponent("Restore-\(mode)")
            do { _ = try await LocalBackup.restore(from: backup, to: target); XCTFail("Accepted invalid mode \(mode)") } catch {}
            XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        }
        try noStaging(f.root); try await f.repository.close()
    }
    func testMetadataOnlyChangesInvalidateTheFullStateFingerprint() async throws {
        let f = try await fixture(audio: false)
        let (first, _) = try await export(f)
        func hash(_ folder: URL) throws -> String {
            let object = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("manifest.json"))) as! [String: Any]
            return (object["noteStateHashes"] as! [String: String])[f.note.id.uuidString]!
        }
        let before = try hash(first)
        let unpinned = try await f.repository.setPinned(id: f.note.id, isPinned: false)
        XCTAssertEqual(unpinned.revision, f.note.revision)
        XCTAssertEqual(unpinned.updatedAt, f.note.updatedAt)
        let second = f.root.appendingPathComponent("AfterPin")
        _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: second)
        XCTAssertNotEqual(try hash(second), before)
        _ = try await f.repository.areaPersistence.assign(noteID: f.note.id, areaIDs: [])
        let third = f.root.appendingPathComponent("AfterAreas")
        _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: third)
        XCTAssertNotEqual(try hash(third), try hash(second))
        let current = try await f.repository.notes()
        XCTAssertEqual(current.first?.revision, f.note.revision)
        try await f.repository.close()
    }

    func testAreasMustBeLoadedAndMissingSourceAudioDoesNotPublish() async throws {
        let root = try directory()
        let unloaded = try await NoteRepository.open(at: root.appendingPathComponent("Unloaded/Library.sqlite"))
        do { _ = try await LocalBackup.export(unloaded, libraryID: UUID(), to: root.appendingPathComponent("MissingAreas")); XCTFail("Export lost legacy Areas") }
        catch PortableError.areasNotReady {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("MissingAreas").path))
        try await unloaded.close()
        let f = try await fixture()
        let audio = try XCTUnwrap(f.audio)
        let file = try await f.repository.audioVault.verifiedURL(audio)
        try FileManager.default.removeItem(at: file)
        let target = f.root.appendingPathComponent("Incomplete")
        do { _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: target); XCTFail("Export confirmed missing audio") } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        let notes = try await f.repository.notes()
        XCTAssertEqual(notes.count, 2)
        try noStaging(f.root); try await f.repository.close()
    }

    func testInstallRefusesNonemptyStoreWithoutChangingNotes() async throws {
        let f = try await fixture(audio: false)
        let snapshot = try await f.repository.portablePersistence.snapshot(libraryID: f.libraryID)
        do { try await f.repository.portablePersistence.install(snapshot); XCTFail("Installed into nonempty library") }
        catch PortableError.nonemptyLibrary {}
        equalState(try await f.repository.portablePersistence.snapshot(libraryID: f.libraryID), snapshot)
        try await f.repository.close()
    }

    func testVersion7BackupCarriesRecordingsMediaAndNewFieldsThroughRestore() async throws {
        let f = try await fixture()
        let first = try XCTUnwrap(f.audio)
        let second = try await ModelV7Tests.recording(f.repository.audioVault, noteID: first.noteID)
        _ = try await f.repository.appendRecording(second, toNote: first.noteID)
        let attempt = try await f.repository.transcriptPersistence.begin(asset: second, locale: "en-IN", engine: "fixture.generated", runtimeVersion: "test-1")
        try await f.repository.transcriptPersistence.markRunning(attempt)
        _ = try await f.repository.transcriptPersistence.finish(attempt, text: "Second synthetic transcript")
        let photo = try ModelV7Tests.mediaFile(f.repository.mediaVault, noteID: f.note.id, seed: "photo")
        let video = try ModelV7Tests.mediaFile(f.repository.mediaVault, noteID: f.note.id, kind: .video, seed: "video")
        _ = try await f.repository.addMedia(photo)
        _ = try await f.repository.addMedia(video)
        _ = try await f.repository.reorderMedia(noteID: f.note.id, order: [video.id, photo.id])
        let (backup, expected) = try await export(f)
        XCTAssertEqual(expected.format, "jot.snapshot.v2")
        let voice = try XCTUnwrap(expected.notes.first { $0.id == first.noteID })
        XCTAssertEqual(voice.recordings, [first, second])
        XCTAssertEqual(expected.notes.first { $0.id == f.note.id }?.media, [video, photo])
        let markdown = try String(contentsOf: XCTUnwrap(FileManager.default.contentsOfDirectory(at: backup.appendingPathComponent("Notes"), includingPropertiesForKeys: nil)
            .first { $0.lastPathComponent.contains(f.note.id.uuidString) }), encoding: .utf8)
        XCTAssertTrue(markdown.contains("![Photo](../Attachments/" + photo.id.uuidString + ".jpg)"))
        XCTAssertTrue(markdown.contains("[Video](../Attachments/" + video.id.uuidString + ".mov)"))
        let photoBytes = try Data(contentsOf: f.repository.mediaVault.url(for: photo))
        try await f.repository.close()
        try FileManager.default.removeItem(at: f.root.appendingPathComponent("Source"))

        let destination = f.root.appendingPathComponent("Restored")
        let receipt = try await LocalBackup.restore(from: backup, to: destination)
        XCTAssertEqual(receipt, expected)
        for _ in 0..<2 {
            let reopened = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
            let actual = try await reopened.portablePersistence.snapshot(libraryID: f.libraryID)
            equalState(actual, expected)
            let restored = try XCTUnwrap(actual.notes.first { $0.id == f.note.id })
            XCTAssertEqual(restored.textEditedAt, expected.notes.first { $0.id == f.note.id }?.textEditedAt)
            let photoURL = try await reopened.mediaVault.verifiedURL(photo)
            XCTAssertEqual(try Data(contentsOf: photoURL), photoBytes)
            _ = try await reopened.audioVault.verifiedURL(second)
            let search = try await reopened.notes(matching: "Second synthetic")
            XCTAssertEqual(search.map(\.id), [first.noteID])
            try await reopened.close()
        }
        try noStaging(f.root)
    }

    func testDeletionMarkerAndChangedMediaAreHandledByBackup() async throws {
        let f = try await fixture(audio: false)
        let photo = try ModelV7Tests.mediaFile(f.repository.mediaVault, noteID: f.note.id)
        _ = try await f.repository.addMedia(photo)
        try Data("changed after saving".utf8).write(to: f.repository.mediaVault.url(for: photo))
        let refused = f.root.appendingPathComponent("Refused")
        do { _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: refused); XCTFail("Exported a changed photo") }
        catch { XCTAssertEqual(error as? PortableError, .changedFile) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: refused.path))
        // Put the photo back as saved; then a note with the deletion marker is carried through restore.
        try await f.repository.close()
        try Data(("synthetic photo " + photo.id.uuidString).utf8).write(to: f.repository.mediaVault.url(for: photo))
        let other = try await NoteRepository.open(at: f.root.appendingPathComponent("Source/Library.sqlite"))
        let hidden = try await other.save(id: UUID(), title: "Marked", content: "Marked text", expectedRevision: nil)
        try await other.close()
        let deletedAt = Date(timeIntervalSinceReferenceDate: 790_000_000.5)
        try await ModelV7Tests.markDeleted(storeURL: f.root.appendingPathComponent("Source/Library.sqlite"), id: hidden.id, at: deletedAt)
        let repository = try await NoteRepository.open(at: f.root.appendingPathComponent("Source/Library.sqlite"))
        let backup = f.root.appendingPathComponent("Backup")
        let expected = try await LocalBackup.export(repository, libraryID: f.libraryID, to: backup)
        try await repository.close()
        XCTAssertEqual(expected.notes.first { $0.id == hidden.id }?.deletedAt, deletedAt)
        let destination = f.root.appendingPathComponent("Restored")
        _ = try await LocalBackup.restore(from: backup, to: destination)
        let restored = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
        let visible = try await restored.notes()
        XCTAssertEqual(visible.map(\.id), [f.note.id])
        let all = try await restored.portablePersistence.snapshot(libraryID: f.libraryID)
        equalState(all, expected)
        try await restored.close()
        try noStaging(f.root)
    }

    /// A backup written by the version 6 app (format 1), generated once with that code and kept
    /// under Tests/Fixtures/V6Backup. It must still restore unchanged into a version 7 library.
    func testVersion6BackupFixtureStillRestores() async throws {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/V6Backup", isDirectory: true)
        let root = try directory()
        let source = root.appendingPathComponent("V6Backup")
        try FileManager.default.copyItem(at: fixture, to: source)
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: source.appendingPathComponent("manifest.json"))) as! [String: Any]
        XCTAssertEqual((manifest["library"] as! [String: Any])["format"] as? String, "jot.snapshot.v1")
        let destination = root.appendingPathComponent("Restored")
        let receipt = try await LocalBackup.restore(from: source, to: destination)
        XCTAssertEqual(receipt.format, "jot.snapshot.v1")
        XCTAssertEqual(receipt.notes.count, 3)
        let repository = try await NoteRepository.open(at: destination.appendingPathComponent("Library.sqlite"))
        let notes = try await repository.notes()
        XCTAssertEqual(notes.count, 3)
        for note in notes {
            XCTAssertEqual(note.textEditedAt, note.updatedAt)
            XCTAssertNil(note.deletedAt)
            XCTAssertTrue(note.media.isEmpty)
            XCTAssertLessThanOrEqual(note.recordings.count, 1)
        }
        let pinned = try XCTUnwrap(notes.first { $0.id == UUID(uuidString: "11111111-1111-4111-8111-111111111111") })
        XCTAssertTrue(pinned.isPinned)
        XCTAssertEqual(pinned.title, "Synthetic pinned")
        XCTAssertEqual(pinned.revision, 2)
        let voice = try XCTUnwrap(notes.first { !$0.recordings.isEmpty })
        let audio = try XCTUnwrap(voice.audio)
        let original = try Data(contentsOf: source.appendingPathComponent("Attachments/" + audio.id.uuidString + ".m4a"))
        let audioURL = try await repository.audioVault.verifiedURL(audio)
        XCTAssertEqual(try Data(contentsOf: audioURL), original)
        let transcripts = try await repository.transcriptPersistence.transcripts(noteID: voice.id)
        XCTAssertEqual(transcripts.map(\.text), ["Synthetic transcript for the version six fixture"])
        let areas = try await repository.areaPersistence.load(legacy: nil)
        XCTAssertEqual(areas.areas.map(\.name), ["Projects", "Fitness"])
        XCTAssertEqual(areas.memberships[pinned.id], ["custom-work", "initial-mint"])
        XCTAssertEqual(areas.memberships[voice.id], ["initial-mint"])
        // A new backup of the restored library is written as format 2 and restores too.
        let again = try await LocalBackup.export(repository, libraryID: receipt.libraryID, to: root.appendingPathComponent("Again"))
        XCTAssertEqual(again.format, "jot.snapshot.v2")
        try await repository.close()
        let second = try await LocalBackup.restore(from: root.appendingPathComponent("Again"), to: root.appendingPathComponent("Restored2"))
        XCTAssertEqual(second.notes, receipt.notes)
        try noStaging(root)
    }

    func testFormat1BackupCannotCarryVersion7OnlyContent() async throws {
        let f = try await fixture()
        let first = try XCTUnwrap(f.audio)
        let second = try await ModelV7Tests.recording(f.repository.audioVault, noteID: first.noteID)
        _ = try await f.repository.appendRecording(second, toNote: first.noteID)
        var value = try await f.repository.portablePersistence.snapshot(libraryID: f.libraryID)
        try value.validate()
        value.format = "jot.snapshot.v1"
        XCTAssertThrowsError(try value.validate())
        try await f.repository.close()
    }

    func testSourceAndDestinationOverlapIsRefusedWithoutChangingSource() async throws {
        let f = try await fixture(audio: false)
        let (backup, _) = try await export(f)
        let before = try FileManager.default.contentsOfDirectory(atPath: backup.path).sorted()
        do { _ = try await LocalBackup.restore(from: backup, to: backup.appendingPathComponent("Restored")); XCTFail("Restore modified its source") }
        catch PortableError.unsafePath {}
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: backup.path).sorted(), before)
        let badTarget = f.root.appendingPathComponent("Source/Backup")
        do { _ = try await LocalBackup.export(f.repository, libraryID: f.libraryID, to: badTarget); XCTFail("Export nested inside managed storage") }
        catch PortableError.unsafePath {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: badTarget.path))
        try await f.repository.close()
    }

}
