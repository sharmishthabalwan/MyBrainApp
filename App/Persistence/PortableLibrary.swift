import Foundation

/// Portable format 1 is independent of the V6 Core Data model. Dates use Foundation's
/// seconds-since-2001 JSON representation to preserve the stored Double exactly.
struct PortableLibrary: Codable, Equatable, Sendable {
    var format = "jot.snapshot.v1"
    var scope = "saved-notes-only"
    var libraryID: UUID
    var snapshotID = UUID()
    var createdAt = Date()
    var notes: [Note]
    var transcripts: [Transcript]
    var areas: [AreaPreference]
    var memberships: [Membership]

    struct Membership: Codable, Equatable, Sendable {
        var noteID: UUID
        var areaID: String
        var origin: String
    }

    func validate() throws {
        guard format == "jot.snapshot.v1", scope == "saved-notes-only",
              createdAt.timeIntervalSinceReferenceDate.isFinite,
              notes.count <= 10_000, areas.count <= 10_000, transcripts.count <= 10_000,
              memberships.count <= 100_000,
              Set(notes.map(\.id)).count == notes.count,
              Set(areas.map(\.id)).count == areas.count,
              Set(areas.map { $0.name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")) }).count == areas.count,
              Set(transcripts.map(\.id)).count == transcripts.count else { throw PortableError.invalidSnapshot }
        let noteIDs = Set(notes.map(\.id)), areaIDs = Set(areas.map(\.id))
        for area in areas {
            guard !area.id.isEmpty, area.id.utf8.count <= 1024,
                  !area.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  area.name.utf8.count <= 4096 else { throw PortableError.invalidSnapshot }
        }
        var audioIDs = Set<UUID>()
        var total: Int64 = 0
        for note in notes {
            guard note.revision > 0, (1...3).contains(note.schemaVersion),
                  note.createdAt.timeIntervalSinceReferenceDate.isFinite,
                  note.updatedAt.timeIntervalSinceReferenceDate.isFinite,
                  !note.captureMethod.isEmpty, !note.sourcePlatform.isEmpty,
                  !note.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || note.audio != nil else {
                throw PortableError.invalidSnapshot
            }
            if let audio = note.audio {
                try audio.validate()
                guard audio.noteID == note.id, audioIDs.insert(audio.id).inserted,
                      audio.createdAt.timeIntervalSinceReferenceDate.isFinite else { throw PortableError.invalidSnapshot }
                total += audio.byteCount
                guard total <= 1_073_741_824 else { throw PortableError.limitExceeded }
            }
        }
        var pairs = Set<String>()
        for item in memberships {
            guard noteIDs.contains(item.noteID), areaIDs.contains(item.areaID),
                  !item.origin.isEmpty, item.origin.utf8.count <= 1024,
                  pairs.insert(item.noteID.uuidString + ":" + item.areaID).inserted else { throw PortableError.invalidSnapshot }
        }
        struct TranscriptIdentity: Hashable { var asset: UUID; var locale: String; var engine: String }
        var transcriptAssets = Set<TranscriptIdentity>()
        for transcript in transcripts {
            guard let note = notes.first(where: { $0.id == transcript.noteID }), let audio = note.audio,
                  audio.id == transcript.audioAssetID, audio.checksum == transcript.sourceChecksum,
                  transcriptAssets.insert(TranscriptIdentity(asset: audio.id, locale: transcript.locale, engine: transcript.engine)).inserted, transcript.onDevice,
                  !transcript.locale.isEmpty, !transcript.engine.isEmpty,
                  transcript.text.utf8.count <= Transcript.maximumTextBytes,
                  transcript.createdAt.timeIntervalSinceReferenceDate.isFinite,
                  transcript.updatedAt.timeIntervalSinceReferenceDate.isFinite,
                  transcript.completedAt?.timeIntervalSinceReferenceDate.isFinite != false,
                  (transcript.completedAt != nil) == !transcript.text.isEmpty,
                  transcript.status != .succeeded || (transcript.completedAt != nil && !transcript.text.isEmpty),
                  (transcript.status == .failed) == (transcript.failure != nil) else { throw PortableError.invalidSnapshot }
        }
    }
}

enum PortableError: LocalizedError {
    case invalidSnapshot, incomplete, changedFile, unsafePath, limitExceeded, destinationExists, areasNotReady, nonemptyLibrary

    var errorDescription: String? {
        switch self {
        case .invalidSnapshot: "This backup's format or metadata is invalid or unsupported. Nothing was restored."
        case .incomplete: "This backup is incomplete. Nothing was restored."
        case .changedFile: "A backup file is missing or has changed. Nothing was restored."
        case .unsafePath: "This backup uses an unsafe file path. Nothing was restored."
        case .limitExceeded: "This library exceeds the local backup limits. Nothing was restored."
        case .destinationExists: "Choose a new destination. Existing files will not be replaced."
        case .areasNotReady: "Load Areas before creating a backup so their settings are preserved."
        case .nonemptyLibrary: "Restore requires a fresh library. Existing notes will not be replaced."
        }
    }
}
