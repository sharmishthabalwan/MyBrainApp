import AVFoundation
import SwiftUI

/// Isolated phone-control overlay. Capture/storage stay in the existing V6 pipeline.
struct RecordingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var store: LibraryStore
    @StateObject private var controller: RecordingController
    @State private var confirmingDiscard = false
    private let startsOnOpen: Bool

    init(store: LibraryStore, vault: AudioVault, recovery: AudioDraft? = nil, autoStart: Bool = true) {
        startsOnOpen = autoStart && recovery == nil
        self.store = store
        _controller = StateObject(wrappedValue: RecordingController(store: store, vault: vault, recovery: recovery))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if controller.isFixture {
                        Text("Generated test audio. Microphone off.")
                            .font(.footnote).accessibilityIdentifier("audioFixtureNotice")
                    }
                    Label("Voice recording", systemImage: "waveform").font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(status).font(.title.monospacedDigit())
                        .accessibilityIdentifier("recordingStatus")
                    if controller.phase == .recording || controller.phase == .paused {
                        RecordingWaveform(levels: controller.waveformLevels, synthetic: controller.isFixture)
                    }
                    if let message = controller.message {
                        Text(message).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("recordingMessage")
                    }
                    if controller.phase == .requesting || controller.phase == .finalizing || controller.phase == .saving {
                        ProgressView(controller.phase == .saving ? "Saving…" : "Preparing audio…")
                    }
                    TextField("Title (optional)", text: $controller.title)
                        .accessibilityIdentifier("recordingTitleField")
                        .disabled(controller.isBusy)
                    if controller.phase == .paused {
                        Text("Paused time isn’t added to your recording.").font(.footnote)
                        Button(controller.previewPlaying ? "Stop preview" : "Play paused recording", systemImage: controller.previewPlaying ? "stop.fill" : "play.fill") {
                            controller.togglePreview()
                        }
                        .buttonStyle(.bordered).tint(.primary).frame(minHeight: 44)
                        .disabled(controller.previewURL == nil)
                        .accessibilityIdentifier("playPausedRecordingButton")
                    }
                    if controller.phase == .review, let draft = controller.draft, let asset = draft.asset {
                        AudioPlaybackView(duration: asset.duration) { try await controller.vault.previewURL(draft) }
                    }
                    if controller.phase == .problem {
                        Button("Try opening recording") { Task { await controller.retryOpening() } }
                            .frame(minHeight: 44).accessibilityIdentifier("retryOpeningRecording")
                    }
                    HStack(spacing: 16) {
                        if controller.draft != nil {
                            Button("Delete", systemImage: "trash") { requestDelete() }
                                .accessibilityIdentifier("discardRecordingButton")
                                .accessibilityHint("Pauses and asks before deleting this unsaved recording")
                                .disabled(controller.isBusy)
                        }
                        if controller.phase == .recording || controller.phase == .paused {
                            Button(controller.phase == .recording ? "Pause" : "Resume", systemImage: controller.phase == .recording ? "pause.fill" : "mic.fill") {
                                if controller.phase == .recording { Task { await controller.pause() } }
                                else { controller.resume() }
                            }
                            .accessibilityIdentifier("pauseResumeRecordingButton")
                        }
                    Button(controller.phase == .ready ? "Record" : "Save", systemImage: controller.phase == .ready ? "mic.fill" : "checkmark") {
                        Task {
                            if controller.phase == .ready { await controller.start() }
                            else { await controller.saveCapture() }
                        }
                    }
                    .buttonStyle(.borderedProminent).frame(minHeight: 50)
                    .disabled(![.ready, .recording, .paused, .review].contains(controller.phase))
                    .accessibilityIdentifier(controller.phase == .ready ? "startRecordingButton" : "saveRecordingButton")
                    }
                    .buttonStyle(.bordered).tint(.primary).frame(minHeight: 44)
                    Text("Up to ten minutes. Save ends this recording and creates a new note. Leaving the app or an audio interruption keeps the existing automatic save protection.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Record").navigationBarTitleDisplayMode(.inline)
            .task { if startsOnOpen { await controller.start() } }
            .toolbar { ToolbarItem(placement: .cancellationAction) {
                Button("Close") { if controller.draft != nil { requestDelete() } else { dismiss() } }
                    .disabled(controller.isBusy).frame(minHeight: 44).accessibilityIdentifier("closeRecordingButton")
            } }
            .alert("Delete this unsaved recording?", isPresented: $confirmingDiscard) {
                Button("Delete recording", role: .destructive) {
                    Task { if await controller.discard(from: store) { dismiss() } }
                }
                Button("Keep recording", role: .cancel) { }
            } message: { Text("This removes only this unsaved draft. Saved recordings are kept. Cancel leaves the draft paused.") }
            .interactiveDismissDisabled(controller.draft != nil || controller.isBusy)
            .onChange(of: controller.phase) { _, phase in if phase == .saved { dismiss() } }
            .onChange(of: controller.title) { _, _ in Task { await controller.persistTitle() } }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { Task { await controller.stop(reason: "Saved after leaving the app. Any save error retains the audio for retry.") } }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
                if let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   type == AVAudioSession.InterruptionType.began.rawValue {
                    Task { await controller.stop(reason: "Recording interrupted; available audio retained.") }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { note in
                if let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                   reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    Task { await controller.stop(reason: "Microphone changed; available audio retained.") }
                }
            }
            .onDisappear { Task { await controller.stop(); await store.recoverRecordings() } }
        }
    }

    private var status: String {
        let time = "\(Int(controller.elapsed) / 60):\(String(format: "%02d", Int(controller.elapsed) % 60))"
        switch controller.phase {
        case .recording: return "Recording · " + time
        case .paused: return "Paused · " + time
        case .ready: return "Ready to record"
        case .review: return "Ready to save"
        case .saved: return "Saved"
        default: return time
        }
    }

    private func requestDelete() {
        Task { await controller.pause(); confirmingDiscard = true }
    }
}

/// Forty-eight recent display levels, held unchanged while capture is paused.
private struct RecordingWaveform: View {
    let levels: [Float]
    let synthetic: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<48, id: \.self) { index in
                    let offset = index - (48 - levels.count)
                    let level = offset >= 0 ? levels[offset] : 0
                    Capsule().fill(Color.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: CGFloat(max(0.035, level)) * 64)
                }
            }
            .frame(height: 64)
            if synthetic { Text("Synthetic waveform · microphone off").font(.caption) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(synthetic ? "Synthetic recording waveform" : "Recording waveform")
        .accessibilityValue(levels.last.map { "\(Int($0 * 100)) percent signal level" } ?? "No signal yet")
        .accessibilityIdentifier("recordingWaveform")
    }
}
