import AVFoundation
import SwiftUI

struct RecordingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var store: LibraryStore
    @StateObject private var controller: RecordingController
    @State private var confirmingDiscard = false
    private let startsOnOpen: Bool
    @FocusState private var titleFocused: Bool

    init(store: LibraryStore, vault: AudioVault, recovery: AudioDraft? = nil) {
        startsOnOpen = recovery == nil
        self.store = store
        _controller = StateObject(wrappedValue: RecordingController(store: store, vault: vault, recovery: recovery))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if dynamicTypeSize.isAccessibilitySize { closeButton.buttonStyle(.bordered).tint(.primary) }
                    Label("Voice recording", systemImage: "waveform")
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if let message = controller.message {
                        Text(message).fixedSize(horizontal: false, vertical: true)
                            .id("recordingFeedback").accessibilityIdentifier("recordingMessage")
                    }
                    switch controller.phase {
                    case .saved:
                        Text("Recording saved")
                    case .ready:
                        Text("Record on this iPhone, and your audio saves automatically when recording stops. Recordings stay local. Up to ten minutes per recording.")
                        Button("Record", systemImage: "mic.fill") { Task { await controller.start() } }
                            .buttonStyle(.borderedProminent).frame(minHeight: 44).accessibilityIdentifier("startRecordingButton")
                    case .requesting:
                        ProgressView("Preparing to record…")
                    case .recording:
                        Text("Recording · \(Int(controller.elapsed) / 60):\(String(format: "%02d", Int(controller.elapsed) % 60))")
                            .monospacedDigit().accessibilityIdentifier("recordingStatus")
                        Button("Stop recording", systemImage: "stop.fill") { Task { await controller.stop() } }
                            .buttonStyle(.borderedProminent).frame(minHeight: 44).accessibilityIdentifier("stopRecordingButton")
                    case .finalizing:
                        ProgressView("Preparing your audio…")
                    case .discarding:
                        ProgressView("Discarding this unsaved recording…")
                    case .review, .saving:
                        TextField("Title (optional)", text: $controller.title,
                                  prompt: Text("Title (optional)").foregroundColor(.primary.opacity(0.65)), axis: .vertical)
                            .focused($titleFocused)
                            .accessibilityLabel("Recording title, optional").accessibilityIdentifier("recordingTitleField")
                            .disabled(controller.isBusy)
                        if let draft = controller.draft, let asset = draft.asset {
                            Text("Duration · " + asset.durationLabel)
                            AudioPlaybackView(duration: asset.duration) { try await controller.vault.previewURL(draft) }
                                .disabled(controller.isBusy)
                        }
                        Text("Audio only. Transcription isn’t available yet.").font(.footnote)
                        Button(controller.isBusy ? "Saving…" : "Save recording") {
                            titleFocused = false
                            Task { _ = await controller.save(to: store) }
                        }
                        .buttonStyle(.borderedProminent).frame(minHeight: 44).disabled(controller.isBusy)
                        .accessibilityIdentifier("saveRecordingButton")
                    case .problem:
                        Button("Try opening recording") { Task { await controller.retryOpening() } }
                            .frame(minHeight: 44).accessibilityIdentifier("retryOpeningRecording")
                    }
                    if controller.draft != nil {
                        Button("Discard recording") { confirmingDiscard = true }
                            .foregroundStyle(.primary).frame(minHeight: 44).disabled(controller.isBusy)
                            .accessibilityHint("Asks before removing this unsaved recording")
                            .accessibilityIdentifier("discardRecordingButton")
                    }
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: controller.message) { _, message in
                guard message != nil else { return }
                Task { @MainActor in
                    await Task.yield()
                    scroll.scrollTo("recordingFeedback", anchor: .top)
                }
            }
            }
            .safeAreaInset(edge: .top) {
                if controller.isFixture {
                    Text("Generated test audio. Microphone off.")
                        .font(.footnote).foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24).padding(.vertical, 8)
                        .background(.background)
                        .accessibilityIdentifier("audioFixtureNotice")
                }
            }
            .task { if startsOnOpen { await controller.start() } }
            .modifier(RecordingEdgeContrast())
            .toolbarBackground(.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationTitle("Record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !dynamicTypeSize.isAccessibilitySize {
                    ToolbarItem(placement: .cancellationAction) { closeButton }
                }
            }
            .alert("Discard this unsaved recording?", isPresented: $confirmingDiscard) {
                Button("Discard recording", role: .destructive) {
                    Task { if await controller.discard(from: store) { dismiss() } }
                }
                Button("Keep recording", role: .cancel) { }
            } message: { Text("This removes only this unsaved recording. Saved recordings are kept.") }
            .interactiveDismissDisabled(controller.draft != nil || controller.isBusy)
            .onChange(of: controller.phase) { _, phase in
                if phase == .saved { dismiss() }
            }
            .onChange(of: controller.title) { _, _ in Task { await controller.persistTitle() } }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { Task { await controller.stop(reason: "Recording stopped when you left the app. Review it before saving.") } }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
                if let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   type == AVAudioSession.InterruptionType.began.rawValue {
                    Task { await controller.stop(reason: "Recording was interrupted. Review the available audio before saving.") }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { note in
                if let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                   reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                    Task { await controller.stop(reason: "The microphone connection changed. Review the available audio before saving.") }
                }
            }
            .onDisappear {
                Task { await controller.stop(); await store.recoverRecordings() }
            }
        }
    }
    private var closeButton: some View {
        Button("Close") {
            if controller.draft != nil { confirmingDiscard = true } else { dismiss() }
        }
        .disabled(controller.isBusy).frame(minHeight: 44).accessibilityIdentifier("closeRecordingButton")
    }

}

/// Keep partially scrolling text/controls from fading into the bar at large text sizes.
private struct RecordingEdgeContrast: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.scrollEdgeEffectHidden() }
        else { content }
    }
}
