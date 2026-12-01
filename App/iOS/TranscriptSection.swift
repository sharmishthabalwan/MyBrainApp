import SwiftUI

struct TranscriptSection: View {
    @ObservedObject var store: LibraryStore
    let asset: AudioAsset

    @Environment(\.scenePhase) private var scenePhase
    @State private var availability: TranscriptionAvailability?
    @State private var transcripts: [Transcript] = []
    @State private var message: String?
    @State private var runID: UUID?
    @State private var installing = false

    private var saved: Transcript? {
        transcripts.filter(\.hasSavedText).max { ($0.completedAt ?? .distantPast) < ($1.completedAt ?? .distantPast) }
    }

    private var latest: Transcript? {
        transcripts.max { $0.updatedAt < $1.updatedAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Transcript")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if store.showsTranscriptionFixture {
                Text("Generated test transcript")
                    .font(.footnote)
                    .accessibilityIdentifier("transcriptFixtureNotice")
            }
            if let saved {
                Text(localeName(saved.locale))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text(saved.text)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("savedTranscript")
            }
            if let message {
                Text(message)
                    .font(.footnote)
                    .accessibilityIdentifier("transcriptionMessage")
            }
            if runID == nil, store.autoTranscribingAssetID == asset.id {
                ProgressView("Transcribing automatically…")
                    .accessibilityIdentifier("autoTranscribingProgress")
            } else if runID != nil {
                ProgressView("Transcribing…")
                Button("Cancel transcription") {
                    Task { await store.cancelTranscription() }
                }
                .accessibilityIdentifier("cancelTranscriptionButton")
            } else {
                switch availability {
                case .ready(let locale):
                    let label = latest?.status == .failed ? "Retry transcription" : saved == nil ? "Transcribe" : "Transcribe again"
                    Button(label) { runID = UUID() }
                        .buttonStyle(.bordered)
                        .tint(.primary)
                        .disabled(scenePhase != .active)
                        .accessibilityIdentifier("transcribeButton")
                    if saved?.locale != locale {
                        Text(localeName(locale)).font(.footnote).foregroundStyle(.secondary)
                    }
                case .unavailable(let reason):
                    Text(reason.localizedDescription)
                        .font(.footnote)
                        .accessibilityIdentifier("transcriptionUnavailable")
                    if reason == .assetsMissing {
                        if installing {
                            ProgressView("Downloading speech model…")
                        } else {
                            Text("Downloading it from Apple needs an internet connection once. Transcription then runs on this iPhone.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Button("Download speech model") { Task { await install() } }
                                .buttonStyle(.bordered)
                                .tint(.primary)
                                .accessibilityIdentifier("downloadSpeechModelButton")
                        }
                    }
                case nil:
                    if message == nil { ProgressView("Checking transcription…") }
                }
            }
        }
        .task(id: store.notesRevision) { await load() }
        .task(id: runID) {
            guard runID != nil else { return }
            await run()
        }
    }

    private func load() async {
        do {
            transcripts = try await store.transcripts(noteID: asset.noteID)
            message = latest?.failure?.localizedDescription
            availability = try await store.transcriptionAvailability()
        } catch {
            message = "Transcription could not load. Your recording is still saved. Reopen the app to retry."
        }
    }

    private func install() async {
        guard !installing else { return }
        installing = true
        defer { installing = false }
        message = nil
        do {
            availability = try await store.installTranscriptionModel()
        } catch {
            message = "The speech model could not be downloaded. Check your connection and try again. Your recording is still saved."
        }
    }

    private func run() async {
        defer { runID = nil }
        guard scenePhase == .active, !Task.isCancelled else { return }
        message = nil
        do {
            let result = try await store.transcribe(asset)
            transcripts.removeAll { $0.id == result.id }
            transcripts.append(result)
        } catch {
            if let failure = error as? TranscriptionFailure {
                switch failure {
                case .unsupportedOS, .unsupportedDevice, .unsupportedLanguage, .assetsMissing:
                    availability = .unavailable(failure)
                default:
                    message = failure.localizedDescription
                }
            } else {
                message = "Transcription could not be saved. Your recording is still saved. Try again."
            }
            if let values = try? await store.transcripts(noteID: asset.noteID) {
                transcripts = values
            }
        }
    }

    private func localeName(_ identifier: String) -> String {
        Locale.current.localizedString(forIdentifier: identifier) ?? identifier
    }
}
