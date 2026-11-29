import Foundation
import Darwin

/// An isolated, single-writer photo store; not linked to the app/Core Data or existing snapshot formats.
final class PhotoStore {
    private let root: URL
    private let lock: Int32
    let budget: MediaBudget
    private struct Intent: Codable, Equatable {
        struct Selection: Codable, Equatable { var id: UUID; var filename: String }
        var note: MediaNote; var photos: [Selection]; var previous: UUID?
    }
    private struct Completion: Codable { var format = "jot.media.prototype.complete.v1"; var hash: String }
    private struct Head: Codable { var transactionID: UUID }

    init(root: URL, budget: MediaBudget = MediaBudget()) throws {
        guard root.isFileURL, root.standardizedFileURL.path == root.resolvingSymlinksInPath().path else { throw MediaFailure.unsafePath }
        self.root = root; self.budget = budget
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fd = open(root.appendingPathComponent("lock").path, O_RDWR | O_CREAT | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw MediaFailure.unsafePath }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); throw MediaFailure.locked }
        lock = fd
        do {
            for folder in ["Staging", "Snapshots", "Notes"] {
                let url = root.appendingPathComponent(folder)
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                try directory(url)
            }
        } catch { close(fd); throw error }
    }
    deinit { flock(lock, LOCK_UN); close(lock) }

    func allNotes() throws -> [MediaSnapshot] {
        let heads = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("Notes"), includingPropertiesForKeys: nil)
        return try heads.filter { $0.pathExtension == "json" }.map { url in
            guard let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent), let value = try load(id) else { throw MediaFailure.invalid }
            return value
        }.sorted { $0.note.id.uuidString < $1.note.id.uuidString }
    }

    func load(_ id: UUID) throws -> MediaSnapshot? {
        let head = headURL(id)
        if !FileManager.default.fileExists(atPath: head.path) { return nil }
        let value = try JSONDecoder().decode(Head.self, from: read(head, limit: 4096))
        let snapshot = try verify(snapshotURL(value.transactionID))
        guard snapshot.note.id == id else { throw MediaFailure.invalid }; return snapshot
    }

    @discardableResult func save(note: MediaNote, photos: [PhotoSelection], transactionID: UUID,
                                limits: MediaLimits, restoring: Bool = false,
                                checkpoint: (String) throws -> Void = { _ in }) throws -> MediaSnapshot {
        try limits.validate()
        guard !photos.isEmpty, photos.count <= budget.maximumFiles,
              Set(photos.map(\.id)).count == photos.count,
              photos.allSatisfy({ !$0.filename.isEmpty && $0.filename.utf8.count <= 4096 }) else { throw MediaFailure.invalid }
        let existing = try load(note.id), final = snapshotURL(transactionID)
        if FileManager.default.fileExists(atPath: final.path) {
            let saved = try verify(final)
            guard try mediaEncode(saved.note) == mediaEncode(note), saved.photos.map(\.id) == photos.map(\.id),
                  saved.photos.map(\.filename) == photos.map(\.filename) else { throw MediaFailure.wrongTransaction }
            if existing?.transactionID == transactionID { return saved }
            guard existing?.transactionID == saved.previousSnapshotID else { throw MediaFailure.stale }
            try enforceCount(photos, existing: existing, limits: limits, restoring: restoring)
            try publishHead(note.id, transactionID); return saved
        }
        try enforceCount(photos, existing: existing, limits: limits, restoring: restoring)
        let staging = root.appendingPathComponent("Staging").appendingPathComponent(transactionID.uuidString)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true); try directory(staging)
        let expected = Intent(note: note, photos: photos.map { .init(id: $0.id, filename: $0.filename) }, previous: existing?.transactionID)
        let intentURL = staging.appendingPathComponent("intent.json")
        if FileManager.default.fileExists(atPath: intentURL.path) {
            guard try read(intentURL, limit: budget.maximumManifestBytes) == mediaEncode(expected) else { throw MediaFailure.wrongTransaction }
        } else { try write(try mediaEncode(expected), to: intentURL, overwrite: false) }
        var records: [PhotoRecord] = [], total = 0
        for (index, photo) in photos.enumerated() {
            let target = staging.appendingPathComponent(photo.id.uuidString + ".original")
            let receipt = staging.appendingPathComponent(photo.id.uuidString + ".receipt")
            let record: PhotoRecord
            if FileManager.default.fileExists(atPath: receipt.path) {
                record = try JSONDecoder().decode(PhotoRecord.self, from: read(receipt, limit: 16 * 1024))
                guard record.id == photo.id, record.filename == photo.filename,
                      try MediaValidation.regularFile(target, limit: budget.maximumPhotoBytes) == record.bytes,
                      try mediaFileHash(target) == record.sha256 else { throw MediaFailure.invalid }
            } else {
                // A complete file without its receipt may be from a crash. Revalidate against the
                // still-available chosen source; never assume an unacknowledged partial copy is good.
                if FileManager.default.fileExists(atPath: target.path) {
                    guard try mediaFileHash(target) == mediaFileHash(photo.source) else { throw MediaFailure.invalid }
                } else { try copy(photo.source, to: target, limit: budget.maximumPhotoBytes) }
                let metadata = try MediaValidation.photo(target, budget: budget)
                record = PhotoRecord(id: photo.id, filename: photo.filename,
                                     bytes: try MediaValidation.regularFile(target, limit: budget.maximumPhotoBytes),
                                     sha256: try mediaFileHash(target), metadata: metadata)
                try write(try mediaEncode(record), to: receipt, overwrite: false)
            }
            total += record.bytes; guard total <= budget.maximumAggregatePhotoBytes else { throw MediaFailure.budget }
            if let old = existing?.photos.first(where: { $0.id == record.id }), old != record { throw MediaFailure.invalid }
            records.append(record); try sync(staging); try checkpoint("staged-\(index)")
        }
        let result = MediaSnapshot(transactionID: transactionID, previousSnapshotID: existing?.transactionID, note: note, photos: records)
        let manifest = try mediaEncode(result); guard manifest.count <= budget.maximumManifestBytes else { throw MediaFailure.budget }
        let manifestURL = staging.appendingPathComponent("manifest.json")
        if FileManager.default.fileExists(atPath: manifestURL.path) {
            guard try read(manifestURL, limit: budget.maximumManifestBytes) == manifest else { throw MediaFailure.wrongTransaction }
        } else { try write(manifest, to: manifestURL, overwrite: false) }
        let completeURL = staging.appendingPathComponent("complete.json")
        let complete = try mediaEncode(Completion(hash: mediaHash(manifest)))
        if FileManager.default.fileExists(atPath: completeURL.path) {
            guard try read(completeURL, limit: 4096) == complete else { throw MediaFailure.invalid }
        } else { try write(complete, to: completeURL, overwrite: false) }
        try sync(staging); _ = try verify(staging)
        try checkpoint("beforePublish")
        guard try load(note.id)?.transactionID == existing?.transactionID else { throw MediaFailure.stale }
        guard renamex_np(staging.path, final.path, UInt32(RENAME_EXCL)) == 0 else { throw MediaFailure.unavailable }
        try sync(final.deletingLastPathComponent()); try checkpoint("afterPublish")
        try publishHead(note.id, transactionID); try checkpoint("afterIndex")
        return result
    }

    func photoURL(_ photo: PhotoRecord, in snapshot: MediaSnapshot) throws -> URL {
        let url = snapshotURL(snapshot.transactionID).appendingPathComponent(photo.path)
        _ = try MediaValidation.regularFile(url, limit: budget.maximumPhotoBytes); return url
    }
    func export(_ noteID: UUID, to destination: URL) throws {
        guard let saved = try load(noteID) else { throw MediaFailure.unavailable }
        guard destination.isFileURL, destination.standardizedFileURL.path == destination.resolvingSymlinksInPath().path,
              !FileManager.default.fileExists(atPath: destination.path),
              !destination.path.hasPrefix(root.path + "/"), !root.path.hasPrefix(destination.path + "/") else { throw MediaFailure.destinationExists }
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".media-export-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        for photo in saved.photos { try copy(photoURL(photo, in: saved), to: staging.appendingPathComponent(photo.path), limit: budget.maximumPhotoBytes) }
        let manifest = try mediaEncode(saved)
        try write(manifest, to: staging.appendingPathComponent("manifest.json"), overwrite: false)
        try write(try mediaEncode(Completion(hash: mediaHash(manifest))), to: staging.appendingPathComponent("complete.json"), overwrite: false)
        try sync(staging); _ = try verify(staging)
        guard !FileManager.default.fileExists(atPath: destination.path), renamex_np(staging.path, destination.path, UInt32(RENAME_EXCL)) == 0 else { throw MediaFailure.destinationExists }
        try sync(destination.deletingLastPathComponent())
    }
    @discardableResult func restore(from bundle: URL, limits: MediaLimits) throws -> MediaSnapshot {
        let snapshot = try verify(bundle)
        guard try load(snapshot.note.id) == nil else { throw MediaFailure.destinationExists }
        let selections = snapshot.photos.map { PhotoSelection(id: $0.id, filename: $0.filename, source: bundle.appendingPathComponent($0.path)) }
        return try save(note: snapshot.note, photos: selections, transactionID: snapshot.transactionID, limits: limits, restoring: true)
    }

    private func enforceCount(_ photos: [PhotoSelection], existing: MediaSnapshot?, limits: MediaLimits, restoring: Bool) throws {
        if restoring { return }
        let old = Set(existing?.photos.map(\.id) ?? [])
        if photos.contains(where: { !old.contains($0.id) }), photos.count > limits.maximumPhotosPerNote { throw MediaFailure.photoCount }
        // Settings may be lowered below a saved count; metadata-only saves retain all original IDs.
        guard old.isSubset(of: Set(photos.map(\.id))) else { throw MediaFailure.unsupported }
    }
    private func verify(_ folder: URL) throws -> MediaSnapshot {
        try directory(folder)
        let bytes = try read(folder.appendingPathComponent("manifest.json"), limit: budget.maximumManifestBytes)
        let marker = try JSONDecoder().decode(Completion.self, from: read(folder.appendingPathComponent("complete.json"), limit: 4096))
        guard marker.format == "jot.media.prototype.complete.v1", marker.hash == mediaHash(bytes) else { throw MediaFailure.invalid }
        let value = try JSONDecoder().decode(MediaSnapshot.self, from: bytes)
        guard value.format == "jot.media.prototype.v1", !value.photos.isEmpty,
              value.photos.count <= budget.maximumFiles, Set(value.photos.map(\.id)).count == value.photos.count else { throw MediaFailure.invalid }
        var total = 0
        for photo in value.photos {
            let url = folder.appendingPathComponent(photo.path)
            guard !photo.filename.isEmpty, photo.filename.utf8.count <= 4096,
                  try MediaValidation.regularFile(url, limit: budget.maximumPhotoBytes) == photo.bytes,
                  try mediaFileHash(url) == photo.sha256, try MediaValidation.photo(url, budget: budget) == photo.metadata else { throw MediaFailure.invalid }
            total += photo.bytes; guard total <= budget.maximumAggregatePhotoBytes else { throw MediaFailure.budget }
        }
        return value
    }
    private func snapshotURL(_ id: UUID) -> URL { root.appendingPathComponent("Snapshots").appendingPathComponent(id.uuidString) }
    private func headURL(_ id: UUID) -> URL { root.appendingPathComponent("Notes").appendingPathComponent(id.uuidString + ".json") }
    private func publishHead(_ note: UUID, _ transaction: UUID) throws {
        try write(try mediaEncode(Head(transactionID: transaction)), to: headURL(note), overwrite: true)
        try sync(headURL(note).deletingLastPathComponent())
    }
    private func directory(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true,
              url.standardizedFileURL.path == url.resolvingSymlinksInPath().path else { throw MediaFailure.unsafePath }
    }
    private func read(_ url: URL, limit: Int) throws -> Data {
        _ = try MediaValidation.regularFile(url, limit: limit); return try Data(contentsOf: url)
    }
    private func write(_ data: Data, to url: URL, overwrite: Bool) throws {
        if !overwrite {
            try data.write(to: url, options: .withoutOverwriting)
            let file = try FileHandle(forWritingTo: url); defer { try? file.close() }; try file.synchronize()
        } else {
            if FileManager.default.fileExists(atPath: url.path) { _ = try MediaValidation.regularFile(url, limit: 4096) }
            let temporary = url.deletingLastPathComponent().appendingPathComponent(".head-" + UUID().uuidString)
            try write(data, to: temporary, overwrite: false)
            guard rename(temporary.path, url.path) == 0 else { throw MediaFailure.unavailable }
        }
    }
    private func copy(_ source: URL, to target: URL, limit: Int) throws {
        let count = try MediaValidation.regularFile(source, limit: limit)
        let temporary = target.deletingLastPathComponent().appendingPathComponent(".copy-" + UUID().uuidString)
        let input = try FileHandle(forReadingFrom: source); defer { try? input.close() }
        guard FileManager.default.createFile(atPath: temporary.path, contents: nil) else { throw MediaFailure.unavailable }
        let output = try FileHandle(forWritingTo: temporary); defer { try? output.close() }
        var total = 0
        while let block = try input.read(upToCount: 128 * 1024), !block.isEmpty {
            total += block.count; guard total <= limit else { throw MediaFailure.budget }; try output.write(contentsOf: block)
        }
        guard total == count else { throw MediaFailure.invalid }; try output.synchronize()
        guard !FileManager.default.fileExists(atPath: target.path), renamex_np(temporary.path, target.path, UInt32(RENAME_EXCL)) == 0 else { throw MediaFailure.destinationExists }
        try sync(target.deletingLastPathComponent())
    }
    private func sync(_ folder: URL) throws {
        let fd = open(folder.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW); guard fd >= 0 else { throw MediaFailure.unsafePath }
        defer { close(fd) }; guard fsync(fd) == 0 else { throw MediaFailure.unavailable }
    }
}
