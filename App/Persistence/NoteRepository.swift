import CoreData
import CryptoKit
import Darwin
import Foundation

/// The app is the sole writer. Only value types leave the private Core Data queue.
@MainActor
final class NoteRepository {
    let audioVault: AudioVault
    let mediaVault: MediaVault
    let transcriptPersistence: TranscriptPersistence
    let areaPersistence: AreaPersistence
    let portablePersistence: PortablePersistence
    private let container: NSPersistentContainer
    private let context: NSManagedObjectContext
    private let beforeCommit: (@Sendable () throws -> Void)?

    private init(container: NSPersistentContainer, beforeCommit: (@Sendable () throws -> Void)?, beforeAreaCommit: (@Sendable () throws -> Void)?, audioRoot: URL) {
        audioVault = AudioVault(root: audioRoot)
        mediaVault = MediaVault(root: audioRoot.deletingLastPathComponent().appendingPathComponent("Media", isDirectory: true))
        self.container = container
        context = container.newBackgroundContext()
        context.mergePolicy = NSErrorMergePolicy
        context.undoManager = nil
        self.beforeCommit = beforeCommit
        transcriptPersistence = TranscriptPersistence(context: context, vault: audioVault, beforeCommit: beforeCommit)
        areaPersistence = AreaPersistence(context: context, beforeCommit: beforeAreaCommit)
        portablePersistence = PortablePersistence(context: context, beforeCommit: beforeCommit)
    }

    static func defaultStoreURL() throws -> URL {
        try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
            .appendingPathComponent("MyBrain", isDirectory: true)
            .appendingPathComponent("Library.sqlite")
    }

    static func open(at url: URL, beforeCommit: (@Sendable () throws -> Void)? = nil,
                     beforeAreaCommit: (@Sendable () throws -> Void)? = nil) async throws -> NoteRepository {
        do {
            let directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            #if os(iOS)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                 ofItemAtPath: directory.path)
            #endif
            guard let modelURL = Bundle(for: NoteRepository.self).url(forResource: "MyBrainModel", withExtension: "momd"),
                  let model = NSManagedObjectModel(contentsOf: modelURL) else {
                throw NoteStoreError.storeUnavailable
            }
            let container = NSPersistentContainer(name: "MyBrainModel", managedObjectModel: model)
            let description = NSPersistentStoreDescription(url: url)
            description.type = NSSQLiteStoreType
            description.shouldAddStoreAsynchronously = true
            description.shouldMigrateStoreAutomatically = true
            description.shouldInferMappingModelAutomatically = true
            #if os(iOS)
            description.setOption(FileProtectionType.completeUntilFirstUserAuthentication.rawValue as NSString,
                                  forKey: NSPersistentStoreFileProtectionKey)
            #endif
            container.persistentStoreDescriptions = [description]
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                container.loadPersistentStores { _, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                }
            }
            let repository = NoteRepository(container: container, beforeCommit: beforeCommit, beforeAreaCommit: beforeAreaCommit, audioRoot: directory.appendingPathComponent("Audio", isDirectory: true))
            try await repository.fillMissingTextEditTimes()
            return repository
        } catch {
            throw NoteStoreError.storeUnavailable
        }
    }

    func notes(matching query: String = "") async throws -> [Note] {
        let search = try NoteSearchQuery(query)
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
            request.predicate = Self.visible(TranscriptPersistence.noteSearchPredicate(terms: search.terms))
            let values = try context.fetch(request).map(Self.snapshot)
            guard Set(values.map(\.id)).count == values.count else { throw NoteStoreError.invalidData }
            return values.sorted {
                if $0.createdAt == $1.createdAt { return $0.id.uuidString < $1.id.uuidString }
                return $0.createdAt > $1.createdAt
            }
        }
    }

    // One rule for the deletion marker (`deletedAt`), applied through `visible` and `isHidden`:
    // - What the screens show (library, search, Area members, media lists) leaves hidden notes out.
    // - Changes (text, pin, Areas, recordings, media, starting a transcription) are refused for them.
    // - Everything about files and integrity (recovery drafts, the stray-audio check, backups)
    //   treats a hidden note as fully present, so nothing ever removes or orphans its audio.

    /// True when a `StoredNote` row carries a deletion marker.
    nonisolated static func isHidden(_ note: NSManagedObject) -> Bool {
        // Older model versions (opened only by migration tests) have no such field.
        note.entity.attributesByName["deletedAt"] != nil && note.value(forKey: "deletedAt") != nil
    }

    /// Notes with a deletion marker are left out of every read the screens use.
    nonisolated static func visible(_ predicate: NSPredicate?) -> NSPredicate {
        let live = NSPredicate(format: "deletedAt == nil")
        guard let predicate else { return live }
        return NSCompoundPredicate(andPredicateWithSubpredicates: [live, predicate])
    }

    /// Notes in Recently deleted (those with a deletion marker), most recently deleted first.
    /// Screens use this only for the Recently deleted list.
    func recentlyDeletedNotes() async throws -> [Note] {
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
            request.predicate = NSPredicate(format: "deletedAt != nil")
            let values = try context.fetch(request).map(Self.snapshot)
            return values.sorted {
                if $0.deletedAt == $1.deletedAt { return $0.id.uuidString < $1.id.uuidString }
                return ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast)
            }
        }
    }

    /// Moves a note to Recently deleted by setting its deletion marker. Nothing else changes:
    /// text, title, recordings and their files, transcripts, Areas, pin and media are all kept.
    func delete(noteID: UUID) async throws -> Note {
        try await setDeletionMarker(noteID: noteID, deleted: true)
    }

    /// Brings a note back from Recently deleted exactly as it was, by clearing its deletion marker.
    func restore(noteID: UUID) async throws -> Note {
        try await setDeletionMarker(noteID: noteID, deleted: false)
    }

    private func setDeletionMarker(noteID: UUID, deleted: Bool) async throws -> Note {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
                request.predicate = NSPredicate(format: "id == %@", noteID as NSUUID)
                request.fetchLimit = 2
                let matches = try context.fetch(request)
                guard matches.count <= 1 else { throw NoteStoreError.invalidData }
                guard let object = matches.first else { throw NoteStoreError.missingNote }
                let current = try Self.snapshot(object)
                guard Self.isHidden(object) != deleted else { return current }
                object.setValue(deleted ? Date() : nil, forKey: "deletedAt")
                let updated = try Self.snapshot(object)
                try beforeCommit?()
                try context.save()
                return updated
            } catch {
                context.rollback()
                throw error as? NoteStoreError ?? .saveFailed
            }
        }
    }

    /// Model version 7 adds `textEditedAt`. Automatic migration leaves it empty, so the first open
    /// copies each note's own `updatedAt` into it (or `createdAt` if `updatedAt` is missing).
    /// Runs only where the field is empty; changes nothing else. A row with neither date is left
    /// empty so one bad row cannot stop the library opening; reading it still fails for that note
    /// exactly as it did before version 7.
    private func fillMissingTextEditTimes() async throws {
        let context = context
        try await context.perform {
            do {
                let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
                request.predicate = NSPredicate(format: "textEditedAt == nil")
                for object in try context.fetch(request) {
                    let fallback = object.value(forKey: "updatedAt") as? Date ?? object.value(forKey: "createdAt") as? Date
                    guard let fallback else { continue }
                    object.setValue(fallback, forKey: "textEditedAt")
                }
                if context.hasChanges { try context.save() }
            } catch {
                context.rollback()
                throw error
            }
        }
    }

    func setPinned(id: UUID, isPinned: Bool) async throws -> Note {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
                request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
                request.fetchLimit = 2
                let matches = try context.fetch(request)
                guard matches.count <= 1 else { throw NoteStoreError.invalidData }
                guard let object = matches.first, !Self.isHidden(object) else { throw NoteStoreError.missingNote }
                let current = try Self.snapshot(object)
                if current.isPinned == isPinned { return current }
                object.setValue(isPinned, forKey: "isPinned")
                let updated = try Self.snapshot(object)
                try beforeCommit?()
                try context.save()
                return updated
            } catch {
                context.rollback()
                throw error as? NoteStoreError ?? .saveFailed
            }
        }
    }

    func save(id: UUID, title: String, content: String, expectedRevision: Int64?) async throws -> Note {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
                request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
                request.fetchLimit = 2
                let matches = try context.fetch(request)
                guard matches.count <= 1 else { throw NoteStoreError.invalidData }
                let hasText = !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let hasAttachments = matches.first.map(Self.hasAttachments) ?? false
                guard hasText || hasAttachments else { throw NoteStoreError.emptyContent }
                let object: NSManagedObject
                let now = Date()
                if let existing = matches.first {
                    guard !Self.isHidden(existing) else { throw NoteStoreError.missingNote }
                    let current = try Self.snapshot(existing)
                    guard let expectedRevision else {
                        // Retry after a completed create must not insert a duplicate or overwrite it.
                        guard current.title == title, current.content == content else { throw NoteStoreError.conflict }
                        return current
                    }
                    guard current.revision == expectedRevision else { throw NoteStoreError.conflict }
                    if current.title == title && current.content == content { return current }
                    guard current.revision < Int64.max else { throw NoteStoreError.invalidData }
                    object = existing
                    object.setValue(current.revision + 1, forKey: "revision")
                } else {
                    guard expectedRevision == nil else { throw NoteStoreError.missingNote }
                    object = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: context)
                    object.setValue(id, forKey: "id")
                    object.setValue(now, forKey: "createdAt")
                    object.setValue(content, forKey: "capturedText")
                    object.setValue("[]", forKey: "sourceURLsJSON")
                    object.setValue("text", forKey: "captureMethod")
                    object.setValue("iOS", forKey: "sourcePlatform")
                    object.setValue(Int64(1), forKey: "revision")
                    object.setValue(Int64(1), forKey: "schemaVersion")
                }
                object.setValue(title, forKey: "title")
                object.setValue(content, forKey: "content")
                object.setValue(now, forKey: "updatedAt")
                object.setValue(now, forKey: "textEditedAt")
                let value = try Self.snapshot(object)
                try beforeCommit?()
                try context.save()
                return value
            } catch {
                context.rollback()
                if let known = error as? NoteStoreError { throw known }
                throw NoteStoreError.saveFailed
            }
        }
    }

    func importCapture(_ envelope: CaptureEnvelope) async throws -> Note {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                _ = try envelope.validated()
                let payload = envelope.payload
                let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
                request.predicate = NSPredicate(format: "id == %@", payload.id as NSUUID)
                request.fetchLimit = 2
                let matches = try context.fetch(request)
                guard matches.count <= 1 else { throw NoteStoreError.invalidData }
                if let existing = matches.first {
                    let note = try Self.snapshot(existing)
                    guard note.capturePayloadDigest == envelope.digest else { throw CaptureError.conflict }
                    return note
                }
                let object = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: context)
                let fields: [String: Any] = [
                    "id": payload.id, "title": payload.title, "content": payload.content,
                    "capturedText": payload.sourceText,
                    "sourceURLsJSON": String(decoding: try JSONEncoder().encode(payload.sourceURLs), as: UTF8.self),
                    "createdAt": payload.capturedAt, "updatedAt": payload.capturedAt, "textEditedAt": payload.capturedAt,
                    "captureMethod": "shareSheet", "sourcePlatform": "iOS",
                    "revision": Int64(1), "schemaVersion": Int64(2), "capturePayloadDigest": envelope.digest
                ]
                for (key, value) in fields { object.setValue(value, forKey: key) }
                let note = try Self.snapshot(object)
                try beforeCommit?()
                try context.save()
                return note
            } catch {
                context.rollback()
                if let known = error as? CaptureError { throw known }
                if let known = error as? NoteStoreError { throw known }
                throw NoteStoreError.saveFailed
            }
        }
    }

    /// `content` is the new note's starting text (empty for a normal Save; a short app-written line
    /// for a recording recovered after Jot was closed). An existing note is never overwritten.
    func saveRecording(_ asset: AudioAsset, title: String, content: String = "") async throws -> Note {
        try asset.validate()
        _ = try await audioVault.verifiedURL(asset)
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
                request.predicate = NSPredicate(format: "id == %@", asset.noteID as NSUUID)
                let existing = try context.fetch(request)
                guard existing.count <= 1 else { throw NoteStoreError.invalidData }
                if let object = existing.first {
                    let note = try Self.snapshot(object)
                    guard note.audio == asset else { throw NoteStoreError.conflict }
                    return note // Recovery/replay must not overwrite a subsequent title/text edit.
                }
                let assetRequest = NSFetchRequest<NSManagedObject>(entityName: "AudioAsset")
                assetRequest.predicate = NSPredicate(format: "id == %@", asset.id as NSUUID)
                guard try context.fetch(assetRequest).isEmpty else { throw NoteStoreError.conflict }
                let object = NSEntityDescription.insertNewObject(forEntityName: "StoredNote", into: context)
                let now = Date()
                let fields: [String: Any] = ["id": asset.noteID, "title": title, "content": content, "capturedText": "",
                    "sourceURLsJSON": "[]", "createdAt": asset.createdAt, "updatedAt": now, "textEditedAt": now,
                    "captureMethod": "voice", "sourcePlatform": "iOS", "revision": Int64(1), "schemaVersion": Int64(3)]
                for (key, value) in fields { object.setValue(value, forKey: key) }
                Self.insertAudio(asset, position: 0, note: object, in: context)
                let note = try Self.snapshot(object)
                try beforeCommit?()
                try context.save()
                return note
            } catch {
                context.rollback()
                if let error = error as? NoteStoreError { throw error }
                throw NoteStoreError.saveFailed
            }
        }
    }

    func recordingIsCommitted(_ draft: AudioDraft) async throws -> Bool {
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
            request.predicate = NSPredicate(format: "id == %@", draft.noteID as NSUUID)
            let matches = try context.fetch(request)
            guard matches.count <= 1 else { throw NoteStoreError.invalidData }
            guard let object = matches.first else { return false }
            let note = try Self.snapshot(object)
            // Same as version 6: if the note exists, it must list this exact recording, otherwise the
            // draft needs review (conflict), so it can never be discarded as "not yet saved".
            // Hidden notes count as present here.
            guard let saved = note.recordings.first(where: { $0.id == draft.id }), saved == draft.asset else {
                throw NoteStoreError.conflict
            }
            return true
        }
    }

    /// Ids of every saved recording, including those of hidden notes, for the stray-audio check.
    func referencedAudioIDs() async throws -> Set<UUID> {
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "AudioAsset")
            var ids = Set<UUID>()
            for row in try context.fetch(request) {
                guard let id = row.value(forKey: "id") as? UUID else { throw NoteStoreError.invalidData }
                ids.insert(id)
            }
            return ids
        }
    }

    /// Adds a further recording to an existing note, after the ones it already has.
    /// The recording's file must already be saved in the audio vault for this note.
    /// Text, text-edit time, revision and pin are unchanged, so the note keeps its place in the library.
    func appendRecording(_ asset: AudioAsset, toNote noteID: UUID) async throws -> Note {
        try asset.validate()
        guard asset.noteID == noteID else { throw NoteStoreError.invalidData }
        _ = try await audioVault.verifiedURL(asset)
        return try await mutateNote(id: noteID) { object, context in
            let current = try Self.snapshot(object)
            if let saved = current.recordings.first(where: { $0.id == asset.id }) {
                guard saved == asset else { throw NoteStoreError.conflict }
                return false // Replay after a completed append.
            }
            let request = NSFetchRequest<NSManagedObject>(entityName: "AudioAsset")
            request.predicate = NSPredicate(format: "id == %@", asset.id as NSUUID)
            guard try context.fetch(request).isEmpty else { throw NoteStoreError.conflict }
            Self.insertAudio(asset, position: Int64(current.recordings.count), note: object, in: context)
            if current.recordings.count + 1 > 1 { Self.markVersion7Content(object) }
            return true
        }
    }

    /// Records a photo or video for an existing note, after the ones it already has. The file must
    /// already be in the media folder at `asset.relativePath`; no file is copied or created here.
    func addMedia(_ asset: MediaAsset) async throws -> Note {
        try asset.validate()
        _ = try await mediaVault.verifiedURL(asset)
        return try await mutateNote(id: asset.noteID) { object, context in
            let current = try Self.snapshot(object)
            if let saved = current.media.first(where: { $0.id == asset.id }) {
                guard saved == asset else { throw NoteStoreError.conflict }
                return false
            }
            let request = NSFetchRequest<NSManagedObject>(entityName: "MediaAsset")
            request.predicate = NSPredicate(format: "id == %@", asset.id as NSUUID)
            guard try context.fetch(request).isEmpty else { throw NoteStoreError.conflict }
            Self.insertMedia(asset, position: Int64(current.media.count), note: object, in: context)
            Self.markVersion7Content(object)
            return true
        }
    }

    /// Puts a note's photos and videos in the given order. `order` must list each of them exactly once.
    func reorderMedia(noteID: UUID, order: [UUID]) async throws -> Note {
        try await mutateNote(id: noteID) { object, _ in
            let current = try Self.snapshot(object)
            guard order.count == current.media.count, Set(order) == Set(current.media.map(\.id)) else {
                throw NoteStoreError.conflict
            }
            if order == current.media.map(\.id) { return false }
            let rows = object.value(forKey: "media") as? Set<NSManagedObject> ?? []
            for row in rows {
                guard let id = row.value(forKey: "id") as? UUID, let position = order.firstIndex(of: id) else {
                    throw NoteStoreError.invalidData
                }
                row.setValue(Int64(position), forKey: "position")
            }
            return true
        }
    }

    func media(noteID: UUID) async throws -> [MediaAsset] {
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
            request.predicate = Self.visible(NSPredicate(format: "id == %@", noteID as NSUUID))
            let matches = try context.fetch(request)
            guard matches.count <= 1 else { throw NoteStoreError.invalidData }
            guard let object = matches.first else { throw NoteStoreError.missingNote }
            return try Self.snapshot(object).media
        }
    }

    /// One committed change to an existing, not deleted note. `change` returns false when nothing changed.
    /// A change bumps `updatedAt` only; text-edit time and revision stay as they are.
    private func mutateNote(id: UUID, _ change: @escaping (NSManagedObject, NSManagedObjectContext) throws -> Bool) async throws -> Note {
        let context = context
        let beforeCommit = beforeCommit
        return try await context.perform {
            do {
                let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
                request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
                request.fetchLimit = 2
                let matches = try context.fetch(request)
                guard matches.count <= 1 else { throw NoteStoreError.invalidData }
                guard let object = matches.first, !Self.isHidden(object) else { throw NoteStoreError.missingNote }
                guard try change(object, context) else { return try Self.snapshot(object) }
                object.setValue(Date(), forKey: "updatedAt")
                let note = try Self.snapshot(object)
                try beforeCommit?()
                try context.save()
                return note
            } catch {
                context.rollback()
                if let known = error as? NoteStoreError { throw known }
                throw NoteStoreError.saveFailed
            }
        }
    }

    nonisolated private static func markVersion7Content(_ object: NSManagedObject) {
        object.setValue(Int64(4), forKey: "schemaVersion")
    }

    nonisolated private static func hasAttachments(_ object: NSManagedObject) -> Bool {
        !((object.value(forKey: "audio") as? Set<NSManagedObject>)?.isEmpty ?? true)
            || !((object.value(forKey: "media") as? Set<NSManagedObject>)?.isEmpty ?? true)
    }

    nonisolated static func insertAudio(_ asset: AudioAsset, position: Int64, note: NSManagedObject, in context: NSManagedObjectContext) {
        let audio = NSEntityDescription.insertNewObject(forEntityName: "AudioAsset", into: context)
        let metadata: [String: Any] = ["id": asset.id, "noteID": asset.noteID, "relativePath": asset.relativePath,
            "createdAt": asset.createdAt, "duration": asset.duration, "codec": asset.codec,
            "sampleRate": asset.sampleRate, "channels": Int64(asset.channels), "byteCount": asset.byteCount,
            "checksum": asset.checksum, "position": position]
        for (key, value) in metadata { audio.setValue(value, forKey: key) }
        audio.setValue(note, forKey: "note")
    }

    nonisolated static func insertMedia(_ asset: MediaAsset, position: Int64, note: NSManagedObject, in context: NSManagedObjectContext) {
        let row = NSEntityDescription.insertNewObject(forEntityName: "MediaAsset", into: context)
        let fields: [String: Any] = ["id": asset.id, "noteID": asset.noteID, "kind": asset.kind.rawValue,
            "relativePath": asset.relativePath, "originalFilename": asset.originalFilename, "uniformType": asset.uniformType,
            "createdAt": asset.createdAt, "position": position, "byteCount": asset.byteCount, "checksum": asset.checksum,
            "pixelWidth": Int64(asset.pixelWidth), "pixelHeight": Int64(asset.pixelHeight),
            "orientation": Int64(asset.orientation), "duration": asset.duration]
        for (key, value) in fields { row.setValue(value, forKey: key) }
        row.setValue(note, forKey: "note")
    }

    nonisolated private static func mediaSnapshot(_ object: NSManagedObject) throws -> MediaAsset {
        guard let id = object.value(forKey: "id") as? UUID, let noteID = object.value(forKey: "noteID") as? UUID,
              let rawKind = object.value(forKey: "kind") as? String, let kind = MediaKind(rawValue: rawKind),
              let path = object.value(forKey: "relativePath") as? String,
              let filename = object.value(forKey: "originalFilename") as? String,
              let type = object.value(forKey: "uniformType") as? String,
              let created = object.value(forKey: "createdAt") as? Date,
              let count = object.value(forKey: "byteCount") as? NSNumber, let checksum = object.value(forKey: "checksum") as? String,
              let width = object.value(forKey: "pixelWidth") as? NSNumber, let height = object.value(forKey: "pixelHeight") as? NSNumber,
              let orientation = object.value(forKey: "orientation") as? NSNumber,
              let duration = object.value(forKey: "duration") as? Double else { throw NoteStoreError.invalidData }
        let asset = MediaAsset(id: id, noteID: noteID, kind: kind, relativePath: path, originalFilename: filename,
                               uniformType: type, createdAt: created, byteCount: count.int64Value, checksum: checksum,
                               pixelWidth: width.intValue, pixelHeight: height.intValue, orientation: orientation.intValue,
                               duration: duration)
        try asset.validate()
        return asset
    }

    /// Saved order: position, then creation time, then identifier, so equal positions stay deterministic.
    nonisolated private static func ordered(_ rows: Set<NSManagedObject>) -> [NSManagedObject] {
        rows.sorted { a, b in
            let pa = (a.value(forKey: "position") as? NSNumber)?.int64Value ?? 0
            let pb = (b.value(forKey: "position") as? NSNumber)?.int64Value ?? 0
            if pa != pb { return pa < pb }
            let ca = a.value(forKey: "createdAt") as? Date ?? .distantPast, cb = b.value(forKey: "createdAt") as? Date ?? .distantPast
            if ca != cb { return ca < cb }
            return (a.value(forKey: "id") as? UUID)?.uuidString ?? "" < (b.value(forKey: "id") as? UUID)?.uuidString ?? ""
        }
    }

    nonisolated private static func audioSnapshot(_ object: NSManagedObject) throws -> AudioAsset {
        guard let id = object.value(forKey: "id") as? UUID, let noteID = object.value(forKey: "noteID") as? UUID,
              let path = object.value(forKey: "relativePath") as? String, let date = object.value(forKey: "createdAt") as? Date,
              let duration = object.value(forKey: "duration") as? Double, let codec = object.value(forKey: "codec") as? String,
              let sampleRate = object.value(forKey: "sampleRate") as? Double,
              let channels = object.value(forKey: "channels") as? NSNumber,
              let count = object.value(forKey: "byteCount") as? NSNumber, let checksum = object.value(forKey: "checksum") as? String else {
            throw NoteStoreError.invalidData
        }
        let asset = AudioAsset(id: id, noteID: noteID, relativePath: path, createdAt: date, duration: duration, codec: codec,
                               sampleRate: sampleRate, channels: channels.intValue, byteCount: count.int64Value, checksum: checksum)
        do { try asset.validate() } catch { throw NoteStoreError.invalidData }
        return asset
    }

    func close() async throws {
        let context = context
        await context.perform { context.reset() }
        for store in container.persistentStoreCoordinator.persistentStores {
            try container.persistentStoreCoordinator.remove(store)
        }
    }

    nonisolated static func snapshot(_ object: NSManagedObject) throws -> Note {
        guard let id = object.value(forKey: "id") as? UUID,
              let content = object.value(forKey: "content") as? String,
              let capturedText = object.value(forKey: "capturedText") as? String,
              let createdAt = object.value(forKey: "createdAt") as? Date,
              let updatedAt = object.value(forKey: "updatedAt") as? Date,
              let method = object.value(forKey: "captureMethod") as? String,
              let platform = object.value(forKey: "sourcePlatform") as? String,
              let revision = (object.value(forKey: "revision") as? NSNumber)?.int64Value, revision > 0,
              let version = (object.value(forKey: "schemaVersion") as? NSNumber)?.int64Value, Note.supportedSchemaVersions.contains(version),
              let urlsJSON = object.value(forKey: "sourceURLsJSON") as? String,
              let urlsData = urlsJSON.data(using: .utf8),
              let urls = try? JSONDecoder().decode([String].self, from: urlsData) else {
            throw NoteStoreError.invalidData
        }
        let recordings = try ordered(object.value(forKey: "audio") as? Set<NSManagedObject> ?? []).map(Self.audioSnapshot)
        let media = try ordered(object.value(forKey: "media") as? Set<NSManagedObject> ?? []).map(Self.mediaSnapshot)
        let note = Note(id: id, title: object.value(forKey: "title") as? String ?? "", content: content,
                    capturedText: capturedText, sourceURLs: urls, createdAt: createdAt, updatedAt: updatedAt,
                    captureMethod: method, sourcePlatform: platform, revision: revision, schemaVersion: version,
                    capturePayloadDigest: object.value(forKey: "capturePayloadDigest") as? String,
                    isPinned: (object.value(forKey: "isPinned") as? NSNumber)?.boolValue ?? false,
                    recordings: recordings,
                    // Empty only between migration and the first-open fill; the fill copies updatedAt.
                    textEditedAt: object.value(forKey: "textEditedAt") as? Date ?? updatedAt,
                    deletedAt: object.value(forKey: "deletedAt") as? Date, media: media)
        guard note.hasSavedContent, recordings.allSatisfy({ $0.noteID == id }), media.allSatisfy({ $0.noteID == id }),
              Set(recordings.map(\.id)).count == recordings.count, Set(media.map(\.id)).count == media.count else {
            throw NoteStoreError.invalidData
        }
        return note
    }
}

/// Private photo and video files beside the library: `Media/Files/<id>.<ext>`.
/// This milestone only checks files that are already in place; copying them in is the photo-notes feature.
struct MediaVault: Sendable {
    let root: URL

    func url(for asset: MediaAsset) -> URL { root.appendingPathComponent(asset.relativePath) }

    /// The file must be a regular file, not a link, with the recorded size and SHA-256.
    func verifiedURL(_ asset: MediaAsset) async throws -> URL {
        try asset.validate()
        let url = url(for: asset)
        return try await Task.detached(priority: .utility) {
            let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
            guard fd >= 0 else { throw NoteStoreError.invalidData }
            let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
            defer { try? handle.close() }
            var info = stat()
            guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, Int64(info.st_size) == asset.byteCount else {
                throw NoteStoreError.invalidData
            }
            var digest = SHA256(), total: Int64 = 0
            while let block = try handle.read(upToCount: 256 * 1024), !block.isEmpty {
                total += Int64(block.count)
                guard total <= asset.byteCount else { throw NoteStoreError.invalidData }
                digest.update(data: block)
            }
            let hex = digest.finalize().map { String(format: "%02x", $0) }.joined()
            guard total == asset.byteCount, hex == asset.checksum else { throw NoteStoreError.invalidData }
            return url
        }.value
    }
}
