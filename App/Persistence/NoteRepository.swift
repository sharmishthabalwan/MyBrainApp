import CoreData
import Foundation

/// The app is the sole writer. Only value types leave the private Core Data queue.
@MainActor
final class NoteRepository {
    let audioVault: AudioVault
    let transcriptPersistence: TranscriptPersistence
    let areaPersistence: AreaPersistence
    let portablePersistence: PortablePersistence
    private let container: NSPersistentContainer
    private let context: NSManagedObjectContext
    private let beforeCommit: (@Sendable () throws -> Void)?

    private init(container: NSPersistentContainer, beforeCommit: (@Sendable () throws -> Void)?, beforeAreaCommit: (@Sendable () throws -> Void)?, audioRoot: URL) {
        audioVault = AudioVault(root: audioRoot)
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
            return NoteRepository(container: container, beforeCommit: beforeCommit, beforeAreaCommit: beforeAreaCommit, audioRoot: directory.appendingPathComponent("Audio", isDirectory: true))
        } catch {
            throw NoteStoreError.storeUnavailable
        }
    }

    func notes(matching query: String = "") async throws -> [Note] {
        let search = try NoteSearchQuery(query)
        let context = context
        return try await context.perform {
            let request = NSFetchRequest<NSManagedObject>(entityName: "StoredNote")
            request.predicate = TranscriptPersistence.noteSearchPredicate(terms: search.terms)
            let values = try context.fetch(request).map(Self.snapshot)
            guard Set(values.map(\.id)).count == values.count else { throw NoteStoreError.invalidData }
            return values.sorted {
                if $0.createdAt == $1.createdAt { return $0.id.uuidString < $1.id.uuidString }
                return $0.createdAt > $1.createdAt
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
                guard let object = matches.first else { throw NoteStoreError.missingNote }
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
                guard hasText || matches.first?.value(forKey: "audio") != nil else { throw NoteStoreError.emptyContent }
                let object: NSManagedObject
                let now = Date()
                if let existing = matches.first {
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
                    "createdAt": payload.capturedAt, "updatedAt": payload.capturedAt,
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
                let fields: [String: Any] = ["id": asset.noteID, "title": title, "content": content, "capturedText": "",
                    "sourceURLsJSON": "[]", "createdAt": asset.createdAt, "updatedAt": Date(),
                    "captureMethod": "voice", "sourcePlatform": "iOS", "revision": Int64(1), "schemaVersion": Int64(3)]
                for (key, value) in fields { object.setValue(value, forKey: key) }
                let audio = NSEntityDescription.insertNewObject(forEntityName: "AudioAsset", into: context)
                let metadata: [String: Any] = ["id": asset.id, "noteID": asset.noteID, "relativePath": asset.relativePath,
                    "createdAt": asset.createdAt, "duration": asset.duration, "codec": asset.codec,
                    "sampleRate": asset.sampleRate, "channels": Int64(asset.channels), "byteCount": asset.byteCount,
                    "checksum": asset.checksum]
                for (key, value) in metadata { audio.setValue(value, forKey: key) }
                object.setValue(audio, forKey: "audio")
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
            guard note.audio?.id == draft.id, note.audio == draft.asset else { throw NoteStoreError.conflict }
            return true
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
              let version = (object.value(forKey: "schemaVersion") as? NSNumber)?.int64Value, (1...3).contains(version),
              let urlsJSON = object.value(forKey: "sourceURLsJSON") as? String,
              let urlsData = urlsJSON.data(using: .utf8),
              let urls = try? JSONDecoder().decode([String].self, from: urlsData) else {
            throw NoteStoreError.invalidData
        }
        let audio = try (object.value(forKey: "audio") as? NSManagedObject).map(Self.audioSnapshot)
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || audio != nil,
              audio == nil || audio?.noteID == id else { throw NoteStoreError.invalidData }
        return Note(id: id, title: object.value(forKey: "title") as? String ?? "", content: content,
                    capturedText: capturedText, sourceURLs: urls, createdAt: createdAt, updatedAt: updatedAt,
                    captureMethod: method, sourcePlatform: platform, revision: revision, schemaVersion: version,
                    capturePayloadDigest: object.value(forKey: "capturePayloadDigest") as? String, audio: audio,
                    isPinned: (object.value(forKey: "isPinned") as? NSNumber)?.boolValue ?? false)
    }
}
