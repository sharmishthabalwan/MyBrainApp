import SwiftUI

/// Review of an unfinished recording found after a relaunch (for example, a save that failed
/// or Jot being closed while paused). New recordings use the inline `RecordingPanel` instead.
struct RecordingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject var store: LibraryStore
    @StateObject private var controller: RecordingController
    @State private var confirmingDiscard = false
    @FocusState private var titleFocused: Bool

    init(store: LibraryStore, recovery: AudioDraft) {
        self.store = store
        _controller = StateObject(wrappedValue: RecordingController(store: store, recovery: recovery))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if dynamicTypeSize.isAccessibilitySize { closeButton.buttonStyle(.bordered).tint(.primary) }
                    Label("Unfinished recording", systemImage: "waveform")
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if let message = controller.message {
                        Text(message).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("recordingMessage")
                    }
                    switch controller.phase {
                    case .review, .saving, .discarding:
                        TextField("Title (optional)", text: $controller.title,
                                  prompt: Text("Title (optional)").foregroundColor(.primary.opacity(0.65)), axis: .vertical)
                            .focused($titleFocused)
                            .accessibilityLabel("Recording title, optional").accessibilityIdentifier("recordingTitleField")
                            .disabled(controller.isBusy)
                        if let asset = controller.draft?.asset {
                            Text("Duration · " + asset.durationLabel)
                            AudioPlaybackView(duration: asset.duration) { try await controller.reviewURL() }
                                .disabled(controller.isBusy)
                        }
                        Button(controller.phase == .saving ? "Saving…" : "Save recording") {
                            titleFocused = false
                            Task { await controller.save() }
                        }
                        .buttonStyle(.borderedProminent).frame(minHeight: 44).disabled(controller.isBusy)
                        .accessibilityIdentifier("saveRecordingButton")
                    case .problem:
                        Button("Try opening recording") { Task { await controller.retryOpening() } }
                            .frame(minHeight: 44).accessibilityIdentifier("retryOpeningRecording")
                    default:
                        EmptyView()
                    }
                    if controller.draft != nil {
                        Button("Delete recording") { confirmingDiscard = true }
                            .foregroundStyle(.primary).frame(minHeight: 44).disabled(controller.isBusy)
                            .accessibilityHint("Asks before removing this unsaved recording")
                            .accessibilityIdentifier("discardRecordingButton")
                    }
                }
                .padding(24).frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Recording")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !dynamicTypeSize.isAccessibilitySize {
                    ToolbarItem(placement: .cancellationAction) { closeButton }
                }
            }
            .alert("Delete this recording?", isPresented: $confirmingDiscard) {
                Button("Delete recording", role: .destructive) {
                    Task { if await controller.discard() { dismiss() } }
                }
                Button("Keep recording", role: .cancel) { }
            } message: { Text("This removes only this unsaved recording. Saved notes are kept.") }
            .interactiveDismissDisabled(controller.isBusy)
            .onChange(of: controller.lastSavedNoteID) { _, saved in if saved != nil { dismiss() } }
            .onChange(of: controller.title) { _, _ in Task { await controller.persistTitle() } }
            .onDisappear { Task { await store.recoverRecordings() } }
        }
    }

    private var closeButton: some View {
        Button("Close") { dismiss() }
            .disabled(controller.isBusy).frame(minHeight: 44).accessibilityIdentifier("closeRecordingButton")
    }
}
