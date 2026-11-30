import CoreData
import Foundation

/// Uses the app writer's private queue; integration will supply the existing repository context.
/// Does not open a second production store, create files, or edit note/audio content.
@MainActor
final class TranscriptPersistence {
    private let context: NSManagedObjectContext
    private let vault: AudioVault
    private let beforeCommit: (@Sendable () throws -> Void)?

    init(context: NSManagedObjectContext, vault: AudioVault, beforeCommit: (@Sendable () throws -> Void)? = nil) {
        self.context = context
        self.vault = vault
        self.beforeCommit = beforeCommit
    }

    func begin(asset: AudioAsset, locale: String, engine: String, runtimeVersion: String) async throws -> TranscriptionAttempt {
        try asset.validate()
        _ = try await vault.verifiedURL(asset)
        guard !locale.isEmpty, locale.utf8.count <= 64, !engine.isEmpty, engine.utf8.count <= 128,
              !runtimeVersion.isEmpty, runtimeVersion.utf8.count <= 256 else { throw NoteStoreError.invalidData }
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                let audio = try Self.audioObject(asset, in: context)
                // A note with a deletion marker cannot start a new transcription.
                guard let owner = audio.value(forKey: "note") as? NSManagedObject, !NoteRepository.isHidden(owner) else {
                    throw NoteStoreError.missingNote
                }
                let request = NSFetchRequest<NSManagedObject>(entityName: "Transcript")
                request.predicate = NSPredicate(format: "audioAssetID == %@ AND locale == %@ AND engine == %@", asset.id as NSUUID, locale, engine)
                let matches = try context.fetch(request)
                guard matches.count <= 1 else { throw NoteStoreError.invalidData }
                let object: NSManagedObject
                let now = Date()
                if let existing = matches.first {
                    let previous = try Self.snapshot(existing)
                    guard previous.sourceChecksum == asset.checksum else { throw TranscriptionFailure.sourceChanged }
                    guard previous.status != .pending, previous.status != .running else { throw TranscriptionFailure.busy }
                    object = existing
                } else {
                    object = NSEntityDescription.insertNewObject(forEntityName: "Transcript", into: context)
                    let fields: [String: Any] = ["id": UUID(), "noteID": asset.noteID, "audioAssetID": asset.id,
                        "sourceChecksum": asset.checksum, "locale": locale, "engine": engine,
                        "onDevice": true, "createdAt": now, "text": ""]
                    for (key, value) in fields { object.setValue(value, forKey: key) }
                    object.setValue(audio, forKey: "audio")
                    object.setValue(audio.value(forKey: "note"), forKey: "note")
                }
                let attemptID = UUID()
                object.setValue(attemptID, forKey: "attemptID")
                object.setValue(runtimeVersion, forKey: "runtimeVersion")
                object.setValue(TranscriptStatus.pending.rawValue, forKey: "status")
                object.setValue(nil, forKey: "failure")
                object.setValue(now, forKey: "updatedAt")
                let value = try Self.snapshot(object)
                try beforeCommit?()
                try context.save()
                return TranscriptionAttempt(transcriptID: value.id, attemptID: attemptID, asset: asset, locale: locale, engine: engine)
            } catch {
                context.rollback()
                throw Self.safeError(error)
            }
        }
    }

    func markRunning(_ attempt: TranscriptionAttempt) async throws {
        _ = try await update(attempt) { object, value in
            guard value.status == .pending else { throw NoteStoreError.conflict }
            object.setValue(TranscriptStatus.running.rawValue, forKey: "status")
        }
    }

    func finish(_ attempt: TranscriptionAttempt, text: String) async throws -> Transcript {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw TranscriptionFailure.noSpeech }
        guard text.utf8.count <= Transcript.maximumTextBytes else { throw TranscriptionFailure.tooLong }
        _ = try await vault.verifiedURL(attempt.asset)
        try Task.checkCancellation()
        return try await update(attempt) { object, value in
            if value.status == .succeeded {
                guard value.text == text else { throw NoteStoreError.conflict }
                return
            }
            guard value.status == .running else { throw NoteStoreError.conflict }
            object.setValue(text, forKey: "text")
            object.setValue(Date(), forKey: "completedAt")
            object.setValue(TranscriptStatus.succeeded.rawValue, forKey: "status")
            object.setValue(nil, forKey: "failure")
        }
    }

    func fail(_ attempt: TranscriptionAttempt, reason: TranscriptionFailure) async throws {
        _ = try await update(attempt) { object, value in
            guard value.status == .pending || value.status == .running else { throw NoteStoreError.conflict }
            object.setValue(TranscriptStatus.failed.rawValue, forKey: "status")
            object.setValue(reason.rawValue, forKey: "failure")
            // A retry failure never erases an earlier committed result.
        }
    }

    /// Only called once when the writer opens, never while a live job is running.
    func recoverInterrupted() async throws -> Int {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                let request = NSFetchRequest<NSManagedObject>(entityName: "Transcript")
                request.predicate = NSPredicate(format: "status IN %@", ["pending", "running"])
                let values = try context.fetch(request)
                for object in values {
                    _ = try Self.snapshot(object)
                    object.setValue(TranscriptStatus.failed.rawValue, forKey: "status")
                    object.setValue(TranscriptionFailure.interrupted.rawValue, forKey: "failure")
                    object.setValue(Date(), forKey: "updatedAt")
                }
                if !values.isEmpty { try beforeCommit?(); try context.save() }
                return values.count
            } catch {
                context.rollback()
                throw Self.safeError(error)
            }
        }
    }

    func transcripts(noteID: UUID) async throws -> [Transcript] {
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "Transcript")
            request.predicate = NSPredicate(format: "noteID == %@", noteID as NSUUID)
            let values = try context.fetch(request).map(Self.snapshot)
            guard Set(values.map(\.id)).count == values.count else { throw NoteStoreError.invalidData }
            return values.sorted { $0.id.uuidString < $1.id.uuidString }
        }
    }

    /// Matching words may span title, body and a durably finalized transcript.
    func matchingNoteIDs(_ query: String) async throws -> Set<UUID> {
        let terms = try NoteSearchQuery(query).terms
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
            request.predicate = NoteRepository.visible(Self.noteSearchPredicate(terms: terms))
            return try Set(context.fetch(request).map {
                guard let id = $0.value(forKey: "id") as? UUID else { throw NoteStoreError.invalidData }
                // Validate matched provenance as well as the SQL search condition.
                for transcript in ($0.value(forKey: "transcripts") as? Set<NSManagedObject> ?? []) {
                    _ = try Self.snapshot(transcript)
                }
                return id
            })
        }
    }

    nonisolated static func noteSearchPredicate(terms: [String]) -> NSPredicate? {
        guard !terms.isEmpty else { return nil }
        return NSCompoundPredicate(andPredicateWithSubpredicates: terms.map { term in
            NSPredicate(format: "title CONTAINS[cd] %@ OR content CONTAINS[cd] %@ OR SUBQUERY(transcripts, $t, $t.completedAt != nil AND $t.text CONTAINS[cd] %@).@count > 0", term, term, term)
        })
    }

    private func update(_ attempt: TranscriptionAttempt, change: @escaping @Sendable (NSManagedObject, Transcript) throws -> Void) async throws -> Transcript {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                _ = try Self.audioObject(attempt.asset, in: context)
                let request = NSFetchRequest<NSManagedObject>(entityName: "Transcript")
                request.predicate = NSPredicate(format: "id == %@", attempt.transcriptID as NSUUID)
                let matches = try context.fetch(request)
                guard matches.count == 1, let object = matches.first else { throw NoteStoreError.conflict }
                let value = try Self.snapshot(object)
                guard value.attemptID == attempt.attemptID, value.audioAssetID == attempt.asset.id,
                      value.sourceChecksum == attempt.asset.checksum, value.locale == attempt.locale,
                      value.engine == attempt.engine else { throw NoteStoreError.conflict }
                try change(object, value)
                if object.hasChanges {
                    object.setValue(Date(), forKey: "updatedAt")
                    _ = try Self.snapshot(object)
                    try beforeCommit?()
                    try context.save()
                }
                return try Self.snapshot(object)
            } catch {
                context.rollback()
                throw Self.safeError(error)
            }
        }
    }

    nonisolated private static func safeError(_ error: Error) -> Error {
        if error is NoteStoreError || error is TranscriptionFailure { return error }
        return NoteStoreError.saveFailed
    }

    nonisolated private static func audioObject(_ asset: AudioAsset, in context: NSManagedObjectContext) throws -> NSManagedObject {
        let request = NSFetchRequest<NSManagedObject>(entityName: "AudioAsset")
        request.predicate = NSPredicate(format: "id == %@", asset.id as NSUUID)
        let matches = try context.fetch(request)
        guard matches.count == 1, let audio = matches.first,
              let note = audio.value(forKey: "note") as? NSManagedObject,
              note.value(forKey: "id") as? UUID == asset.noteID,
              audio.value(forKey: "noteID") as? UUID == asset.noteID,
              audio.value(forKey: "checksum") as? String == asset.checksum,
              audio.value(forKey: "relativePath") as? String == asset.relativePath,
              (audio.value(forKey: "byteCount") as? NSNumber)?.int64Value == asset.byteCount,
              (audio.value(forKey: "duration") as? NSNumber)?.doubleValue == asset.duration,
              audio.value(forKey: "codec") as? String == asset.codec,
              (audio.value(forKey: "sampleRate") as? NSNumber)?.doubleValue == asset.sampleRate,
              (audio.value(forKey: "channels") as? NSNumber)?.intValue == asset.channels,
              audio.value(forKey: "createdAt") as? Date == asset.createdAt else { throw TranscriptionFailure.sourceChanged }
        return audio
    }

    nonisolated static func snapshot(_ object: NSManagedObject) throws -> Transcript {
        guard let id = object.value(forKey: "id") as? UUID,
              let noteID = object.value(forKey: "noteID") as? UUID,
              let assetID = object.value(forKey: "audioAssetID") as? UUID,
              let attempt = object.value(forKey: "attemptID") as? UUID,
              let checksum = object.value(forKey: "sourceChecksum") as? String,
              let locale = object.value(forKey: "locale") as? String, !locale.isEmpty,
              let engine = object.value(forKey: "engine") as? String, !engine.isEmpty,
              let runtime = object.value(forKey: "runtimeVersion") as? String,
              (object.value(forKey: "onDevice") as? NSNumber)?.boolValue == true,
              let created = object.value(forKey: "createdAt") as? Date,
              let updated = object.value(forKey: "updatedAt") as? Date,
              let raw = object.value(forKey: "status") as? String, let status = TranscriptStatus(rawValue: raw),
              let text = object.value(forKey: "text") as? String, text.utf8.count <= Transcript.maximumTextBytes,
              let note = object.value(forKey: "note") as? NSManagedObject, note.value(forKey: "id") as? UUID == noteID,
              let audio = object.value(forKey: "audio") as? NSManagedObject, audio.value(forKey: "id") as? UUID == assetID,
              audio.value(forKey: "checksum") as? String == checksum,
              (audio.value(forKey: "note") as? NSManagedObject) == note else { throw NoteStoreError.invalidData }
        let completed = object.value(forKey: "completedAt") as? Date
        let failureRaw = object.value(forKey: "failure") as? String
        let failure = failureRaw.flatMap(TranscriptionFailure.init(rawValue:))
        guard (failureRaw == nil || failure != nil),
              (status == .failed) == (failure != nil),
              (completed != nil) == !text.isEmpty,
              status != .succeeded || completed != nil else { throw NoteStoreError.invalidData }
        return Transcript(id: id, noteID: noteID, audioAssetID: assetID, sourceChecksum: checksum,
            locale: locale, engine: engine, runtimeVersion: runtime, onDevice: true,
            createdAt: created, updatedAt: updated, attemptID: attempt, status: status,
            text: text, completedAt: completed, failure: failure)
    }
}
