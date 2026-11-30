import Foundation

struct Note: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    var title: String
    var content: String
    let capturedText: String
    let sourceURLs: [String]
    let createdAt: Date
    let updatedAt: Date
    let captureMethod: String
    let sourcePlatform: String
    let revision: Int64
    let schemaVersion: Int64
    let capturePayloadDigest: String?
    var audio: AudioAsset? = nil
    var isPinned: Bool = false
    /// Set when the person stars the note; nil when not starred. Model version 7.
    var starredAt: Date? = nil
    /// Set when the note is moved to Recently deleted; nil for a live note. Model version 7.
    var deletedAt: Date? = nil

    var isStarred: Bool { starredAt != nil }
    var isDeleted: Bool { deletedAt != nil }

    static func orderedForLibrary(_ notes: [Note], oldestFirst: Bool) -> [Note] {
        notes.sorted { first, second in
            if first.isPinned != second.isPinned { return first.isPinned }
            if first.updatedAt != second.updatedAt {
                return oldestFirst ? first.updatedAt < second.updatedAt : first.updatedAt > second.updatedAt
            }
            return first.id.uuidString < second.id.uuidString
        }
    }

    var hasTitle: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var displayTitle: String {
        hasTitle ? title : (audio != nil && content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Audio recording" : content)
    }

    var previewText: String {
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let audio { return "Audio recording · " + audio.durationLabel }
        let prefix = content.prefix(280)
        return String(prefix) + (prefix.endIndex < content.endIndex ? "…" : "")
    }

    var accessibilitySummary: String {
        hasTitle ? title + ". " + previewText : previewText
    }
}

enum NoteStoreError: LocalizedError, Equatable {
    case emptyContent, conflict, missingNote, invalidData, storeUnavailable, saveFailed
    case notInRecentlyDeleted, audioCleanupFailed

    var errorDescription: String? {
        switch self {
        case .emptyContent: "Write or paste some text before saving."
        case .conflict: "This note changed since you opened it. Your draft is still here. Copy your changes before reopening the latest note."
        case .missingNote: "This note could not be found. Your draft is still here."
        case .invalidData: "Some saved data could not be read. Your library has not been reset."
        case .storeUnavailable: "Your library could not be opened. Nothing has been reset. Please try again."
        case .saveFailed: "Your note could not be saved. Your draft is still here. Please try again."
        case .notInRecentlyDeleted: "Only notes in Recently deleted can be deleted permanently."
        case .audioCleanupFailed: "The note was deleted, but its audio file could not be removed. It has been kept for recovery review."
        }
    }
}
