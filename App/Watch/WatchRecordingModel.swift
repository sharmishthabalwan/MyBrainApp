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

    let store: WatchRecordingStore
    private let makeRecorder: () -> WatchAudioRecording
    private let usesMicrophone: Bool
    private var recorder: WatchAudioRecording?
    private var interruptionObserver: NSObjectProtocol?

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
        return WatchRecordingModel(store: WatchRecordingStore(root: root), usesMicrophone: !synthetic) {
            synthetic ? SyntheticWatchRecorder() as WatchAudioRecording : MicrophoneWatchRecorder()
        }
    }

    var elapsed: TimeInterval { recorder?.elapsed ?? 0 }

    /// Rescues unfinished drafts, then loads the waiting list. Call once at launch.
    func launch() {
        do {
            let rescued = try store.recoverDrafts()
            if !rescued.isEmpty {
                message = rescued.count == 1 ? "Recovered 1 unfinished recording." : "Recovered \(rescued.count) unfinished recordings."
            }
        } catch {
            message = "Some unfinished recordings could not be checked. Their files were kept."
        }
        reload()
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
        guard case let .recording(id, paused) = phase, let recorder else { return }
        if paused {
            do {
                try recorder.resume()
                phase = .recording(id: id, paused: false)
            } catch {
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
        phase = .saving
        do {
            _ = try store.saveDraft(id)
            message = nil
        } catch {
            // The draft stays on disk and is recovered at next launch.
            message = "Saving did not finish. The audio was kept and will be recovered."
        }
        phase = .idle
        reload()
    }

    /// Only for the unsaved recording in progress, after the user confirmed.
    func discard() {
        guard case let .recording(id, _) = phase else { return }
        recorder?.stop()
        recorder = nil
        do { try store.discardDraft(id) } catch { message = "Could not discard. The audio was kept." }
        phase = .idle
        reload()
    }

    private func startRecording() {
        do {
            let draft = try store.beginDraft()
            let recorder = makeRecorder()
            do {
                try recorder.start(writingTo: store.draftAudioURL(draft.id))
            } catch {
                try? store.discardDraft(draft.id) // Nothing was recorded.
                throw error
            }
            self.recorder = recorder
            message = nil
            phase = .recording(id: draft.id, paused: false)
        } catch {
            message = "Recording could not start."
        }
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
