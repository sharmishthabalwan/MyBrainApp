import AVFoundation
import Foundation

/// Session activation may wait on audio hardware. Keep it off the UI executor.
/// Ownership prevents a late Stop from deactivating a newer playback session.
actor AudioSessionControl {
    static let shared = AudioSessionControl()
    private var owner: UUID?

    func activateRecording(owner: UUID) throws {
        self.owner = owner
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setPreferredSampleRate(48000)
            try session.setActive(true)
        } catch { end(owner: owner); throw error }
    }

    func activatePlayback(owner: UUID) throws {
        self.owner = owner
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .spokenAudio)
            try session.setActive(true)
        } catch { end(owner: owner); throw error }
    }

    func end(owner: UUID) {
        guard self.owner == owner else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        self.owner = nil
    }
}
