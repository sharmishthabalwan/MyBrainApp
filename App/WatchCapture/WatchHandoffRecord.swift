import Foundation

/// The record the iPhone will receive for each Watch recording.
///
/// Defined here so the Watch store and a later phone-transfer step agree on one shape.
/// Nothing sends or receives it yet: this milestone has no transfer code and no network code.
struct WatchHandoffRecord: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    /// Version of this record's shape, so the phone can refuse records it does not understand.
    var schemaVersion: Int
    /// Stable ID chosen on the Watch when recording started. The phone should reuse it
    /// to recognise a recording it has already imported (a repeated transfer is not a new note).
    var recordingID: UUID
    /// When the user tapped Record.
    var startedAt: Date
    /// When the recording was saved (by Save, or by recovery after an interruption).
    var savedAt: Date
    /// Audio length in seconds, measured from the file itself.
    var duration: TimeInterval
    /// Exact size of the audio file in bytes.
    var byteCount: Int64
    /// Lowercase hex SHA-256 of the audio file. The phone must verify this before importing.
    var sha256: String
    /// File name of the audio inside the transfer, e.g. "<id>.caf".
    var fileName: String
    /// Container and encoding, see `WatchAudioFormat`.
    var audioFormat: String
    /// True when the recording was rescued at launch instead of being saved with Save.
    var recoveredAfterInterruption: Bool

    init(recording: WatchRecording) {
        schemaVersion = Self.currentSchemaVersion
        recordingID = recording.id
        startedAt = recording.startedAt
        savedAt = recording.savedAt
        duration = recording.duration
        byteCount = recording.byteCount
        sha256 = recording.sha256
        fileName = recording.fileName
        audioFormat = recording.audioFormat
        recoveredAfterInterruption = recording.recovered
    }
}
