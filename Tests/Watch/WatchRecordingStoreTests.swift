import AVFoundation
import CryptoKit
import XCTest
@testable import JotWatch

/// Store, recovery and checksum checks using generated audio only. No microphone is used.
final class WatchRecordingStoreTests: XCTestCase {
    private var root: URL!
    private var store: WatchRecordingStore!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("WatchStoreTests-\(UUID().uuidString)")
        store = WatchRecordingStore(root: root)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: Save

    func testSaveKeepsAudioWithIDTimesDurationAndChecksum() throws {
        let started = Date(timeIntervalSince1970: 1_800_000_000)
        let draft = try store.beginDraft(startedAt: started)
        try writeTone(seconds: 1.5, to: store.draftAudioURL(draft.id))

        let saved = try store.saveDraft(draft.id, savedAt: started.addingTimeInterval(2))

        XCTAssertEqual(saved.id, draft.id)
        XCTAssertEqual(saved.startedAt, started)
        XCTAssertEqual(saved.savedAt, started.addingTimeInterval(2))
        XCTAssertEqual(saved.duration, 1.5, accuracy: 0.001)
        XCTAssertFalse(saved.recovered)
        XCTAssertEqual(saved.audioFormat, WatchAudioFormat.identifier)
        let url = store.savedAudioURL(saved.id)
        let bytes = try Data(contentsOf: url)
        XCTAssertEqual(saved.byteCount, Int64(bytes.count))
        XCTAssertEqual(saved.sha256, SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        XCTAssertNoThrow(try store.verify(saved))
        XCTAssertEqual(try AVAudioFile(forReading: url).length, 24_000)
        XCTAssertEqual(try draftFiles(), [], "draft folder is cleared after save")
    }

    func testSavedRecordingsSurviveANewStoreInstance() throws {
        let first = try saveTone(seconds: 0.5, startedAt: Date(timeIntervalSince1970: 100))
        let second = try saveTone(seconds: 1.0, startedAt: Date(timeIntervalSince1970: 200))

        let relaunched = WatchRecordingStore(root: root)
        XCTAssertEqual(try relaunched.recoverDrafts().recovered, [])
        XCTAssertEqual(try relaunched.savedRecordings(), [second, first], "newest first")
    }

    func testSaveIsIdempotent() throws {
        let draft = try store.beginDraft()
        try writeTone(seconds: 0.2, to: store.draftAudioURL(draft.id))
        let once = try store.saveDraft(draft.id)
        XCTAssertEqual(try store.saveDraft(draft.id), once)
        XCTAssertEqual(try store.savedRecordings().count, 1)
    }

    func testSaveUnknownDraftFails() {
        XCTAssertThrowsError(try store.saveDraft(UUID())) { XCTAssertEqual($0 as? WatchStoreError, .draftNotFound) }
    }

    // MARK: Checksum

    func testChecksumMatchesKnownSHA256Vector() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("abc.bin")
        try Data("abc".utf8).write(to: url)
        XCTAssertEqual(try WatchRecordingStore.sha256(of: url),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testChecksumStreamsLargeFilesCorrectly() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("large.bin")
        let data = Data((0..<1_000_003).map { UInt8($0 % 251) })
        try data.write(to: url)
        XCTAssertEqual(try WatchRecordingStore.sha256(of: url), SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
    }

    func testVerifyDetectsChangedAudio() throws {
        let saved = try saveTone(seconds: 0.3)
        let url = store.savedAudioURL(saved.id)
        var bytes = try Data(contentsOf: url)
        bytes[bytes.count - 1] ^= 0xFF
        try bytes.write(to: url)
        XCTAssertThrowsError(try store.verify(saved)) { XCTAssertEqual($0 as? WatchStoreError, .checksumMismatch) }
    }

    // MARK: Recovery

    func testInterruptedRecordingWithUnknownLengthIsRecovered() throws {
        try assertRecoversDamagedFile(declaredSize: -1)
    }

    func testInterruptedRecordingWithZeroLengthIsRecovered() throws {
        try assertRecoversDamagedFile(declaredSize: 0)
    }

    func testInterruptedRecordingWithOutOfDateLengthIsRecovered() throws {
        try assertRecoversDamagedFile(declaredSize: 4 + 2 * 1_000)
    }

    func testRecordingCutOffWhileStillOpenIsRecovered() throws {
        let started = Date(timeIntervalSince1970: 1_800_000_500)
        let draft = try store.beginDraft(startedAt: started)
        let recorder = SyntheticWatchRecorder()
        try recorder.start(writingTo: store.draftAudioURL(draft.id))
        recorder.write(seconds: 2)
        // Take the file exactly as the disk has it while the writer is still open: what an app exit leaves.
        let snapshot = try Data(contentsOf: store.draftAudioURL(draft.id))
        recorder.stop()
        try snapshot.write(to: store.draftAudioURL(draft.id))

        let recovered = try WatchRecordingStore(root: root).recoverDrafts().recovered

        XCTAssertEqual(recovered.count, 1)
        let recording = try XCTUnwrap(recovered.first)
        XCTAssertTrue(recording.recovered)
        XCTAssertEqual(recording.startedAt, started)
        XCTAssertLessThanOrEqual(recording.duration, 2.0001)
        XCTAssertNoThrow(try store.verify(recording))
        let file = try AVAudioFile(forReading: store.savedAudioURL(recording.id))
        XCTAssertEqual(Double(file.length) / WatchAudioFormat.sampleRate, recording.duration, accuracy: 0.001)
        XCTAssertEqual(try draftFiles(), [])
    }

    func testInterruptionDuringSaveIsFinishedAtLaunch() throws {
        // State after the audio moved into Saved but before its manifest was written.
        let started = Date(timeIntervalSince1970: 1_800_000_900)
        let draft = try store.beginDraft(startedAt: started)
        try writeTone(seconds: 0.75, to: store.draftAudioURL(draft.id))
        try FileManager.default.moveItem(at: store.draftAudioURL(draft.id), to: store.savedAudioURL(draft.id))
        XCTAssertEqual(try store.savedRecordings(), [])

        let recovered = try WatchRecordingStore(root: root).recoverDrafts().recovered

        XCTAssertEqual(recovered.map(\.id), [draft.id])
        XCTAssertEqual(recovered.first?.startedAt, started)
        XCTAssertEqual(recovered.first?.duration ?? 0, 0.75, accuracy: 0.001)
        XCTAssertEqual(try store.savedRecordings().map(\.id), [draft.id])
        XCTAssertEqual(try draftFiles(), [])
    }

    func testAudioWithoutDraftManifestIsStillRecovered() throws {
        let id = UUID()
        try FileManager.default.createDirectory(at: store.draftsDirectory, withIntermediateDirectories: true)
        try writeTone(seconds: 0.4, to: store.draftAudioURL(id))

        let recovered = try store.recoverDrafts().recovered

        XCTAssertEqual(recovered.map(\.id), [id])
        XCTAssertTrue(recovered[0].recovered)
        XCTAssertEqual(recovered[0].duration, 0.4, accuracy: 0.001)
    }

    func testUnreadableAudioIsKeptNotDropped() throws {
        let draft = try store.beginDraft()
        try Data("not audio at all".utf8).write(to: store.draftAudioURL(draft.id))

        let recovered = try relaunchedStore().recoverDrafts().recovered

        XCTAssertEqual(recovered.map(\.id), [draft.id])
        XCTAssertEqual(recovered[0].duration, 0)
        XCTAssertEqual(try Data(contentsOf: store.savedAudioURL(draft.id)), Data("not audio at all".utf8))
    }

    func testDraftThatNeverProducedAudioLeavesNothingBehind() throws {
        let draft = try store.beginDraft()
        XCTAssertEqual(try relaunchedStore().recoverDrafts().recovered, [])
        XCTAssertEqual(try store.savedRecordings(), [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.draftAudioURL(draft.id).path))
        XCTAssertEqual(try draftFiles(), [])
    }

    func testRecoveryIsRepeatableAndDoesNotDuplicate() throws {
        let draft = try store.beginDraft()
        try writeTone(seconds: 0.2, to: store.draftAudioURL(draft.id))
        let relaunched = relaunchedStore()
        XCTAssertEqual(try relaunched.recoverDrafts().recovered.count, 1)
        XCTAssertEqual(try relaunched.recoverDrafts().recovered.count, 0)
        XCTAssertEqual(try store.savedRecordings().count, 1)
    }

    // MARK: Recovery while recording

    func testRecoveryLeavesTheRecordingInProgressAlone() throws {
        let draft = try store.beginDraft()
        let recorder = SyntheticWatchRecorder()
        try recorder.start(writingTo: store.draftAudioURL(draft.id))
        recorder.write(seconds: 0.5)

        XCTAssertEqual(try store.recoverDrafts(), WatchRecoveryResult(), "a live draft is not touched")
        XCTAssertEqual(try store.savedRecordings(), [])

        recorder.write(seconds: 0.5)
        recorder.stop()
        let saved = try store.saveDraft(draft.id)

        XCTAssertFalse(saved.recovered)
        XCTAssertEqual(saved.duration, 1.0, accuracy: 0.001)
        XCTAssertNoThrow(try store.verify(saved))
    }

    func testOneFailingDraftDoesNotStopTheOthers() throws {
        let good = UUID()
        let bad = UUID()
        try FileManager.default.createDirectory(at: store.draftsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: store.savedDirectory, withIntermediateDirectories: true)
        try writeTone(seconds: 0.3, to: store.draftAudioURL(good))
        try writeTone(seconds: 0.3, to: store.draftAudioURL(bad))
        // Something already occupies the bad draft's saved name, so moving it fails.
        try FileManager.default.createDirectory(at: store.savedAudioURL(bad), withIntermediateDirectories: true)

        let result = try store.recoverDrafts()

        XCTAssertEqual(result.recovered.map(\.id), [good])
        XCTAssertEqual(result.failed, [bad])
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.draftAudioURL(bad).path), "failed draft is kept")
    }

    func testSaveCutOffAfterTheTapIsFinishedAsANormalSave() throws {
        let draft = try store.beginDraft()
        try writeTone(seconds: 0.5, to: store.draftAudioURL(draft.id))
        let tapped = Date(timeIntervalSince1970: 1_800_001_000)
        // The app stopped after the Save tap was noted and the audio moved, before the manifest was written.
        store.endRecording(draft.id)
        try store.markSaveRequested(draft.id, at: tapped)
        try FileManager.default.moveItem(at: store.draftAudioURL(draft.id), to: store.savedAudioURL(draft.id))

        let recovered = try relaunchedStore().recoverDrafts().recovered

        XCTAssertEqual(recovered.map(\.id), [draft.id])
        XCTAssertFalse(recovered[0].recovered)
        XCTAssertEqual(recovered[0].savedAt, tapped)
    }

    func testDamagedManifestIsRebuiltAndKeptAside() throws {
        let saved = try saveTone(seconds: 0.4)
        let manifest = store.savedDirectory.appendingPathComponent("\(saved.id.uuidString).json")
        try Data("{ not json".utf8).write(to: manifest)
        XCTAssertEqual(try store.savedRecordings(), [])

        let recovered = try relaunchedStore().recoverDrafts().recovered

        XCTAssertEqual(recovered.map(\.id), [saved.id])
        XCTAssertEqual(recovered[0].sha256, saved.sha256)
        XCTAssertEqual(try store.savedRecordings().map(\.id), [saved.id])
        let names = try FileManager.default.contentsOfDirectory(atPath: store.savedDirectory.path)
        XCTAssertEqual(names.filter { $0.hasPrefix("\(saved.id.uuidString).json.damaged-") }.count, 1, "damaged manifest kept")
    }

    func testRepairLeavesAHealthyFileUnchanged() throws {
        let url = root.appendingPathComponent("healthy.caf")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try writeTone(seconds: 0.8, to: url)
        let before = try Data(contentsOf: url)

        XCTAssertFalse(try CAFFile.repairIfNeeded(url))
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    // MARK: Discard

    func testDiscardRemovesOnlyTheUnsavedDraft() throws {
        let kept = try saveTone(seconds: 0.2)
        let draft = try store.beginDraft()
        try writeTone(seconds: 0.2, to: store.draftAudioURL(draft.id))

        try store.discardDraft(draft.id)

        XCTAssertEqual(try draftFiles(), [])
        XCTAssertEqual(try store.savedRecordings(), [kept])
    }

    func testDiscardRefusesASavedRecording() throws {
        let saved = try saveTone(seconds: 0.2)
        XCTAssertThrowsError(try store.discardDraft(saved.id)) { XCTAssertEqual($0 as? WatchStoreError, .alreadySaved) }
        XCTAssertNoThrow(try store.verify(saved))
    }

    // MARK: Hand-off record

    func testHandoffRecordCarriesTheRecordingFields() throws {
        let saved = try saveTone(seconds: 0.6)
        let record = store.handoffRecord(for: saved)
        XCTAssertEqual(record.schemaVersion, 1)
        XCTAssertEqual(record.recordingID, saved.id)
        XCTAssertEqual(record.startedAt, saved.startedAt)
        XCTAssertEqual(record.savedAt, saved.savedAt)
        XCTAssertEqual(record.duration, saved.duration)
        XCTAssertEqual(record.byteCount, saved.byteCount)
        XCTAssertEqual(record.sha256, saved.sha256)
        XCTAssertEqual(record.fileName, "\(saved.id.uuidString).caf")
        XCTAssertEqual(record.audioFormat, WatchAudioFormat.identifier)
        XCTAssertFalse(record.recoveredAfterInterruption)
        let decoded = try JSONDecoder().decode(WatchHandoffRecord.self, from: JSONEncoder().encode(record))
        XCTAssertEqual(decoded, record)
    }

    // MARK: Helpers

    private func assertRecoversDamagedFile(declaredSize: Int64, file: StaticString = #filePath, line: UInt = #line) throws {
        let draft = try store.beginDraft()
        let url = store.draftAudioURL(draft.id)
        try writeTone(seconds: 1.25, to: url) // 20,000 frames
        try setDataChunkSize(declaredSize, in: url)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data([0x01])) // half a frame, as if cut off mid-write
        try handle.close()

        let recovered = try WatchRecordingStore(root: root).recoverDrafts().recovered

        XCTAssertEqual(recovered.count, 1, file: file, line: line)
        let recording = try XCTUnwrap(recovered.first)
        XCTAssertTrue(recording.recovered, file: file, line: line)
        XCTAssertEqual(recording.duration, 1.25, accuracy: 0.001, file: file, line: line)
        XCTAssertNoThrow(try store.verify(recording), file: file, line: line)
        XCTAssertEqual(try AVAudioFile(forReading: store.savedAudioURL(recording.id)).length, 20_000, file: file, line: line)
        XCTAssertEqual(try draftFiles(), [], file: file, line: line)
    }

    /// A new store on the same folder: what the app sees after a relaunch.
    private func relaunchedStore() -> WatchRecordingStore { WatchRecordingStore(root: root) }

    private func saveTone(seconds: Double, startedAt: Date = .now) throws -> WatchRecording {
        let draft = try store.beginDraft(startedAt: startedAt)
        try writeTone(seconds: seconds, to: store.draftAudioURL(draft.id))
        return try store.saveDraft(draft.id)
    }

    private func writeTone(seconds: Double, to url: URL) throws {
        let recorder = SyntheticWatchRecorder()
        try recorder.start(writingTo: url)
        recorder.write(seconds: seconds)
        recorder.stop()
    }

    private func setDataChunkSize(_ size: Int64, in url: URL) throws {
        let bytes = try Data(contentsOf: url)
        let range = try XCTUnwrap(bytes.range(of: Data("data".utf8)))
        let handle = try FileHandle(forWritingTo: url)
        try handle.seek(toOffset: UInt64(range.upperBound))
        var value = size.bigEndian
        try handle.write(contentsOf: Data(bytes: &value, count: 8))
        try handle.close()
    }

    private func draftFiles() throws -> [String] {
        guard FileManager.default.fileExists(atPath: store.draftsDirectory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(atPath: store.draftsDirectory.path).filter { !$0.hasPrefix(".") }
    }
}
