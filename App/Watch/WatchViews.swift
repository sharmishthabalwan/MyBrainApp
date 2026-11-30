import SwiftUI

struct WatchHomeView: View {
    @ObservedObject var model: WatchRecordingModel

    var body: some View {
        NavigationStack {
            Group {
                switch model.phase {
                case .idle: idle
                case let .recording(_, paused): WatchRecordingControls(model: model, paused: paused)
                case .saving: ProgressView("Saving")
                }
            }
        }
    }

    private var idle: some View {
        // No title while recording: the timer needs the space.
        ScrollView {
            VStack(spacing: 10) {
                Button(action: model.record) {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 96)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .accessibilityLabel("Record")
                .accessibilityIdentifier("watch.record")

                if let message = model.message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("watch.message")
                }

                NavigationLink {
                    WatchWaitingList(recordings: model.saved)
                } label: {
                    HStack {
                        Label("Waiting for phone", systemImage: "iphone.and.arrow.forward")
                            .font(.footnote)
                        Spacer()
                        Text("\(model.saved.count)")
                            .font(.footnote.monospacedDigit().bold())
                            .accessibilityIdentifier("watch.waiting.count")
                    }
                }
                .accessibilityIdentifier("watch.waiting")
            }
        }
        .navigationTitle("Jot")
    }
}

struct WatchRecordingControls: View {
    @ObservedObject var model: WatchRecordingModel
    let paused: Bool
    @State private var confirmingDiscard = false

    var body: some View {
        // Scrolls only when a message needs the extra room.
        ScrollView {
        VStack(spacing: 8) {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                Text(Duration.seconds(model.elapsed).formatted(.time(pattern: .minuteSecond)))
                    .font(.system(size: 34, weight: .semibold).monospacedDigit())
                    .accessibilityIdentifier("watch.elapsed")
            }
            Text(model.recorderStopped ? "Stopped" : paused ? "Paused" : "Recording")
                .font(.footnote)
                .foregroundStyle(paused ? Color.secondary : Color.red)
                .accessibilityIdentifier("watch.status")

            HStack(spacing: 8) {
                Button(role: .destructive) { confirmingDiscard = true } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Discard recording")
                .accessibilityIdentifier("watch.discard")

                if !model.recorderStopped {
                    Button(action: model.togglePause) {
                        Image(systemName: paused ? "record.circle" : "pause.fill")
                    }
                    .accessibilityLabel(paused ? "Resume" : "Pause")
                    .accessibilityIdentifier(paused ? "watch.resume" : "watch.pause")
                }
            }

            Button(action: model.save) {
                Text("Save").bold().frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
            .accessibilityIdentifier("watch.save")

            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("watch.message")
            }
        }
        }
        .confirmationDialog("Discard this recording?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive, action: model.discard)
                .accessibilityIdentifier("watch.discard.confirm")
            Button("Keep recording", role: .cancel) {}
        } message: {
            Text("The audio will be deleted.")
        }
    }
}

struct WatchWaitingList: View {
    let recordings: [WatchRecording]

    var body: some View {
        List {
            Section {
                ForEach(recordings) { recording in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(recording.startedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.footnote)
                        HStack(spacing: 4) {
                            Text(Duration.seconds(recording.duration).formatted(.time(pattern: .minuteSecond)))
                                .monospacedDigit()
                            if recording.recovered { Text("· recovered") }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("watch.waiting.row")
                }
            } header: {
                Text(recordings.count == 1 ? "1 recording" : "\(recordings.count) recordings")
            } footer: {
                Text("Kept on this Watch. Sending to the iPhone comes in a later version.")
            }
        }
        .navigationTitle("Waiting")
        .overlay {
            if recordings.isEmpty { Text("No recordings yet").foregroundStyle(.secondary) }
        }
    }
}
