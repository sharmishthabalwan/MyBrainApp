import AVFoundation
import Foundation
import SwiftUI

/// Drives the Watch's one recording screen. All saving goes through `WatchRecordingStore`.
@MainActor
final class WatchRecordingModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case recording(id: UUID, paused: Bool)
        case saving
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var saved: [WatchRecording] = []
    @Published var message: String?
    /// The recorder ended on its own (system or full storage). Resume is not offered; Save keeps the audio.
    @Published private(set) var recorderStopped = false

    let store: WatchRecordingStore
    private let makeRecorder: () -> WatchAudioRecording
    private let usesMicrophone: Bool
    private var recorder: WatchAudioRecording?
    private var interruptionObserver: NSObjectProtocol?
    private var launchStarted = false
    /// Test hook: a synthetic recorder ends by itself after this many seconds.
    var simulatedStopAfter: TimeInterval?

    init(store: WatchRecordingStore, usesMicrophone: Bool, makeRecorder: @escaping () -> WatchAudioRecording) {
        self.store = store
        self.usesMicrophone = usesMicrophone
        self.makeRecorder = makeRecorder
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor in self?.interrupted() }
        }
    }

    /// Launch configuration. `-JotWatchSyntheticAudio` records a generated tone instead of the microphone;
    /// `-JotWatchStoreName <name>` uses a separate store (UI tests never touch real recordings).
    static func fromLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> WatchRecordingModel {
        var root = WatchRecordingStore.defaultRoot()
        if let index = arguments.firstIndex(of: "-JotWatchStoreName"), index + 1 < arguments.count {
            let name = arguments[index + 1].filter { $0.isLetter || $0.isNumber }
            root = root.deletingLastPathComponent().appendingPathComponent("WatchRecordings-\(name)", isDirectory: true)
        }
        let synthetic = arguments.contains("-JotWatchSyntheticAudio")
        let model = WatchRecordingModel(store: WatchRecordingStore(root: root), usesMicrophone: !synthetic) {
            synthetic ? SyntheticWatchRecorder() as WatchAudioRecording : MicrophoneWatchRecorder()
        }
        if synthetic, let index = arguments.firstIndex(of: "-JotWatchSimulateRecorderStopAfter"),
           index + 1 < arguments.count, let seconds = TimeInterval(arguments[index + 1]) {
            model.simulatedStopAfter = seconds
        }
        return model
    }

    var elapsed: TimeInterval { recorder?.elapsed ?? 0 }

    /// Rescues unfinished drafts, then loads the waiting list. Runs once per process, off the main thread.
    /// The store never touches a draft that is being recorded, so a Record tap before this finishes is safe.
    func launch() async {
        guard !launchStarted else { return }
        launchStarted = true
        let store = store
        let outcome = await Task.detached(priority: .userInitiated) { () -> (Result<WatchRecoveryResult, Error>, [WatchRecording]?) in
            let result = Result { try store.recoverDrafts() }
            return (result, try? store.savedRecordings())
        }.value
        switch outcome.0 {
        case let .success(result):
            var parts: [String] = []
            let count = result.recovered.count
            if count > 0 { parts.append(count == 1 ? "Recovered 1 unfinished recording." : "Recovered \(count) unfinished recordings.") }
            if !result.failed.isEmpty {
                parts.append("\(result.failed.count) could not be finished yet. Their files were kept.")
            }
            if !parts.isEmpty { message = parts.joined(separator: " ") }
        case .failure:
            message = "Some unfinished recordings could not be checked. Their files were kept."
        }
        if let saved = outcome.1 { self.saved = saved }
    }

    func record() {
        guard phase == .idle else { return }
        if usesMicrophone {
            AVAudioApplication.requestRecordPermission { granted in
                Task { @MainActor in
                    if granted { self.startRecording() } else {
                        self.message = "Jot needs microphone access. Allow it in Settings > Privacy > Microphone."
                    }
                }
            }
        } else {
            startRecording()
        }
    }

    func togglePause() {
        guard case let .recording(id, paused) = phase, let recorder, !recorderStopped else { return }
        if paused {
            do {
                try recorder.resume()
                phase = .recording(id: id, paused: false)
            } catch {
                recorderStopped = true
                message = "Could not resume. Save keeps what was recorded."
            }
        } else {
            recorder.pause()
            phase = .recording(id: id, paused: true)
        }
    }

    func save() {
        guard case let .recording(id, _) = phase else { return }
        recorder?.stop()
        recorder = nil
        recorderStopped = false
        phase = .saving
        let store = store
        Task {
            // Checksum and disk syncs run off the main thread.
            let outcome = await Task.detached(priority: .userInitiated) { () -> (Bool, [WatchRecording]?) in
                let ok = (try? store.saveDraft(id)) != nil
                return (ok, try? store.savedRecordings())
            }.value
            // On failure the draft stays on disk and is recovered at next launch.
            message = outcome.0 ? nil : "Saving did not finish. The audio was kept and will be recovered."
            if let saved = outcome.1 { self.saved = saved }
            phase = .idle
        }
    }

    /// Only for the unsaved recording in progress, after the user confirmed.
    func discard() {
        guard case let .recording(id, _) = phase else { return }
        recorder?.stop()
        recorder = nil
        recorderStopped = false
        do { try store.discardDraft(id) } catch { message = "Could not discard. The audio was kept." }
        phase = .idle
        reload()
    }

    private func startRecording() {
        do {
            let draft = try store.beginDraft()
            let recorder = makeRecorder()
            recorder.onUnexpectedStop = { [weak self] in self?.recorderEnded() }
            do {
                try recorder.start(writingTo: store.draftAudioURL(draft.id))
            } catch {
                try? store.discardDraft(draft.id) // Nothing was recorded.
                throw error
            }
            self.recorder = recorder
            message = nil
            recorderStopped = false
            phase = .recording(id: draft.id, paused: false)
            if let seconds = simulatedStopAfter, let synthetic = recorder as? SyntheticWatchRecorder {
                Task { @MainActor [weak synthetic] in
                    try? await Task.sleep(for: .seconds(seconds))
                    synthetic?.simulateUnexpectedStop()
                }
            }
        } catch {
            message = "Recording could not start."
        }
    }

    /// The recorder ended on its own. Nothing is deleted: the screen says so and Save keeps the audio.
    private func recorderEnded() {
        guard case let .recording(id, _) = phase else { return }
        recorderStopped = true
        phase = .recording(id: id, paused: true)
        message = "Recording stopped by the Watch. Save keeps what was recorded."
    }

    private func interrupted() {
        guard case let .recording(id, false) = phase else { return }
        recorder?.pause()
        phase = .recording(id: id, paused: true)
        message = "Paused by another sound. Resume or Save."
    }

    private func reload() {
        saved = (try? store.savedRecordings()) ?? saved
    }
}
