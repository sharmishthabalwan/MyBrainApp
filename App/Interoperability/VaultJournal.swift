import Foundation
import Darwin

/// A bounded prototype journal, deliberately unlinked from the running application.
/// Holds an exclusive filesystem lock for its lifetime. No automatic deletion/pruning.
final class VaultJournal {
    private(set) var manifest: VaultRecoveryManifest
    private let directory: Int32
    private let lock: Int32
    private let quota: Int
    private let beforePublish: (() throws -> Void)?
    private var unusable = false
    private static let maximumFile = 16 * 1024 * 1024
    private struct Head: Codable { var format = "jot.journal-head.v1"; var file: String; var hash: String }

    init(root: URL, libraryID: UUID, vaultID: UUID, quota: Int = 128 * 1024 * 1024,
         beforePublish: (() throws -> Void)? = nil) throws {
        guard root.isFileURL, root.standardizedFileURL.path == root.resolvingSymlinksInPath().path,
              quota > 0 else { throw VaultRecoveryError.unsafePath }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let fd = open(root.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW)
        guard fd >= 0 else { throw VaultRecoveryError.unsafePath }
        let lockFD = openat(fd, "lock", O_RDWR | O_CREAT | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard lockFD >= 0 else { close(fd); throw VaultRecoveryError.unsafePath }
        var info = stat()
        guard fstat(lockFD, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else {
            close(lockFD); close(fd); throw VaultRecoveryError.locked
        }
        directory = fd; lock = lockFD; self.quota = quota; self.beforePublish = beforePublish
        manifest = VaultRecoveryManifest(libraryID: libraryID, vaultID: vaultID)
        do {
            var headInfo = stat()
            if fstatat(fd, "HEAD", &headInfo, AT_SYMLINK_NOFOLLOW) == 0 {
                guard (headInfo.st_mode & S_IFMT) == S_IFREG else { throw VaultRecoveryError.unsafePath }
                let head = try JSONDecoder().decode(Head.self, from: read("HEAD"))
                guard head.format == "jot.journal-head.v1", Self.snapshotName(head.file) else { throw VaultRecoveryError.corrupt }
                let data = try read(head.file)
                guard VaultDigest.bytes(data) == head.hash else { throw VaultRecoveryError.corrupt }
                let value = try JSONDecoder().decode(VaultRecoveryManifest.self, from: data)
                try validate(value)
                guard value.libraryID == libraryID, value.vaultID == vaultID else { throw VaultRecoveryError.invalid }
                manifest = value
            } else {
                guard errno == ENOENT, try entries().allSatisfy({ $0 == "lock" }) else { throw VaultRecoveryError.corrupt }
                try commit(manifest)
            }
        } catch { throw error }
    }

    deinit { flock(lock, LOCK_UN); close(lock); close(directory) }

    func active() throws {
        guard !unusable else { throw VaultRecoveryError.needsReopen }
        guard manifest.enabled else { throw VaultRecoveryError.inactive }
    }

    func commit(_ next: VaultRecoveryManifest) throws {
        guard !unusable else { throw VaultRecoveryError.needsReopen }
        try validate(next)
        guard next.libraryID == manifest.libraryID, next.vaultID == manifest.vaultID else { throw VaultRecoveryError.invalid }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let payload = try encoder.encode(next)
        guard payload.count <= Self.maximumFile else { throw VaultRecoveryError.quota }
        let snapshot = "state-" + UUID().uuidString + ".json"
        let head = try encoder.encode(Head(file: snapshot, hash: VaultDigest.bytes(payload)))
        var size = 0
        for entry in try entries() {
            var info = stat()
            guard fstatat(directory, entry, &info, AT_SYMLINK_NOFOLLOW) == 0,
                  (info.st_mode & S_IFMT) == S_IFREG, info.st_size >= 0 else { throw VaultRecoveryError.unsafePath }
            size += Int(info.st_size)
        }
        guard size + payload.count + head.count <= quota else { throw VaultRecoveryError.quota }
        do {
            try write(payload, to: snapshot)
            guard fsync(directory) == 0 else { throw VaultRecoveryError.unavailable }
            try beforePublish?()
            let temporary = "head-" + UUID().uuidString + ".tmp"
            try write(head, to: temporary)
            guard renameat(directory, temporary, directory, "HEAD") == 0, fsync(directory) == 0 else { throw VaultRecoveryError.unavailable }
            manifest = next
        } catch {
            // Publication may already have happened. Never continue from stale in-memory state.
            unusable = true; throw error
        }
    }

    private func validate(_ value: VaultRecoveryManifest) throws {
        guard value.format == "jot.journal.v1", value.versions.count <= 4096,
              value.operations.count <= 4096, value.reservedIDs.count <= 4096,
              value.bases.count <= 10_000 else { throw VaultRecoveryError.corrupt }
        for (key, version) in value.versions {
            try version.validate(libraryID: value.libraryID)
            guard key == version.id else { throw VaultRecoveryError.corrupt }
        }
        for (key, operation) in value.operations {
            let ids = [operation.localID, operation.externalID, operation.targetID].compactMap { $0 }
            guard key == operation.id, !ids.isEmpty,
                  ids.allSatisfy({ value.versions[$0]?.noteID == operation.noteID }) else { throw VaultRecoveryError.corrupt }
            let expectedID = VaultDigest.value([operation.generation.uuidString, operation.noteID.uuidString, operation.localID ?? "absent", operation.externalID ?? "absent", operation.targetID, String(operation.attempt)])
            guard operation.attempt >= 0, operation.attempt <= 4096, key == expectedID else { throw VaultRecoveryError.corrupt }
            if operation.stage == .superseded {
                guard let replacement = operation.replacementID, replacement != key,
                      value.operations[replacement]?.noteID == operation.noteID else { throw VaultRecoveryError.corrupt }
            } else if operation.replacementID != nil { throw VaultRecoveryError.corrupt }
        }
        for (note, id) in value.bases where value.versions[id]?.noteID.uuidString != note { throw VaultRecoveryError.corrupt }
        guard value.reservedIDs.keys.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 256 }) else { throw VaultRecoveryError.corrupt }
    }

    private static func snapshotName(_ name: String) -> Bool {
        name.hasPrefix("state-") && name.hasSuffix(".json") && UUID(uuidString: String(name.dropFirst(6).dropLast(5))) != nil
    }
    private func read(_ name: String) throws -> Data {
        guard name == "HEAD" || Self.snapshotName(name) else { throw VaultRecoveryError.unsafePath }
        let fd = openat(directory, name, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { throw VaultRecoveryError.corrupt }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size >= 0, info.st_size <= Self.maximumFile else { throw VaultRecoveryError.corrupt }
        let data = try handle.read(upToCount: Self.maximumFile + 1) ?? Data()
        guard data.count == info.st_size else { throw VaultRecoveryError.corrupt }
        return data
    }
    private func write(_ data: Data, to name: String) throws {
        let fd = openat(directory, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw VaultRecoveryError.unavailable }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        try handle.write(contentsOf: data); try handle.synchronize()
    }
    private func entries() throws -> [String] {
        let fd = dup(directory)
        guard fd >= 0, let stream = fdopendir(fd) else { if fd >= 0 { close(fd) }; throw VaultRecoveryError.unavailable }
        defer { closedir(stream) }
        rewinddir(stream)
        var names: [String] = []
        while let item = readdir(stream) {
            let name = withUnsafePointer(to: item.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXNAMLEN) + 1) { String(cString: $0) }
            }
            if name != "." && name != ".." { names.append(name) }
            guard names.count <= 20_000 else { throw VaultRecoveryError.quota }
        }
        return names
    }
}
