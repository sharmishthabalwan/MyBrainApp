import Foundation

struct AudioAsset: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let noteID: UUID
    let relativePath: String
    let createdAt: Date
    let duration: Double
    let codec: String
    let sampleRate: Double
    let channels: Int
    let byteCount: Int64
    let checksum: String

    var durationLabel: String {
        let seconds = max(1, Int(duration.rounded()))
        return "\(seconds / 60):\(String(format: "%02d", seconds % 60))"
    }

    func validate() throws {
        guard relativePath == "Files/\(id.uuidString).m4a", duration.isFinite, duration > 0, duration <= 602,
              sampleRate.isFinite, sampleRate > 0, channels == 1, codec == "aac",
              byteCount > 0, byteCount <= AudioVault.maximumBytes,
              checksum.count == 64, checksum.allSatisfy({ "0123456789abcdef".contains($0) }) else {
            throw AudioCaptureError.invalidRecording
        }
    }
}

struct AudioDraft: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let noteID: UUID
    var version: Int = 1
    let createdAt: Date
    var title: String
    var asset: AudioAsset?
    var published: Bool
}

enum AudioCaptureError: LocalizedError {
    case unavailable, invalidRecording, changedFile, permissionDenied, inputUnavailable, simulatorInputPreparation, recordingFailed, alreadySaved, recordingInProgress

    var errorDescription: String? {
        switch self {
        case .unavailable: "Audio storage could not be opened. Existing recordings have not been removed."
        case .invalidRecording: "This recording could not be opened as a complete audio file. Its files are retained for recovery."
        case .changedFile: "The audio file is missing or has changed. It has not been replaced."
        case .permissionDenied: "Microphone access is off. Allow MyBrain to use the microphone in Settings to record."
        case .simulatorInputPreparation: "Simulator couldn’t start audio input. In Device Hub, select this iPhone, open Settings, and choose your Mac microphone under Input. Then tap Record to retry."
        case .inputUnavailable:
            #if targetEnvironment(simulator)
            "No microphone input is available. Select a working audio input in Simulator and check microphone access on your Mac, then tap Record again."
            #else
            "No microphone input is available. Check the connected microphone and try recording again."
            #endif
        case .recordingFailed: "Recording could not start. No recording has been reported as saved."
        case .alreadySaved: "This recording is already saved. Open it from your library."
        case .recordingInProgress: "Save or delete the voice note you are recording before playing another one."
        }
    }
}
