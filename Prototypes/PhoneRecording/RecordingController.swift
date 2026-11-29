import AVFoundation
import SwiftUI
import OSLog

@MainActor
final class RecordingController: NSObject, ObservableObject, AVAudioRecorderDelegate {
    enum Phase { case saved, ready, requesting, recording, paused, finalizing, review, saving, discarding, problem }
    @Published private(set) var phase: Phase
    @Published private(set) var draft: AudioDraft?
    @Published var title: String
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var waveformLevels: [Float] = []
    private var fixtureMeterTick = 0
    @Published private(set) var message: String?
    private let store: LibraryStore
    let vault: AudioVault
    private let sessionOwner = UUID()
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var startedAt: Date?
    private var accumulated: Double = 0
    @Published private(set) var previewURL: URL?
    @Published private(set) var previewPlaying = false
    private var previewPlayer: AVAudioPlayer?
    private var previewGeneration = 0
    var isBusy: Bool { phase == .requesting || phase == .finalizing || phase == .saving || phase == .discarding }
    var isFixture: Bool {
        #if DEBUG
        return AudioTestSupport.enabled
        #else
        return false
        #endif
    }

    init(store: LibraryStore, vault: AudioVault, recovery: AudioDraft? = nil) {
        self.store = store
        self.vault = vault
        draft = recovery
        title = recovery?.title ?? ""
        phase = recovery == nil ? .ready : (recovery?.asset == nil ? .problem : .review)
        if recovery != nil && recovery?.asset == nil { message = AudioCaptureError.invalidRecording.localizedDescription }
    }

    func start() async {
        guard phase == .ready else { return }
        phase = .requesting
        message = nil
        var step = "request microphone access"
        var ownsUnstartedFile = false
        do {
            #if DEBUG
            if AudioTestSupport.denied { throw AudioCaptureError.permissionDenied }
            #endif
            if !isFixture {
                guard await AVAudioApplication.requestRecordPermission() else { throw AudioCaptureError.permissionDenied }
            }
            // Permission dismissal may briefly leave the app inactive; never start in background.
            step = "return to the foreground"
            while UIApplication.shared.applicationState == .inactive {
                try await Task.sleep(for: .milliseconds(100))
            }
            guard UIApplication.shared.applicationState == .active else { throw AudioCaptureError.recordingFailed }
            var sampleRate = 48000.0
            if !isFixture {
                step = "activate microphone input"
                sampleRate = try await AudioSessionControl.shared.activateRecording(owner: sessionOwner)
            }
            step = "create the local recording"
            let draft = try await vault.begin()
            self.draft = draft
            let url = try await vault.recordingURL(draft)
            guard UIApplication.shared.applicationState == .active else { throw AudioCaptureError.recordingFailed }
            if !isFixture {
                step = "prepare the audio encoder"
                guard UIApplication.shared.applicationState == .active else { throw AudioCaptureError.recordingFailed }
                guard !FileManager.default.fileExists(atPath: url.path) else { throw AudioCaptureError.changedFile }
                ownsUnstartedFile = true
                let recorder = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000])
                self.recorder = recorder
                recorder.delegate = self
                recorder.isMeteringEnabled = true
                guard recorder.prepareToRecord() else {
                    #if targetEnvironment(simulator)
                    throw AudioCaptureError.simulatorInputPreparation
                    #else
                    throw AudioCaptureError.recordingFailed
                    #endif
                }
                step = "protect the recording file"
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
                step = "start microphone capture"
                guard recorder.record(forDuration: 600) else { throw AudioCaptureError.recordingFailed }
            }
            accumulated = 0
            waveformLevels = []
            fixtureMeterTick = 0
            startedAt = .now
            phase = .recording
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in await self?.tick() }
            }
        } catch {
            recorder?.stop(); recorder = nil
            if !isFixture { await AudioSessionControl.shared.end(owner: sessionOwner) }
            // No successful record call occurred. Only discard this attempt's own
            // staging files, never a recovered draft or a previously recorded clip.
            if ownsUnstartedFile, let draft {
                do {
                    try await store.discardRecording(draft)
                    self.draft = nil
                } catch { /* Preserve the journal for recovery if cleanup fails. */ }
            }
            phase = draft == nil ? .ready : .problem
            let cause = error as NSError
            Logger(subsystem: "local.mybrainapp.preview", category: "Recording").error("Startup failed at \(step, privacy: .public): \(cause.domain, privacy: .public) \(cause.code)")
            if let known = error as? AudioCaptureError, known != .recordingFailed {
                message = known.errorDescription
            } else {
                message = "Couldn’t " + step + ". " + cause.localizedDescription
            }
        }
    }

    private func tick() async {
        guard phase == .recording else { return }
        elapsed = recorder?.currentTime ?? (accumulated - (startedAt?.timeIntervalSinceNow ?? 0))
        let level: Float
        if let recorder {
            recorder.updateMeters()
            // Map the latest native average power to a bounded display range.
            level = min(1, max(0, (recorder.averagePower(forChannel: 0) + 60) / 60))
        } else if isFixture {
            fixtureMeterTick += 1
            level = Float(0.1 + 0.8 * (sin(Double(fixtureMeterTick) * 0.9) + 1) / 2)
        } else { level = 0 }
        waveformLevels.append(level)
        if waveformLevels.count > 48 { waveformLevels.removeFirst(waveformLevels.count - 48) }
        if elapsed >= 600 { await stop(reason: "The ten-minute recording limit was reached. Review your recording before saving.") }
    }

    /// Preserve the existing protective auto-save on interruption/background/limit.
    func stop(reason: String? = nil) async {
        guard await finalize(reason: reason) else { return }
        _ = await save(to: store)
    }

    /// The same primary CTA changes from Record to Save. Explicit Save ends capture.
    func saveCapture() async {
        if phase == .recording || phase == .paused {
            guard await finalize() else { return }
        }
        _ = await save(to: store)
    }

    func pause() async {
        guard phase == .recording else { return }
        elapsed = recorder?.currentTime ?? (accumulated - (startedAt?.timeIntervalSinceNow ?? 0))
        accumulated = elapsed
        startedAt = nil
        recorder?.pause()
        phase = .paused // Immediate; preview preparation must not postpone Pause.
        message = nil
        // Never call vault.finish: that freezes metadata for the immutable original.
        guard let draft else { return }
        do {
            let source = try await vault.recordingURL(draft)
            guard phase == .paused, self.draft?.id == draft.id else { return }
            let snapshot = FileManager.default.temporaryDirectory.appendingPathComponent("phone-preview-\(draft.id).m4a")
            try? FileManager.default.removeItem(at: snapshot)
            #if DEBUG
            if isFixture {
                if ProcessInfo.processInfo.arguments.contains("--audio-test-preview-unavailable") { throw AudioCaptureError.invalidRecording }
                try AudioTestSupport.writeFixture(to: snapshot, duration: max(elapsed, 0.25))
            }
            else { try FileManager.default.copyItem(at: source, to: snapshot) }
            #else
            try FileManager.default.copyItem(at: source, to: snapshot)
            #endif
            let file = try AVAudioFile(forReading: snapshot)
            guard file.length > 0 else { throw AudioCaptureError.invalidRecording }
            previewURL = snapshot
        } catch {
            message = "This paused audio isn’t ready for playback yet. Resume or Save; your original recording is retained."
        }
    }

    func resume() {
        guard phase == .paused else { return }
        stopPreview(removeSnapshot: true)
        if !isFixture {
            guard let recorder, recorder.record(forDuration: max(0.1, 600 - elapsed)) else {
                message = "Couldn’t resume. Save the available audio, or try Resume again."
                return
            }
        }
        startedAt = .now
        phase = .recording
        message = nil
    }

    func togglePreview() {
        guard phase == .paused, let previewURL else { return }
        if previewPlaying { stopPreview(); return }
        do {
            // Keep the recording session/category intact while the live encoder is paused.
            let player = try AVAudioPlayer(contentsOf: previewURL)
            guard player.prepareToPlay(), player.play() else { throw AudioCaptureError.invalidRecording }
            previewPlayer = player
            previewPlaying = true
            previewGeneration += 1
            let generation = previewGeneration
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(player.duration))
                guard let self, self.previewGeneration == generation else { return }
                self.stopPreview()
            }
        } catch { message = "Paused playback could not start. Your recording is retained; Resume or Save is available." }
    }

    private func stopPreview(removeSnapshot: Bool = false) {
        previewGeneration += 1
        previewPlayer?.stop(); previewPlayer = nil
        previewPlaying = false
        if removeSnapshot {
            if let previewURL { try? FileManager.default.removeItem(at: previewURL) }
            previewURL = nil
        }
    }

    private func finalize(reason: String? = nil) async -> Bool {
        guard phase == .recording || phase == .paused, let draft else { return false }
        if phase == .recording { elapsed = recorder?.currentTime ?? (accumulated - (startedAt?.timeIntervalSinceNow ?? 0)) }
        phase = .finalizing
        stopPreview(removeSnapshot: true)
        timer?.invalidate(); timer = nil
        recorder?.delegate = nil
        recorder?.stop(); recorder = nil
        if !isFixture { await AudioSessionControl.shared.end(owner: sessionOwner) }
        do {
            #if DEBUG
            if isFixture { try AudioTestSupport.writeFixture(to: await vault.recordingURL(draft), duration: max(elapsed, 0.25)) }
            #endif
            self.draft = try await vault.finish(draft)
            phase = .review
            message = reason
            return true
        } catch {
            phase = .problem
            message = AudioCaptureError.invalidRecording.localizedDescription
            return false
        }
    }

    func persistTitle() async {
        guard let draft, !isBusy else { return }
        do { try await vault.updateTitle(draft, title: title) }
        catch { message = "The title could not be retained yet. Your recording files are still here. Try Save again." }
    }

    func save(to store: LibraryStore) async -> Bool {
        guard phase == .review, let draft else { return false }
        phase = .saving
        message = nil
        do {
            try await store.saveRecording(draft, title: title)
            self.draft = nil
            phase = .saved
            return true
        } catch {
            phase = .review
            message = "Your recording could not be saved. The audio is still here. Try Save again."
            return false
        }
    }

    func discard(from store: LibraryStore) async -> Bool {
        if phase == .recording || phase == .paused { _ = await finalize() }
        guard !isBusy else { return false }
        guard let draft else { return true }
        let previous = phase
        phase = .discarding // Serialize Discard against Save while file/DB checks suspend.
        do {
            try await store.discardRecording(draft)
            self.draft = nil
            phase = .ready
            return true
        } catch {
            phase = previous
            message = (error as? LocalizedError)?.errorDescription ?? AudioCaptureError.unavailable.localizedDescription
            return false
        }
    }

    func retryOpening() async {
        guard let draft, phase == .problem else { return }
        do { self.draft = try await vault.finish(draft); message = nil; phase = .review }
        catch { message = AudioCaptureError.invalidRecording.localizedDescription }
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            await self?.stop(reason: flag ? "Recording stopped. Review it before saving." : "Recording was interrupted. Review any available audio before saving.")
        }
    }

    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor [weak self] in await self?.stop(reason: "Recording was interrupted. Review any available audio before saving.") }
    }
}

#if DEBUG
/// Fixture/denial hooks only operate with an explicit isolated UI-test store.
enum AudioTestSupport {
    private static var isolated: Bool {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--ui-test-store"), args.indices.contains(i + 1) else { return false }
        return UUID(uuidString: args[i + 1]) != nil
    }
    static var enabled: Bool { isolated && ProcessInfo.processInfo.arguments.contains("--audio-test-fixture") }
    static var denied: Bool { isolated && ProcessInfo.processInfo.arguments.contains("--audio-test-denied") }
    static func writeFixture(to url: URL, duration: Double = 2) throws {
        try autoreleasepool {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000])
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(max(12000, Int(duration * 48000)))),
                  let samples = buffer.floatChannelData?[0] else { throw AudioCaptureError.invalidRecording }
            buffer.frameLength = buffer.frameCapacity
            for i in 0..<Int(buffer.frameLength) { samples[i] = Float(sin(Double(i) * 2 * .pi * 440 / 48000)) * 0.05 }
            try file.write(from: buffer)
        }
    }
}
#endif
