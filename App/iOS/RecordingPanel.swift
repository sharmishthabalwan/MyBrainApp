import SwiftUI

/// The capture bar grows into this panel in place when recording starts: duration and waveform on
/// top, Delete · Pause/Resume · Save below. Save sits where the record button was.
struct RecordingPanel: View {
    @ObservedObject var controller: RecordingController
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var confirmingDelete = false

    private static let accent = Color(red: 243 / 255, green: 61 / 255, blue: 103 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if controller.isFixture {
                Text("Generated test audio · microphone off")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("audioFixtureNotice")
            }
            if let message = controller.message {
                Text(message).font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("recordingMessage")
            }
            statusRow
            controlRow
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .jotGlass(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .frame(maxWidth: 500)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        // Like the system tab bar, the control bar stops growing at the larger accessibility sizes
        // so the timer and all three controls stay on screen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .alert("Delete this recording?", isPresented: $confirmingDelete) {
            Button("Delete recording", role: .destructive) { Task { _ = await controller.discard() } }
            Button("Keep recording", role: .cancel) { }
        } message: {
            Text("This removes only this unsaved recording. It stays paused if you keep it.")
        }
    }

    private var timeLabel: String { Self.format(controller.elapsed) }

    static func format(_ seconds: Double) -> String {
        let whole = max(0, Int(seconds))
        return "\(whole / 60):\(String(format: "%02d", whole % 60))"
    }

    @ViewBuilder
    private var statusRow: some View {
        HStack(spacing: 10) {
            switch controller.phase {
            case .requesting:
                ProgressView().accessibilityLabel("Starting recording")
                Text("Starting…").foregroundStyle(.secondary)
            case .recording:
                Circle().fill(Self.accent).frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                statusText("Recording")
                RecordingWaveform(levels: controller.levels, progress: nil)
            case .paused:
                Button {
                    controller.togglePreview()
                } label: {
                    Image(systemName: controller.previewPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .disabled(!controller.previewReady)
                .accessibilityLabel(controller.previewPlaying ? "Pause playback" : "Play what you recorded")
                .accessibilityIdentifier("playPausedRecordingButton")
                TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                    RecordingWaveform(levels: controller.levels,
                                      progress: controller.elapsed > 0 ? min(1, controller.previewTime / controller.elapsed) : 0)
                }
                statusText("Paused")
            case .saving, .discarding:
                ProgressView()
                Text(controller.phase == .saving ? "Saving…" : "Deleting…").foregroundStyle(.secondary)
            case .review, .problem:
                statusText("Not saved yet")
                Spacer()
            case .ready:
                EmptyView()
            }
        }
        .frame(minHeight: 44)
    }

    private func statusText(_ state: String) -> some View {
        Text(timeLabel)
            .font(.body.monospacedDigit())
            .accessibilityLabel("\(state) \(timeLabel)")
            .accessibilityIdentifier("recordingStatus")
    }

    private var controlRow: some View {
        HStack {
            Button {
                if controller.phase == .recording { controller.pause() }
                confirmingDelete = true
            } label: {
                Image(systemName: "trash").font(.title3)
                    .frame(width: 48, height: 48)
                    .jotGlass(in: Circle(), interactive: true)
                    .contentShape(Circle())
            }
            .disabled(controller.isBusy || controller.draft == nil)
            .accessibilityLabel("Delete recording")
            .accessibilityHint("Pauses and asks before deleting")
            .accessibilityIdentifier("discardRecordingButton")

            Spacer()
            if controller.isCapturing {
                Button {
                    if controller.phase == .recording { controller.pause() }
                    else { Task { await controller.resume() } }
                } label: {
                    Image(systemName: controller.phase == .recording ? "pause.fill" : "mic.fill")
                        .font(.title2)
                        .foregroundStyle(Self.accent)
                        .frame(width: 56, height: 56)
                        .jotGlass(in: Circle(), interactive: true)
                        .contentShape(Circle())
                }
                .disabled(controller.isResuming)
                .accessibilityLabel(controller.phase == .recording ? "Pause recording" : "Resume recording")
                .accessibilityIdentifier("pauseResumeRecordingButton")
            }
            Spacer()

            Button {
                Task { await controller.save() }
            } label: {
                Image(systemName: "checkmark")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 56)
                    .jotGlass(in: Circle(), interactive: true, tint: Self.accent)
                    .contentShape(Circle())
            }
            .disabled(controller.isBusy || !(controller.isCapturing || controller.phase == .review))
            .accessibilityLabel("Save voice note")
            .accessibilityHint("Ends the recording and saves it as a new note")
            .accessibilityIdentifier("saveRecordingButton")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }
}

/// Recent signal levels, newest on the right. While paused, `progress` tints the played portion.
struct RecordingWaveform: View {
    let levels: [Float]
    let progress: Double?
    private let bars = 40

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(0..<bars, id: \.self) { index in
                let offset = index - (bars - levels.count)
                let level = offset >= 0 ? levels[offset] : 0
                let played = progress.map { Double(index) / Double(bars) < $0 } ?? false
                Capsule()
                    .fill(played ? Color(red: 243 / 255, green: 61 / 255, blue: 103 / 255) : Color.primary.opacity(0.55))
                    .frame(maxWidth: .infinity)
                    .frame(height: max(3, CGFloat(level) * 28))
            }
        }
        .frame(height: 30)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Recording level")
        .accessibilityValue(levels.last.map { "\(Int($0 * 100)) percent" } ?? "Silent")
        .accessibilityIdentifier("recordingWaveform")
    }
}

/// Liquid Glass on iOS 26 and later; the thinnest system material before that.
extension View {
    @ViewBuilder
    func jotGlass<S: Shape>(in shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else if let tint {
            self.background(tint, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }
}
