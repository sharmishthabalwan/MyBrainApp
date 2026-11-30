import AVFoundation
import XCTest
@testable import MyBrainApp

/// Pause/Resume parts, paused playback, Save, Delete and interruption behaviour, using generated
/// tones only. No microphone is used; real recording is verified on a phone.
@MainActor
final class RecordingSegmentTests: XCTestCase {
    private func folder() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("JotRecordingTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    private func tone(_ url: URL, seconds: Double, rate: Double = 48000, hz: Double = 440) throws {
        try autoreleasepool {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate,
                                                                    AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: AudioVault.encoderBitRate(for: rate)])
            let frames = AVAudioFrameCount(seconds * rate)
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames))
            buffer.frameLength = frames
            let samples = try XCTUnwrap(buffer.floatChannelData?[0])
            for i in 0..<Int(frames) { samples[i] = Float(sin(Double(i) * 2 * .pi * hz / rate)) * 0.1 }
            try file.write(from: buffer)
            file.close()
        }
    }

    // MARK: Vault

    func testUnpausedRecordingKeepsItsExactBytes() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        let part = try await vault.nextPartURL(draft)
        try tone(part, seconds: 1)
        let recorded = try Data(contentsOf: part)
        let finished = try await vault.finish(draft)
        let finishedURL = try await vault.previewURL(finished)
        XCTAssertEqual(try Data(contentsOf: finishedURL), recorded)
    }

    func testPausedPartsJoinInOrderIntoOneOriginal() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1.0, hz: 440)
        // Paused playback of everything so far, then more recording after Resume.
        let preview = try await vault.pausedPreviewURL(draft)
        XCTAssertEqual(try AVAudioPlayer(contentsOf: preview).duration, 1.0, accuracy: 0.1)
        try tone(try await vault.nextPartURL(draft), seconds: 0.5, hz: 880)
        let twoParts = try await vault.pausedPreviewURL(draft)
        XCTAssertEqual(try AVAudioPlayer(contentsOf: twoParts).duration, 1.5, accuracy: 0.1)
        // A third part recorded on a 16 kHz headset is converted, not dropped.
        try tone(try await vault.nextPartURL(draft), seconds: 0.5, rate: 16000, hz: 330)
        let finished = try await vault.finish(draft)
        let asset = try XCTUnwrap(finished.asset)
        XCTAssertEqual(asset.duration, 2.0, accuracy: 0.1)
        XCTAssertEqual(asset.sampleRate, 48000)
        let published = try await vault.publish(finished, title: "")
        let saved = try await vault.verifiedURL(try XCTUnwrap(published.asset))
        XCTAssertGreaterThan(try AVAudioPlayer(contentsOf: saved).duration, 1.9)
        try await vault.acknowledge(published)
        let staging = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Staging").path)
        XCTAssertTrue(staging.isEmpty, "\(staging)")
        _ = try await vault.verifiedURL(try XCTUnwrap(published.asset))
    }

    func testRelaunchRecoversPausedPartsAndKeepsAnUnreadableLastPart() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        // The app was ended while the second part was still being written: no playable file.
        try Data(repeating: 7, count: 4096).write(to: try await vault.nextPartURL(draft))
        let recovered = try await vault.recover()
        let found = try XCTUnwrap(recovered.drafts.first)
        XCTAssertEqual(try XCTUnwrap(found.asset).duration, 1.0, accuracy: 0.1)
        XCTAssertNotNil(recovered.issue)
        let kept = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Staging/Unreadable").path)
        XCTAssertEqual(kept.count, 1)
    }

    func testRecoveryLeavesTheRecordingInProgressAlone() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        let recovered = try await vault.recover(excluding: [draft.id])
        XCTAssertTrue(recovered.drafts.isEmpty)
        // Still capturing: another part can follow and nothing was joined yet.
        _ = try await vault.nextPartURL(draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Staging/\(draft.id.uuidString).m4a").path))
    }

    func testDiscardRemovesOnlyThatDraftsParts() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let keep = try await vault.begin()
        try tone(try await vault.nextPartURL(keep), seconds: 1)
        let drop = try await vault.begin()
        try tone(try await vault.nextPartURL(drop), seconds: 1)
        try await vault.discard(drop)
        let recovered = try await vault.recover()
        XCTAssertEqual(recovered.drafts.map(\.id), [keep.id])
    }

    // MARK: Controller (generated audio, isolated library)

    /// In the app the library owns its recorder for the app's whole life. Recorders made by earlier
    /// tests still hear the interruption notices later tests post, so their libraries are kept alive.
    private static var libraries: [LibraryStore] = []

    private func controller() async throws -> (RecordingController, LibraryStore) {
        let store = LibraryStore(testStoreURL: try folder().appendingPathComponent("Library.sqlite"))
        Self.libraries.append(store)
        await store.load()
        XCTAssertTrue(store.isReady)
        return (RecordingController(store: store, fixture: true), store)
    }

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    func testPauseIsInstantFreezesTimeAndResumeContinuesTheSameRecording() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        XCTAssertEqual(recorder.phase, .recording)
        await wait(0.6)
        recorder.pause()
        XCTAssertEqual(recorder.phase, .paused)
        let frozen = recorder.elapsed
        XCTAssertGreaterThan(frozen, 0.4)
        await wait(0.5)
        XCTAssertEqual(recorder.elapsed, frozen)
        // Paused playback becomes available.
        for _ in 0..<50 where !recorder.previewReady { await wait(0.05) }
        XCTAssertTrue(recorder.previewReady)
        recorder.togglePreview()
        XCTAssertTrue(recorder.previewPlaying)
        await recorder.resume()
        XCTAssertEqual(recorder.phase, .recording)
        XCTAssertFalse(recorder.previewPlaying)
        await wait(0.6)
        await recorder.save()
        XCTAssertEqual(recorder.phase, .ready)
        XCTAssertEqual(store.notes.count, 1)
        let audio = try XCTUnwrap(store.notes.first?.audio)
        // Two parts of about 0.6 s each; the paused half second is not included.
        XCTAssertEqual(audio.duration, frozen + 0.6, accuracy: 0.35)
        XCTAssertEqual(store.notes.first?.id, recorder.lastSavedNoteID)
    }

    func testDeleteRemovesTheDraftAndSavesNothing() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.3)
        recorder.pause()
        let discarded = await recorder.discard()
        XCTAssertTrue(discarded)
        XCTAssertEqual(recorder.phase, .ready)
        XCTAssertTrue(store.notes.isEmpty)
        await store.recoverRecordings()
        XCTAssertTrue(store.recoveredRecordings.isEmpty)
    }

    func testLeavingTheAppDoesNotStopRecording() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        await wait(0.4)
        XCTAssertEqual(recorder.phase, .recording)
        XCTAssertTrue(store.notes.isEmpty)
        await recorder.save()
        XCTAssertEqual(store.notes.count, 1)
    }

    func testInterruptionStillStopsAndSavesWhatWasRecorded() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.4)
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
                                        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        for _ in 0..<60 where recorder.phase != .ready { await wait(0.05) }
        XCTAssertEqual(recorder.phase, .ready)
        XCTAssertEqual(store.notes.count, 1)
        XCTAssertNotNil(recorder.notice)
    }

    func testInterruptionMessageGoesAwayOnlyAfterTheCallEnds() async throws {
        let (recorder, _) = try await controller()
        recorder.noticeDismissDelay = 0.4
        await recorder.start()
        await wait(0.3)
        let center = NotificationCenter.default
        center.post(name: AVAudioSession.interruptionNotification, object: nil,
                    userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        for _ in 0..<60 where recorder.notice == nil { await wait(0.05) }
        XCTAssertNotNil(recorder.notice)
        await wait(0.8)
        XCTAssertNotNil(recorder.notice, "Stays while the call is still going")
        center.post(name: AVAudioSession.interruptionNotification, object: nil,
                    userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue])
        await wait(0.2)
        XCTAssertNotNil(recorder.notice, "Not gone the moment the call ends")
        await wait(0.6)
        XCTAssertNil(recorder.notice)
    }

    func testMicrophoneRouteLossStopsAndSaves() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.3)
        NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil,
                                        userInfo: [AVAudioSessionRouteChangeReasonKey: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
        for _ in 0..<60 where recorder.phase != .ready { await wait(0.05) }
        XCTAssertEqual(store.notes.count, 1)
    }

    func testInterruptionWhilePausedKeepsTheDraftPaused() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.3)
        recorder.pause()
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
                                        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        await wait(0.3)
        XCTAssertEqual(recorder.phase, .paused)
        XCTAssertTrue(store.notes.isEmpty)
        // Its parts are complete files, so an app relaunch at this point would recover them.
        let vault = try XCTUnwrap(store.audioVault)
        let recovered = try await vault.recover()
        XCTAssertEqual(recovered.drafts.count, 1)
        XCTAssertNotNil(recovered.drafts.first?.asset)
    }
}
