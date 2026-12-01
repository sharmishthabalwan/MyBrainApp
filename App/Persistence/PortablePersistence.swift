import CoreData
import Foundation

/// Uses the existing private writer, so notes, pins and memberships share one snapshot/commit.
@MainActor
final class PortablePersistence {
    private let context: NSManagedObjectContext
    private let beforeCommit: (@Sendable () throws -> Void)?

    init(context: NSManagedObjectContext, beforeCommit: (@Sendable () throws -> Void)?) {
        self.context = context
        self.beforeCommit = beforeCommit
    }

    func snapshot(libraryID: UUID) async throws -> PortableLibrary {
        let context = context
        return try await context.perform {
            func rows(_ name: String) throws -> [NSManagedObject] {
                try context.fetch(NSFetchRequest<NSManagedObject>(entityName: name))
            }
            let markers = try rows("AreaImportMarker")
            guard markers.count == 1, markers[0].value(forKey: "key") as? String == "legacy-area-definitions-v1" else {
                throw PortableError.areasNotReady
            }
            let notes = try rows("StoredNote").map(NoteRepository.snapshot).sorted { $0.id.uuidString < $1.id.uuidString }
            // Every saved note is included, with any deletion marker, so a restore is complete.
            guard try rows("AudioAsset").count == notes.reduce(0, { $0 + $1.recordings.count }),
                  try rows("MediaAsset").count == notes.reduce(0, { $0 + $1.media.count }) else { throw PortableError.invalidSnapshot }
            let transcripts = try rows("Transcript").map(TranscriptPersistence.snapshot).sorted { $0.id.uuidString < $1.id.uuidString }
            let areaRows = try rows("LocalArea").sorted {
                let a = ($0.value(forKey: "position") as? NSNumber)?.int64Value ?? 0
                let b = ($1.value(forKey: "position") as? NSNumber)?.int64Value ?? 0
                return a == b ? ($0.value(forKey: "id") as? String ?? "") < ($1.value(forKey: "id") as? String ?? "") : a < b
            }
            let areas = try areaRows.map { row -> AreaPreference in
                guard let id = row.value(forKey: "id") as? String, let name = row.value(forKey: "name") as? String,
                      let raw = row.value(forKey: "swatch") as? String, let swatch = AreaSwatch(rawValue: raw) else { throw PortableError.invalidSnapshot }
                return AreaPreference(id: id, name: name, swatch: swatch)
            }
            let memberships = try rows("AreaMembership").map { row -> PortableLibrary.Membership in
                guard let note = row.value(forKey: "note") as? NSManagedObject, let id = note.value(forKey: "id") as? UUID,
                      let area = row.value(forKey: "area") as? NSManagedObject, let areaID = area.value(forKey: "id") as? String,
                      let origin = row.value(forKey: "origin") as? String else { throw PortableError.invalidSnapshot }
                return .init(noteID: id, areaID: areaID, origin: origin)
            }.sorted { ($0.noteID.uuidString, $0.areaID) < ($1.noteID.uuidString, $1.areaID) }
            let result = PortableLibrary(libraryID: libraryID, notes: notes, transcripts: transcripts, areas: areas, memberships: memberships)
            try result.validate()
            return result
        }
    }

    /// Called only on an unpublished staging store. The public restore API never opens an existing library.
    func install(_ value: PortableLibrary) async throws {
        try value.validate()
        let context = context, beforeCommit = beforeCommit
        try await context.perform {
            let entities = ["StoredNote", "AudioAsset", "MediaAsset", "Transcript", "LocalArea", "AreaMembership", "AreaImportMarker"]
            for name in entities {
                guard try context.count(for: NSFetchRequest<NSFetchRequestResult>(entityName: name)) == 0 else { throw PortableError.nonemptyLibrary }
            }
            do {
                func row(_ name: String, _ fields: [String: Any]) -> NSManagedObject {
                    let object = NSEntityDescription.insertNewObject(forEntityName: name, into: context)
                    for (key, field) in fields { object.setValue(field, forKey: key) }
                    return object
                }
                var notes = [UUID: NSManagedObject](), audio = [UUID: NSManagedObject](), areas = [String: NSManagedObject]()
                for n in value.notes {
                    let urls = String(data: try JSONEncoder().encode(n.sourceURLs), encoding: .utf8)!
                    let object = row("StoredNote", ["id": n.id, "title": n.title, "content": n.content, "capturedText": n.capturedText,
                        "sourceURLsJSON": urls, "createdAt": n.createdAt, "updatedAt": n.updatedAt, "captureMethod": n.captureMethod,
                        "sourcePlatform": n.sourcePlatform, "revision": n.revision, "schemaVersion": n.schemaVersion, "isPinned": n.isPinned,
                        "textEditedAt": n.textEditedAt])
                    object.setValue(n.capturePayloadDigest, forKey: "capturePayloadDigest")
                    object.setValue(n.deletedAt, forKey: "deletedAt")
                    notes[n.id] = object
                    for (position, a) in n.recordings.enumerated() {
                        let asset = row("AudioAsset", ["id": a.id, "noteID": a.noteID, "relativePath": a.relativePath,
                            "createdAt": a.createdAt, "duration": a.duration, "codec": a.codec, "sampleRate": a.sampleRate,
                            "channels": a.channels, "byteCount": a.byteCount, "checksum": a.checksum,
                            "position": Int64(position), "note": object])
                        audio[a.id] = asset
                    }
                    for (position, m) in n.media.enumerated() {
                        NoteRepository.insertMedia(m, position: Int64(position), note: object, in: context)
                    }
                    _ = try NoteRepository.snapshot(object)
                }
                for (position, a) in value.areas.enumerated() {
                    areas[a.id] = row("LocalArea", ["id": a.id, "name": a.name, "swatch": a.swatch.rawValue, "position": Int64(position)])
                }
                for m in value.memberships {
                    _ = row("AreaMembership", ["note": notes[m.noteID]!, "area": areas[m.areaID]!, "origin": m.origin])
                }
                for t in value.transcripts {
                    let unfinished = t.status == .pending || t.status == .running
                    let object = row("Transcript", ["id": t.id, "noteID": t.noteID, "audioAssetID": t.audioAssetID,
                        "attemptID": t.attemptID, "sourceChecksum": t.sourceChecksum, "locale": t.locale, "engine": t.engine,
                        "runtimeVersion": t.runtimeVersion, "status": unfinished ? TranscriptStatus.failed.rawValue : t.status.rawValue,
                        "text": t.text, "onDevice": t.onDevice, "createdAt": t.createdAt, "updatedAt": t.updatedAt,
                        "note": notes[t.noteID]!, "audio": audio[t.audioAssetID]!])
                    object.setValue(t.completedAt, forKey: "completedAt")
                    object.setValue(unfinished ? TranscriptionFailure.interrupted.rawValue : t.failure?.rawValue, forKey: "failure")
                    _ = try TranscriptPersistence.snapshot(object)
                }
                _ = row("AreaImportMarker", ["key": "legacy-area-definitions-v1"])
                try Task.checkCancellation()
                try beforeCommit?()
                if context.hasChanges { try context.save() }
            } catch {
                context.rollback()
                throw error
            }
        }
    }
}
