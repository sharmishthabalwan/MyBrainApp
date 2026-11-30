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
            let file = try AVAudioFile(forWriting: url, settings: url.pathExtension == "caf"
                ? AudioVault.partSettings(rate: rate) : AudioVault.savedSettings(rate: rate))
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

    func testSavedOriginalIsAACEncodedOnceFromTheUncompressedPart() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        let part = try await vault.nextPartURL(draft)
        XCTAssertEqual(part.pathExtension, "caf")
        try tone(part, seconds: 1)
        let finished = try await vault.finish(draft)
        let asset = try XCTUnwrap(finished.asset)
        XCTAssertEqual(asset.codec, "aac")
        XCTAssertEqual(asset.duration, 1.0, accuracy: 0.05)
        let saved = try AVAudioFile(forReading: try await vault.previewURL(finished))
        XCTAssertEqual(saved.fileFormat.streamDescription.pointee.mFormatID, kAudioFormatMPEG4AAC)
    }

    /// iOS can end Jot while it is recording in the background. A part whose writer was never
    /// closed must still give back its audio. The copy is taken while the writer is still open.
    func testPartCutOffMidRecordingIsStillReadable() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        let live = root.appendingPathComponent("live.caf")
        let writer = try AVAudioFile(forWriting: live, settings: AudioVault.partSettings(rate: 48000))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: writer.processingFormat, frameCapacity: 4800))
        buffer.frameLength = 4800
        for i in 0..<4800 { buffer.floatChannelData![0][i] = Float(sin(Double(i) * 0.06)) * 0.1 }
        for _ in 0..<15 { try writer.write(from: buffer) } // 1.5 s, never closed
        try FileManager.default.copyItem(at: live, to: try await vault.nextPartURL(draft))
        // Next launch: a fresh vault recovers both parts.
        let recovered = try await AudioVault(root: root).recover()
        let asset = try XCTUnwrap(recovered.drafts.first?.asset)
        XCTAssertEqual(asset.duration, 2.5, accuracy: 0.15)
        XCTAssertNil(recovered.issue)
        writer.close()
    }

    /// The real recorder, where the Simulator has microphone access (skipped otherwise): the CAF
    /// part it is writing can be read before it is stopped. Simulator input, not an iPhone microphone.
    func testRealRecorderPartIsReadableBeforeItIsStopped() async throws {
        guard AVAudioApplication.shared.recordPermission == .granted else {
            throw XCTSkip("Microphone access is not granted to the Simulator test host.")
        }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default)
        try session.setActive(true)
        defer { try? session.setActive(false, options: .notifyOthersOnDeactivation) }
        let root = try folder()
        let url = root.appendingPathComponent("part-000.caf")
        let rate = session.sampleRate > 0 ? session.sampleRate : 48000
        let recorder = try AVAudioRecorder(url: url, settings: AudioVault.partSettings(rate: rate))
        guard recorder.prepareToRecord(), recorder.record() else { throw XCTSkip("Simulator audio input unavailable.") }
        await wait(1.5)
        let copy = root.appendingPathComponent("cut-off.caf")
        try FileManager.default.copyItem(at: url, to: copy) // as if iOS ended Jot now
        recorder.stop()
        let reopened = try AVAudioFile(forReading: copy)
        XCTAssertGreaterThan(Double(reopened.length) / reopened.processingFormat.sampleRate, 0.5)
    }

    func testAPartFromAnEarlierBuildKeepsItsExactBytes() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        let part = try await vault.nextPartURL(draft).deletingPathExtension().appendingPathExtension("m4a")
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
        let recovered = try await AudioVault(root: root).recover()
        let found = try XCTUnwrap(recovered.drafts.first)
        XCTAssertEqual(try XCTUnwrap(found.asset).duration, 1.0, accuracy: 0.1)
        XCTAssertNotNil(recovered.issue)
        // Kept under the note it belongs to, never deleted, and reported only once.
        let kept = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Kept/\(draft.noteID.uuidString)").path)
        XCTAssertEqual(kept.count, 1)
        let relaunch = try await AudioVault(root: root).recover()
        XCTAssertNil(relaunch.issue)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Kept/\(draft.noteID.uuidString)").path).count, 1)
    }

    func testAKeptPartIsReportedAtSaveAndNotAgainOnLaunch() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        try Data(repeating: 7, count: 4096).write(to: try await vault.nextPartURL(draft))
        _ = try await vault.finish(draft)
        let atSave = try await vault.takeUnreportedKeptParts(noteID: draft.noteID)
        XCTAssertEqual(atSave.count, 1)
        let relaunch = try await AudioVault(root: root).recover(excluding: [draft.id])
        XCTAssertNil(relaunch.issue)
    }

    func testRecoveryNeverSeesADraftStartedInThisRun() async throws {
        let vault = AudioVault(root: try folder())
        let draft = try await vault.begin()
        // Before the recorder has registered the draft as its own.
        let recovered = try await vault.recover()
        XCTAssertFalse(recovered.drafts.contains { $0.id == draft.id })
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
        let recovered = try await AudioVault(root: root).recover()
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

    /// The database save fails, Jot is closed, and on the next launch the recording is offered
    /// under "Unfinished recordings" (the unit-level version of the relaunch UI journey).
    func testFailedSaveIsRecoveredOnTheNextLaunch() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let store = LibraryStore(testStoreURL: url, failFirstSave: true)
        Self.libraries.append(store)
        await store.load()
        let recorder = RecordingController(store: store, fixture: true)
        await recorder.start()
        await wait(0.4)
        recorder.pause()
        await recorder.start() // ignored: already recording
        await wait(0.2)
        await recorder.resume()
        await wait(0.3)
        await recorder.save()
        XCTAssertEqual(recorder.phase, .review)
        XCTAssertTrue(store.notes.isEmpty)
        let relaunched = LibraryStore(testStoreURL: url)
        Self.libraries.append(relaunched)
        await relaunched.load()
        XCTAssertEqual(relaunched.recoveredRecordings.count, 1)
        XCTAssertEqual(try XCTUnwrap(relaunched.recoveredRecordings.first?.asset).duration, 0.7, accuracy: 0.35)
        XCTAssertNil(relaunched.audioRecoveryError)
    }

    /// Save tapped while Resume is still reopening the microphone must never leave capture
    /// running with nothing behind it.
    func testSaveDuringResumeLeavesAConsistentState() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.3)
        recorder.pause()
        async let resumed: Void = recorder.resume()
        await recorder.save()
        await resumed
        if recorder.phase == .ready {
            XCTAssertEqual(store.notes.count, 1)
        } else {
            XCTAssertEqual(recorder.phase, .recording)
            XCTAssertNotNil(recorder.draft)
            await recorder.save()
            XCTAssertEqual(store.notes.count, 1)
        }
        XCTAssertFalse(recorder.isResuming)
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
        let recovered = try await AudioVault(root: vault.root).recover() // as on the next launch
        XCTAssertEqual(recovered.drafts.count, 1)
        XCTAssertNotNil(recovered.drafts.first?.asset)
    }
}
