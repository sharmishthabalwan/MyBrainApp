import CryptoKit
import Darwin
import Foundation

/// Foundation checkpoint: explicit destinations only. No folder picker, cloud access,
/// automatic scheduling, live reconciliation or replacement of the running library.
@MainActor
enum LocalBackup {
    static func export(_ repository: NoteRepository, libraryID: UUID, to destination: URL,
                       beforePublish: (@Sendable () throws -> Void)? = nil) async throws -> PortableLibrary {
        let snapshot = try await repository.portablePersistence.snapshot(libraryID: libraryID)
        try await PortableBackupFiles().export(snapshot, vault: repository.audioVault, to: destination, beforePublish: beforePublish)
        return snapshot
    }

    /// Publishes a new directory containing Library.sqlite, Audio and restore-source.json.
    /// Existing destinations are always refused, including empty directories and prior restores.
    static func restore(from source: URL, to destination: URL,
                        beforeCommit: (@Sendable () throws -> Void)? = nil,
                        beforePublish: (@Sendable () throws -> Void)? = nil) async throws -> PortableLibrary {
        let files = PortableBackupFiles()
        let (snapshot, staging) = try await files.stageRestore(from: source, to: destination)
        var repository: NoteRepository?
        do {
            let opened = try await NoteRepository.open(at: staging.appendingPathComponent("Library.sqlite"), beforeCommit: beforeCommit)
            repository = opened
            try await opened.portablePersistence.install(snapshot)
            try await opened.close()
            repository = nil
            try Task.checkCancellation()
            try await files.publishRestore(staging, snapshot: snapshot, to: destination, beforePublish: beforePublish)
            return snapshot
        } catch {
            if let repository { try? await repository.close() }
            await files.removeStaging(staging)
            throw error
        }
    }
}

struct BackupManifest: Codable {
    var library: PortableLibrary
    var files: [String: BackupFile]
    var noteStateHashes: [String: String]
}
struct BackupFile: Codable { var byteCount: Int; var sha256: String }
struct BackupCompletion: Codable {
    var format = "jot.snapshot.complete.v1"
    var snapshotID: UUID
    var manifestSHA256: String
}
private struct BackupNoteState: Codable {
    var note: Note
    var transcripts: [Transcript]
    var memberships: [PortableLibrary.Membership]
    var areas: [AreaPreference]
}

/// File work stays off the UI executor. Each operation owns a unique sibling staging
/// directory; publication is a same-parent rename that refuses existing destinations.
private actor PortableBackupFiles {
    private let fm = FileManager.default
    private let manifestLimit = 32 * 1024 * 1024

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }
    private func digest(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }
    private func exists(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0
    }
    private func regular(_ url: URL, directory: Bool = false) throws {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
        guard values.isSymbolicLink != true, directory ? values.isDirectory == true : values.isRegularFile == true else {
            throw PortableError.unsafePath
        }
    }
    private func safeFile(_ root: URL, _ relative: String) throws -> URL {
        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") && !$0.contains(":") }) else {
            throw PortableError.unsafePath
        }
        try regular(root, directory: true)
        var url = root
        for (i, part) in parts.enumerated() {
            url.appendPathComponent(String(part))
            try regular(url, directory: i != parts.count - 1)
        }
        guard url.resolvingSymlinksInPath().path.hasPrefix(root.resolvingSymlinksInPath().path + "/") else { throw PortableError.unsafePath }
        return url
    }
    private func read(_ root: URL, _ relative: String, limit: Int) throws -> Data {
        let url = try safeFile(root, relative)
        // O_NOFOLLOW also guards the final component if it changes after the path check.
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { throw PortableError.changedFile }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG,
              info.st_size >= 0, info.st_size <= limit else { throw PortableError.limitExceeded }
        let bytes = try handle.read(upToCount: limit + 1) ?? Data()
        guard bytes.count == info.st_size, bytes.count <= limit else { throw PortableError.changedFile }
        return bytes
    }
    private func syncDirectory(_ url: URL) throws {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { throw PortableError.unsafePath }
        defer { close(fd) }
        guard fsync(fd) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
    private func write(_ bytes: Data, to url: URL) throws {
        try bytes.write(to: url, options: .withoutOverwriting)
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        try file.synchronize()
    }
    private func stage(for destination: URL) throws -> URL {
        guard destination.isFileURL else { throw PortableError.unsafePath }
        guard !exists(destination) else { throw PortableError.destinationExists }
        let parent = destination.deletingLastPathComponent()
        try regular(parent, directory: true)
        let staging = parent.appendingPathComponent(".jot-staging-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        return staging
    }
    private func publish(_ staging: URL, to destination: URL, beforePublish: (@Sendable () throws -> Void)?) throws {
        try Task.checkCancellation()
        try beforePublish?()
        guard !exists(destination) else { throw PortableError.destinationExists }
        try syncDirectory(staging)
        try fm.moveItem(at: staging, to: destination)
        try syncDirectory(destination.deletingLastPathComponent())
    }
    func removeStaging(_ url: URL) {
        // Only operation-owned staging paths, never a selected source or final destination.
        guard url.lastPathComponent.hasPrefix(".jot-staging-") else { return }
        try? fm.removeItem(at: url)
    }
    private func assetPath(_ asset: AudioAsset) -> String { "Attachments/" + asset.id.uuidString + ".m4a" }
    private func notePath(_ note: Note) -> String {
        let words = note.displayTitle.unicodeScalars.prefix(48).map { scalar -> String in
            let n = scalar.value
            return (n >= 48 && n <= 57) || (n >= 65 && n <= 90) || (n >= 97 && n <= 122) ? String(scalar) : "-"
        }.joined().split(separator: "-").joined(separator: "-")
        return "Notes/" + (words.isEmpty ? "Note" : words) + "--" + note.id.uuidString + ".md"
    }
    private func stateHash(_ note: Note, _ value: PortableLibrary) throws -> String {
        let memberships = value.memberships.filter { $0.noteID == note.id }
        let ids = Set(memberships.map(\.areaID))
        return try digest(encode(BackupNoteState(note: note, transcripts: value.transcripts.filter { $0.noteID == note.id },
            memberships: memberships, areas: value.areas.filter { ids.contains($0.id) })))
    }
    private func markdown(_ note: Note, _ value: PortableLibrary, stateHash: String) throws -> Data {
        let ids = Set(value.memberships.filter { $0.noteID == note.id }.map(\.areaID))
        struct Properties: Encodable {
            var jot_format = "jot.snapshot.v1"
            var jot_id: UUID
            var title: String
            var areas: [String]
            var pinned: Bool
            var jot_base_state_sha256: String
        }
        let properties = Properties(jot_id: note.id, title: note.title,
            areas: value.areas.filter { ids.contains($0.id) }.map(\.name), pinned: note.isPinned, jot_base_state_sha256: stateHash)
        var result = Data("---\n".utf8)
        result.append(try encode(properties)); result.append(Data("\n---\n".utf8))
        result.append(Data(note.content.utf8))
        if let audio = note.audio {
            result.append(Data(("\n\n---\n[Original audio](../" + assetPath(audio) + ")\n").utf8))
        }
        for transcript in value.transcripts where transcript.noteID == note.id && transcript.hasSavedText {
            result.append(Data(("\n\n## Saved transcript\n\n" + transcript.text + "\n").utf8))
        }
        return result
    }

    func export(_ value: PortableLibrary, vault: AudioVault, to destination: URL,
                beforePublish: (@Sendable () throws -> Void)?) async throws {
        try value.validate()
        guard try encode(value).count <= manifestLimit else { throw PortableError.limitExceeded }
        let managedRoot = vault.root.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        let target = destination.resolvingSymlinksInPath().standardizedFileURL.path
        guard target != managedRoot, !target.hasPrefix(managedRoot + "/") else { throw PortableError.unsafePath }
        let staging = try stage(for: destination)
        do {
            for name in ["Notes", "Attachments"] {
                try fm.createDirectory(at: staging.appendingPathComponent(name), withIntermediateDirectories: false)
            }
            var files = [String: BackupFile](), states = [String: String]()
            for note in value.notes {
                try Task.checkCancellation()
                let state = try stateHash(note, value)
                states[note.id.uuidString] = state
                let bytes = try markdown(note, value, stateHash: state), path = notePath(note)
                guard bytes.count <= manifestLimit else { throw PortableError.limitExceeded }
                try write(bytes, to: staging.appendingPathComponent(path))
                files[path] = BackupFile(byteCount: bytes.count, sha256: digest(bytes))
                if let asset = note.audio {
                    let source = try await vault.verifiedURL(asset)
                    let data = try read(source.deletingLastPathComponent(), source.lastPathComponent, limit: Int(AudioVault.maximumBytes))
                    guard data.count == asset.byteCount, digest(data) == asset.checksum else { throw PortableError.changedFile }
                    let target = assetPath(asset)
                    try write(data, to: staging.appendingPathComponent(target))
                    files[target] = BackupFile(byteCount: data.count, sha256: digest(data))
                }
            }
            let manifest = try encode(BackupManifest(library: value, files: files, noteStateHashes: states))
            guard manifest.count <= manifestLimit else { throw PortableError.limitExceeded }
            try write(manifest, to: staging.appendingPathComponent("manifest.json"))
            try syncDirectory(staging.appendingPathComponent("Notes")); try syncDirectory(staging.appendingPathComponent("Attachments"))
            let completion = BackupCompletion(snapshotID: value.snapshotID, manifestSHA256: digest(manifest))
            try write(encode(completion), to: staging.appendingPathComponent("complete.json"))
            try publish(staging, to: destination, beforePublish: beforePublish)
        } catch {
            removeStaging(staging)
            throw error
        }
    }

    func stageRestore(from source: URL, to destination: URL) throws -> (PortableLibrary, URL) {
        let input = source.resolvingSymlinksInPath().standardizedFileURL.path
        let output = destination.resolvingSymlinksInPath().standardizedFileURL.path
        guard input != output, !output.hasPrefix(input + "/"), !input.hasPrefix(output + "/") else { throw PortableError.unsafePath }
        try regular(source, directory: true)
        guard exists(source.appendingPathComponent("complete.json")) else { throw PortableError.incomplete }
        let completion = try JSONDecoder().decode(BackupCompletion.self, from: read(source, "complete.json", limit: 4096))
        let bytes = try read(source, "manifest.json", limit: manifestLimit)
        guard completion.format == "jot.snapshot.complete.v1", digest(bytes) == completion.manifestSHA256 else { throw PortableError.changedFile }
        let manifest = try JSONDecoder().decode(BackupManifest.self, from: bytes)
        let value = manifest.library
        try value.validate()
        guard completion.snapshotID == value.snapshotID else { throw PortableError.invalidSnapshot }
        var expected = Set<String>(), hashes = [String: String]()
        for note in value.notes {
            expected.insert(notePath(note))
            if let audio = note.audio { expected.insert(assetPath(audio)) }
            hashes[note.id.uuidString] = try stateHash(note, value)
        }
        guard Set(manifest.files.keys) == expected, manifest.noteStateHashes == hashes else { throw PortableError.invalidSnapshot }
        let staging = try stage(for: destination)
        do {
            try fm.createDirectory(at: staging.appendingPathComponent("Audio/Files"), withIntermediateDirectories: true)
            for (path, file) in manifest.files {
                try Task.checkCancellation()
                guard file.byteCount >= 0, file.byteCount <= manifestLimit else { throw PortableError.limitExceeded }
                let data = try read(source, path, limit: file.byteCount)
                guard data.count == file.byteCount, digest(data) == file.sha256 else { throw PortableError.changedFile }
                if path.hasPrefix("Attachments/") {
                    guard let asset = value.notes.compactMap(\.audio).first(where: { assetPath($0) == path }),
                          data.count == asset.byteCount, digest(data) == asset.checksum else { throw PortableError.changedFile }
                    try write(data, to: staging.appendingPathComponent("Audio/" + asset.relativePath))
                } else {
                    guard let note = value.notes.first(where: { notePath($0) == path }),
                          try markdown(note, value, stateHash: hashes[note.id.uuidString]!) == data else { throw PortableError.changedFile }
                }
            }
            try syncDirectory(staging.appendingPathComponent("Audio/Files"))
            try syncDirectory(staging.appendingPathComponent("Audio"))
            return (value, staging)
        } catch {
            removeStaging(staging)
            throw error
        }
    }
    func publishRestore(_ staging: URL, snapshot: PortableLibrary, to destination: URL,
                        beforePublish: (@Sendable () throws -> Void)?) throws {
        struct Source: Codable { var libraryID: UUID; var snapshotID: UUID; var restoredAt: Date; var pausedTranscriptIDs: [UUID]; var noteCount: Int }
        let source = Source(libraryID: snapshot.libraryID, snapshotID: snapshot.snapshotID, restoredAt: .now,
                            pausedTranscriptIDs: snapshot.transcripts.filter { $0.status == .pending || $0.status == .running }.map(\.id), noteCount: snapshot.notes.count)
        try write(encode(source), to: staging.appendingPathComponent("restore-source.json"))
        try publish(staging, to: destination, beforePublish: beforePublish)
    }
}
