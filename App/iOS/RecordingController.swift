import AVFoundation
import SwiftUI
import OSLog

@MainActor
final class RecordingController: NSObject, ObservableObject, AVAudioRecorderDelegate {
    enum Phase { case saved, ready, requesting, recording, finalizing, review, saving, discarding, problem }
    @Published private(set) var phase: Phase
    @Published private(set) var draft: AudioDraft?
    @Published var title: String
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var message: String?
    private let store: LibraryStore
    let vault: AudioVault
    private let sessionOwner = UUID()
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var startedAt: Date?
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
        elapsed = recorder?.currentTime ?? -(startedAt?.timeIntervalSinceNow ?? 0)
        if elapsed >= 600 { await stop(reason: "The ten-minute recording limit was reached. Review your recording before saving.") }
    }

    func stop(reason: String? = nil) async {
        guard await finalize(reason: reason) else { return }
        _ = await save(to: store)
    }

    private func finalize(reason: String? = nil) async -> Bool {
        guard phase == .recording, let draft else { return false }
        phase = .finalizing
        timer?.invalidate(); timer = nil
        recorder?.delegate = nil
        recorder?.stop(); recorder = nil
        if !isFixture { await AudioSessionControl.shared.end(owner: sessionOwner) }
        do {
            #if DEBUG
            if isFixture { try AudioTestSupport.writeFixture(to: await vault.recordingURL(draft)) }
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
        if phase == .recording { _ = await finalize() }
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
    static func writeFixture(to url: URL) throws {
        try autoreleasepool {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000])
            guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 96000),
                  let samples = buffer.floatChannelData?[0] else { throw AudioCaptureError.invalidRecording }
            buffer.frameLength = 96000
            for i in 0..<96000 { samples[i] = Float(sin(Double(i) * 2 * .pi * 440 / 48000)) * 0.05 }
            try file.write(from: buffer)
        }
    }
}
#endif
