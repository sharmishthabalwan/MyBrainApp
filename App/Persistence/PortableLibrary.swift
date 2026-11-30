import Foundation

/// Portable formats are independent of the Core Data model. Dates use Foundation's
/// seconds-since-2001 JSON representation to preserve the stored Double exactly.
/// Format 2 (model version 7) adds several recordings, media, text-edit time and the deletion marker.
/// Format 1 backups, written by the version 6 app, are still read; new backups are always format 2.
struct PortableLibrary: Codable, Equatable, Sendable {
    static let currentFormat = "jot.snapshot.v2"
    static let legacyFormat = "jot.snapshot.v1"
    var format = PortableLibrary.currentFormat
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
        let legacy = format == Self.legacyFormat
        guard legacy || format == Self.currentFormat, scope == "saved-notes-only",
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
        var fileIDs = Set<UUID>()
        var total: Int64 = 0, mediaTotal: Int64 = 0
        for note in notes {
            guard note.revision > 0,
                  (legacy ? Note.legacySchemaVersions : Note.supportedSchemaVersions).contains(note.schemaVersion),
                  note.createdAt.timeIntervalSinceReferenceDate.isFinite,
                  note.updatedAt.timeIntervalSinceReferenceDate.isFinite,
                  note.textEditedAt.timeIntervalSinceReferenceDate.isFinite,
                  note.deletedAt?.timeIntervalSinceReferenceDate.isFinite != false,
                  !note.captureMethod.isEmpty, !note.sourcePlatform.isEmpty, note.hasSavedContent,
                  note.recordings.count <= 1_000, note.media.count <= 1_000 else {
                throw PortableError.invalidSnapshot
            }
            // A format 1 backup can only hold what the version 6 app could save.
            if legacy {
                guard note.recordings.count <= 1, note.media.isEmpty, note.deletedAt == nil,
                      note.textEditedAt == note.updatedAt else { throw PortableError.invalidSnapshot }
            }
            for audio in note.recordings {
                try audio.validate()
                guard audio.noteID == note.id, fileIDs.insert(audio.id).inserted,
                      audio.createdAt.timeIntervalSinceReferenceDate.isFinite else { throw PortableError.invalidSnapshot }
                total += audio.byteCount
                guard total <= 1_073_741_824 else { throw PortableError.limitExceeded }
            }
            for item in note.media {
                do { try item.validate() } catch { throw PortableError.invalidSnapshot }
                guard item.noteID == note.id, fileIDs.insert(item.id).inserted else { throw PortableError.invalidSnapshot }
                mediaTotal += item.byteCount
                guard mediaTotal <= 4 * 1_073_741_824 else { throw PortableError.limitExceeded }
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
            guard let note = notes.first(where: { $0.id == transcript.noteID }),
                  let audio = note.recordings.first(where: { $0.id == transcript.audioAssetID }),
                  audio.checksum == transcript.sourceChecksum,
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
