import AVFoundation
import SwiftUI

@MainActor
final class RecordingController: NSObject, ObservableObject, AVAudioRecorderDelegate {
    enum Phase { case ready, requesting, recording, finalizing, review, saving, discarding, problem }
    @Published private(set) var phase: Phase
    @Published private(set) var draft: AudioDraft?
    @Published var title: String
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var message: String?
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

    init(vault: AudioVault, recovery: AudioDraft? = nil) {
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
        do {
            #if DEBUG
            if AudioTestSupport.denied { throw AudioCaptureError.permissionDenied }
            #endif
            if !isFixture {
                guard await AVAudioApplication.requestRecordPermission() else { throw AudioCaptureError.permissionDenied }
            }
            // Permission dismissal may briefly leave the app inactive; never start in background.
            for _ in 0..<20 {
                if UIApplication.shared.applicationState != .inactive { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            guard UIApplication.shared.applicationState == .active else { throw AudioCaptureError.recordingFailed }
            let draft = try await vault.begin()
            self.draft = draft
            let url = try await vault.recordingURL(draft)
            guard UIApplication.shared.applicationState == .active else { throw AudioCaptureError.recordingFailed }
            if !isFixture {
                try await AudioSessionControl.shared.activateRecording(owner: sessionOwner)
                guard UIApplication.shared.applicationState == .active else { throw AudioCaptureError.recordingFailed }
                guard !FileManager.default.fileExists(atPath: url.path) else { throw AudioCaptureError.changedFile }
                let recorder = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000])
                self.recorder = recorder
                recorder.delegate = self
                guard recorder.prepareToRecord() else { throw AudioCaptureError.recordingFailed }
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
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
            phase = draft == nil ? .ready : .problem
            message = (error as? AudioCaptureError)?.errorDescription ?? AudioCaptureError.recordingFailed.localizedDescription
        }
    }

    private func tick() async {
        guard phase == .recording else { return }
        elapsed = recorder?.currentTime ?? -(startedAt?.timeIntervalSinceNow ?? 0)
        if elapsed >= 600 { await stop(reason: "The ten-minute recording limit was reached. Review your recording before saving.") }
    }

    func stop(reason: String? = nil) async {
        guard phase == .recording, let draft else { return }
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
        } catch {
            phase = .problem
            message = AudioCaptureError.invalidRecording.localizedDescription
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
            phase = .ready
            return true
        } catch {
            phase = .review
            message = "Your recording could not be saved. The audio is still here. Try Save again."
            return false
        }
    }

    func discard(from store: LibraryStore) async -> Bool {
        if phase == .recording { await stop() }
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
