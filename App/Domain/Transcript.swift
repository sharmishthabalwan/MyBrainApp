import Foundation

enum TranscriptStatus: String, Codable, Sendable {
    case pending, running, succeeded, failed
}

enum TranscriptionFailure: String, Codable, Error, LocalizedError, Sendable {
    case unsupportedOS, unsupportedDevice, unsupportedLanguage, assetsMissing
    case cancelled, interrupted, noSpeech, tooLong, recognizerFailed, sourceChanged, busy

    var errorDescription: String? {
        switch self {
        case .unsupportedOS: "On-device transcription needs iOS 26 or later. Your recording is still saved."
        case .unsupportedDevice: "Apple transcription is unavailable on this device or Simulator. Your recording is still saved."
        case .unsupportedLanguage: "English (India) transcription is unavailable on this device. Your recording is still saved."
        case .assetsMissing: "Apple’s speech model for English (India) is not on this iPhone yet. Your recording is still saved."
        case .cancelled: "Transcription was cancelled. You can retry; your recording is still saved."
        case .interrupted: "Transcription was interrupted. You can retry; your recording is still saved."
        case .noSpeech: "No speech was recognized. Your recording is still saved."
        case .tooLong: "The transcript exceeded this pilot’s size limit. Your recording is still saved."
        case .recognizerFailed: "Transcription could not finish. You can retry; your recording is still saved."
        case .sourceChanged: "The recording is missing or changed. No new transcript was saved."
        case .busy: "Another transcription is already running. Wait or cancel it first."
        }
    }
}

struct Transcript: Identifiable, Equatable, Codable, Sendable {
    static let maximumTextBytes = 2_000_000
    let id: UUID
    let noteID: UUID
    let audioAssetID: UUID
    let sourceChecksum: String
    let locale: String
    let engine: String
    let runtimeVersion: String
    let onDevice: Bool
    let createdAt: Date
    let updatedAt: Date
    let attemptID: UUID
    let status: TranscriptStatus
    let text: String
    let completedAt: Date?
    let failure: TranscriptionFailure?

    var hasSavedText: Bool { completedAt != nil && !text.isEmpty }
}

/// Captures the exact source and attempt authorized for an eventual commit.
struct TranscriptionAttempt: Equatable, Sendable {
    let transcriptID: UUID
    let attemptID: UUID
    let asset: AudioAsset
    let locale: String
    let engine: String
}

enum TranscriptionAvailability: Equatable, Sendable {
    case ready(locale: String)
    case unavailable(TranscriptionFailure)
}

protocol TranscriptionEngine: Sendable {
    var identifier: String { get }
    func availability(requestedLocale: String) async -> TranscriptionAvailability
    func transcribe(file: URL, locale: String) async throws -> String
    /// Downloads the engine's on-device model. Only ever called from an explicit user action.
    func installAssets(requestedLocale: String) async throws
}

extension TranscriptionEngine {
    func installAssets(requestedLocale: String) async throws { throw TranscriptionFailure.assetsMissing }
}
