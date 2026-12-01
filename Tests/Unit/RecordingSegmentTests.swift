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
        XCTAssertEqual(recovered.keptParts.count, 1)
        XCTAssertNil(recovered.issue, "kept parts are reported on their own, not inside the joined issue")
        // Kept under the note it belongs to, never deleted, and reported only once.
        let kept = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Kept/\(draft.noteID.uuidString)").path)
        XCTAssertEqual(kept.count, 1)
        // Not marked reported until the app has shown the message.
        let unshown = try await AudioVault(root: root).recover()
        XCTAssertEqual(unshown.keptParts.count, 1)
        try await vault.markKeptPartsReported(unshown.keptParts)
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
        let atSave = try await vault.unreportedKeptParts(noteID: draft.noteID)
        XCTAssertEqual(atSave.count, 1)
        try await vault.markKeptPartsReported(atSave)
        let relaunch = try await AudioVault(root: root).recover(excluding: [draft.id])
        XCTAssertNil(relaunch.issue)
    }

    func testAPartWithNoAudioIsKeptButNotReportedAsLost() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        // Resume then Pause at once: a valid file with no audio in it.
        let empty = try await vault.nextPartURL(draft)
        let writer = try AVAudioFile(forWriting: empty, settings: AudioVault.partSettings(rate: 48000))
        writer.close()
        _ = try await vault.finish(draft)
        let unreported = try await vault.unreportedKeptParts(noteID: nil)
        XCTAssertTrue(unreported.isEmpty, "\(unreported)")
        let kept = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Kept/\(draft.noteID.uuidString)").path)
        XCTAssertEqual(kept.count, 1, "kept, never deleted")
        let relaunch = try await AudioVault(root: root).recover(excluding: [draft.id])
        XCTAssertNil(relaunch.issue)
    }

    func testPausedPlaybackFileIsReusedThenRemovedBeforeSaving() async throws {
        let root = try folder()
        let vault = AudioVault(root: root)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 0.5)
        try tone(try await vault.nextPartURL(draft), seconds: 0.5)
        let first = try await vault.pausedPreviewURL(draft)
        let made = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: first.path)[.modificationDate] as? Date)
        try await Task.sleep(for: .milliseconds(1100))
        let again = try await vault.pausedPreviewURL(draft)
        XCTAssertEqual(again, first)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: again.path)[.modificationDate] as? Date, made, "not rebuilt when the parts are unchanged")
        // Resume makes it stale: it goes at once.
        let third = try await vault.nextPartURL(draft)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
        try tone(third, seconds: 0.5)
        _ = try await vault.pausedPreviewURL(draft)
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.path))
        // Save removes it before encoding, even when the encode then fails.
        await vault.failNextEncodeForTesting()
        do { _ = try await vault.finish(draft); XCTFail("encode should fail") } catch {}
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.path))
    }

    func testFailedEncodeKeepsEveryPartAndSaveRetries() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.3)
        recorder.pause()
        await recorder.resume()
        await wait(0.3)
        let vault = try XCTUnwrap(store.audioVault)
        await vault.failNextEncodeForTesting()
        await recorder.save()
        XCTAssertEqual(recorder.phase, .review)
        XCTAssertNotNil(recorder.message)
        XCTAssertTrue(store.notes.isEmpty)
        let draft = try XCTUnwrap(recorder.draft)
        let root = await vault.root
        let parts = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Staging/\(draft.id.uuidString)-parts").path)
        XCTAssertEqual(parts.filter { $0.hasPrefix("part-") }.count, 2, "\(parts)")
        await recorder.save()
        XCTAssertEqual(recorder.phase, .ready)
        XCTAssertEqual(store.notes.count, 1)
        XCTAssertEqual(try XCTUnwrap(store.notes.first?.audio).duration, 0.6, accuracy: 0.3)
    }

    func testKeptPartAndAStrayFileEachGetACardAndTheKeptPartIsReportedOnlyOnceSeen() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let first = await launch(url)
        let vault = try XCTUnwrap(first.audioVault)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        try Data(repeating: 7, count: 4096).write(to: try await vault.nextPartURL(draft))
        _ = try await vault.finish(draft) // as a Save that then failed to commit
        let root = await vault.root
        try Data("stray".utf8).write(to: root.appendingPathComponent("Files/stray.bin"))
        let second = await launch(url)
        // The recording is saved, with a line that says only what is known.
        XCTAssertEqual(second.notes.first?.content,
                       "Recovered 0:01 of this recording after it was not saved. The rest couldn’t be read and was kept.")
        let recovered = try XCTUnwrap(second.notices.first { $0.id.hasPrefix("recovered-") })
        XCTAssertTrue(recovered.message.contains("Part of it couldn’t be read"), recovered.message)
        let issue = try XCTUnwrap(second.notices.first { $0.id == "recovery-issue" })
        XCTAssertEqual(issue.actionTitle, "Try again")
        XCTAssertEqual(issue.action, .retryRecovery)
        XCTAssertTrue(issue.message.contains("Additional audio files"), issue.message)
        XCTAssertEqual(second.notices.filter { $0.message.contains("couldn’t be read") }.count, 1, "said once, not twice")
        // Never shown (for example Jot was closed first): the kept part is told again next launch.
        let third = await launch(url)
        let kept = try XCTUnwrap(third.notices.first { $0.id.hasPrefix("kept-") })
        XCTAssertEqual(kept.title, "Part of a recording couldn’t be read")
        XCTAssertEqual(kept.action, .openNote(draft.noteID))
        third.noticeDidAppear(kept.id)
        try await Task.sleep(for: .milliseconds(300))
        let fourth = await launch(url)
        XCTAssertFalse(fourth.notices.contains { $0.id.hasPrefix("kept-") }, "reported once it was on screen")
        XCTAssertTrue(fourth.notices.contains { $0.id == "recovery-issue" }, "the stray file is still mentioned")
        XCTAssertEqual(fourth.notes.count, 1)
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
        // On the next launch the automatic save fails again, so the recording stays for review.
        let relaunched = LibraryStore(testStoreURL: url, failFirstSave: true)
        Self.libraries.append(relaunched)
        await relaunched.load()
        XCTAssertEqual(relaunched.recoveredRecordings.count, 1)
        XCTAssertTrue(relaunched.notes.isEmpty)
        XCTAssertEqual(try XCTUnwrap(relaunched.recoveredRecordings.first?.asset).duration, 0.7, accuracy: 0.35)
        XCTAssertFalse(relaunched.notices.contains { $0.id == "recovery-issue" })
        XCTAssertEqual(relaunched.notices.first?.action, .reviewRecording(try XCTUnwrap(relaunched.recoveredRecordings.first?.id)))
    }

    // MARK: Automatic recovery

    private func launch(_ url: URL, failFirstSave: Bool = false, transcriptFixture: Bool = false) async -> LibraryStore {
        let store = LibraryStore(testStoreURL: url, failFirstSave: failFirstSave, transcriptFixture: transcriptFixture)
        Self.libraries.append(store)
        await store.load()
        return store
    }

    func testRecordingCutShortByClosingJotIsSavedOnceWithALineAndTranscribed() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let first = await launch(url)
        let vault = try XCTUnwrap(first.audioVault)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1.0)
        // Jot is closed here, mid-recording. Next launch (with a generated transcript):
        let second = await launch(url, transcriptFixture: true)
        XCTAssertEqual(second.notes.count, 1)
        let note = try XCTUnwrap(second.notes.first)
        XCTAssertEqual(note.id, draft.noteID)
        XCTAssertEqual(note.content, "Recording stopped at 0:01 because Jot was closed.")
        XCTAssertTrue(second.recoveredRecordings.isEmpty)
        let card = try XCTUnwrap(second.notices.first)
        XCTAssertEqual(card.title, "Recording recovered")
        XCTAssertEqual(card.actionTitle, "Open note")
        XCTAssertEqual(card.action, .openNote(draft.noteID))
        // The recovered recording itself is transcribed, without the usual one-minute wait.
        var transcribed = false
        for _ in 0..<80 where !transcribed {
            transcribed = (try? await second.transcripts(noteID: draft.noteID))?.contains { $0.hasSavedText } ?? false
            if !transcribed { await wait(0.1) }
        }
        XCTAssertTrue(transcribed, "the recovered note was transcribed")
        // Recovery running again, and another launch, create nothing new.
        await second.recoverRecordings()
        XCTAssertEqual(second.notes.count, 1)
        let third = await launch(url)
        XCTAssertEqual(third.notes.count, 1)
        XCTAssertTrue(third.notices.isEmpty)
        let root = await vault.root
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(try XCTUnwrap(note.audio).relativePath).path))
    }

    func testASaveThatFailedIsRecoveredWithANeutralLine() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let first = await launch(url)
        let vault = try XCTUnwrap(first.audioVault)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        _ = try await vault.finish(draft) // Save got as far as encoding, then failed
        let second = await launch(url)
        XCTAssertEqual(second.notes.first?.content, "This recording was recovered after it was not saved.")
    }

    /// Jot ended after the audio file was published but before the note was committed.
    func testKillBetweenPublishAndCommitSavesOnceAndKeepsTheAudio() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let first = await launch(url)
        let vault = try XCTUnwrap(first.audioVault)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        let published = try await vault.publish(draft, title: "")
        let asset = try XCTUnwrap(published.asset)
        let second = await launch(url)
        XCTAssertEqual(second.notes.count, 1)
        XCTAssertEqual(second.notes.first?.audio, asset, "the published file is the note's audio, unchanged")
        XCTAssertTrue(second.notices.contains { $0.id == "recovered-\(draft.noteID.uuidString)" })
        let third = await launch(url)
        XCTAssertEqual(third.notes.count, 1)
        _ = try await vault.verifiedURL(asset)
    }

    /// Jot ended after the note was committed but before its recovery files were cleaned up.
    func testKillBetweenCommitAndCleanupCreatesNoDuplicate() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let first = await launch(url)
        first.skipAcknowledgeForTesting = true
        let vault = try XCTUnwrap(first.audioVault)
        let draft = try await vault.begin()
        try tone(try await vault.nextPartURL(draft), seconds: 1)
        try await first.saveRecording(try await vault.finish(draft), title: "Kept title")
        let asset = try XCTUnwrap(first.notes.first?.audio)
        let second = await launch(url)
        XCTAssertEqual(second.notes.count, 1)
        XCTAssertEqual(second.notes.first?.title, "Kept title")
        XCTAssertEqual(second.notes.first?.content, "", "a saved note is never given a recovery line")
        XCTAssertTrue(second.recoveredRecordings.isEmpty)
        XCTAssertFalse(second.notices.contains { $0.id.hasPrefix("recovered-") })
        _ = try await vault.verifiedURL(asset)
        let root = await vault.root
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("Staging/\(draft.id.uuidString).json").path), "recovery files tidied")
    }

    func testAConflictWithAnExistingNoteStillGoesToReview() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let first = await launch(url)
        let vault = try XCTUnwrap(first.audioVault)
        // A saved voice note…
        let saved = try await vault.begin()
        try tone(try await vault.nextPartURL(saved), seconds: 0.5)
        try await first.saveRecording(try await vault.finish(saved), title: "")
        let existing = try XCTUnwrap(first.notes.first)
        // …and a leftover recording whose journal claims the same note.
        let stray = AudioDraft(id: UUID(), noteID: existing.id, createdAt: .now, title: "", asset: nil, published: false)
        let root = await vault.root
        try JSONEncoder().encode(stray).write(to: root.appendingPathComponent("Staging/\(stray.id.uuidString).json"))
        let parts = root.appendingPathComponent("Staging/\(stray.id.uuidString)-parts")
        try FileManager.default.createDirectory(at: parts, withIntermediateDirectories: true)
        try tone(parts.appendingPathComponent("part-000.caf"), seconds: 0.5)
        let second = await launch(url)
        XCTAssertEqual(second.notes.count, 1, "nothing saved over the existing note")
        XCTAssertEqual(second.recoveredRecordings.map(\.id), [stray.id])
        XCTAssertEqual(second.notices.first { $0.id.hasPrefix("review-") }?.actionTitle, "Review recording")
    }

    func testARecordingWithNoReadableAudioStaysForReview() async throws {
        let url = try folder().appendingPathComponent("Library.sqlite")
        let first = await launch(url)
        let vault = try XCTUnwrap(first.audioVault)
        let draft = try await vault.begin()
        try Data(repeating: 7, count: 4096).write(to: try await vault.nextPartURL(draft))
        let second = await launch(url)
        XCTAssertTrue(second.notes.isEmpty)
        XCTAssertEqual(second.recoveredRecordings.map(\.id), [draft.id])
    }

    /// Save and Delete tapped while Resume is still reopening the microphone are refused, so
    /// capture can never be left running with nothing behind it.
    func testSaveAndDeleteAreRefusedWhileResuming() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.3)
        recorder.pause()
        recorder.resumeDelayForTesting = 0.6
        let resuming = Task { await recorder.resume() }
        for _ in 0..<40 where !recorder.isResuming { await wait(0.01) }
        XCTAssertTrue(recorder.isResuming)
        XCTAssertTrue(recorder.isBusy)
        await recorder.save()
        XCTAssertTrue(store.notes.isEmpty, "Save is refused during Resume")
        let deleted = await recorder.discard()
        XCTAssertFalse(deleted, "Delete is refused during Resume")
        XCTAssertNotNil(recorder.draft)
        await resuming.value
        XCTAssertEqual(recorder.phase, .recording)
        XCTAssertFalse(recorder.isResuming)
        await recorder.save()
        XCTAssertEqual(store.notes.count, 1)
    }

    func testInterruptionStillStopsAndSavesWhatWasRecorded() async throws {
        let (recorder, store) = try await controller()
        await recorder.start()
        await wait(0.4)
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil,
                                        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        for _ in 0..<60 where recorder.phase != .ready || recorder.notice == nil { await wait(0.05) }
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
