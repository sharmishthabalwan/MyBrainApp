import AVFoundation
import SwiftUI

@MainActor
final class AudioPlaybackModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var isPlaying = false
    @Published private(set) var error: String?
    @Published private(set) var isLoading = false
    private var generation = 0
    private var sessionOwner: UUID?
    private var player: AVAudioPlayer?
    var currentTime: Double { player?.currentTime ?? 0 }

    func toggle(resolve: () async throws -> URL) async {
        guard !isLoading else { return }
        if isPlaying {
            player?.pause(); isPlaying = false
            releaseSession()
            return
        }
        generation += 1
        let attempt = generation
        isLoading = true
        defer { if generation == attempt { isLoading = false } }
        do {
            let url = try await resolve() // Check the original before each playback/resume.
            guard generation == attempt, !Task.isCancelled else { return }
            if player?.url != url {
                player = try AVAudioPlayer(contentsOf: url)
                player?.delegate = self
            }
            let owner = UUID()
            sessionOwner = owner
            try await AudioSessionControl.shared.activatePlayback(owner: owner)
            guard generation == attempt, !Task.isCancelled else {
                await AudioSessionControl.shared.end(owner: owner)
                return
            }
            guard player?.prepareToPlay() == true, player?.play() == true else { throw AudioCaptureError.invalidRecording }
            error = nil
            isPlaying = true
        } catch {
            guard generation == attempt, !Task.isCancelled else { return }
            stop()
            self.error = (error as? AudioCaptureError)?.errorDescription ?? AudioCaptureError.invalidRecording.localizedDescription
        }
    }

    func stop() {
        generation += 1
        isLoading = false
        player?.stop()
        player = nil
        isPlaying = false
        releaseSession()
    }

    private func releaseSession() {
        guard let owner = sessionOwner else { return }
        sessionOwner = nil
        Task { await AudioSessionControl.shared.end(owner: owner) }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identity = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let current = self.player, ObjectIdentifier(current) == identity else { return }
            self.stop()
            if !flag { self.error = AudioCaptureError.invalidRecording.localizedDescription }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let identity = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let current = self.player, ObjectIdentifier(current) == identity else { return }
            self.stop()
            self.error = AudioCaptureError.invalidRecording.localizedDescription
        }
    }
}

struct AudioPlaybackView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = AudioPlaybackModel()
    let duration: Double
    let resolveURL: @MainActor () async throws -> URL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(model.isPlaying ? "Pause playback" : "Play recording", systemImage: model.isPlaying ? "pause.fill" : "play.fill") {
                Task { await model.toggle(resolve: resolveURL) }
            }
            .buttonStyle(.bordered)
            .tint(.primary)
            .frame(minHeight: 44)
            .accessibilityIdentifier("playRecordingButton")
            .disabled(model.isLoading)
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                ProgressView("Playback", value: min(model.currentTime, duration), total: max(duration, 0.01))
                    .accessibilityValue("\(Int(model.currentTime)) of \(Int(duration.rounded())) seconds")
            }
            if let error = model.error {
                Text(error).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("audioPlaybackError")
            }
        }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { model.stop() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in model.stop() }
    }
}
