import CryptoKit
import Darwin
import Foundation

/// Copies only a completed snapshot's declared files. The caller holds a one-shot
/// security scope; external reads/writes are coordinated on this background actor.
actor BackupFolderTransfer {
    private let fm = FileManager.default
    private let limit = 32 * 1024 * 1024

    func deliver(_ source: URL, into folder: URL, name: String) throws -> URL {
        guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), name != ".", name != ".." else { throw PortableError.unsafePath }
        var error: NSError?
        var result: Result<URL, Error>?
        NSFileCoordinator().coordinate(writingItemAt: folder, options: .forMerging, error: &error) { coordinated in
            result = Result {
                let marker = coordinated.appendingPathComponent("complete.json")
                if exists(marker) {
                    if let value = try? JSONDecoder().decode(BackupCompletion.self, from: read(coordinated, path: "complete.json", maximum: 4096)),
                       value.format.hasPrefix("jot.snapshot.complete.") { throw BackupAccessError.snapshotDestination }
                }
                return try copySnapshot(source, to: coordinated.appendingPathComponent(name, isDirectory: true))
            }
        }
        if let error { throw error }
        guard let result else { throw BackupAccessError.unavailable }
        return try result.get()
    }

    func receive(_ source: URL, into destination: URL) throws -> URL {
        var error: NSError?
        var result: Result<URL, Error>?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &error) { coordinated in
            result = Result { try copySnapshot(coordinated, to: destination) }
        }
        if let error { throw error }
        guard let result else { throw BackupAccessError.unavailable }
        return try result.get()
    }

    private func digest(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }
    private func exists(_ url: URL) -> Bool { var value = stat(); return lstat(url.path, &value) == 0 }
    private func directory(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw PortableError.unsafePath }
    }
    private func read(_ root: URL, path: String, maximum: Int) throws -> Data {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") && !$0.contains(":") }) else { throw PortableError.unsafePath }
        try directory(root)
        var url = root
        for (i, part) in parts.enumerated() {
            url.appendPathComponent(String(part))
            if i != parts.count - 1 { try directory(url) }
        }
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { throw BackupAccessError.unavailable }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size >= 0, info.st_size <= maximum else { throw PortableError.limitExceeded }
        let bytes = try file.read(upToCount: maximum + 1) ?? Data()
        guard bytes.count == info.st_size, bytes.count <= maximum else { throw PortableError.changedFile }
        return bytes
    }
    private func write(_ bytes: Data, to url: URL) throws {
        try bytes.write(to: url, options: .withoutOverwriting)
        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        try file.synchronize()
    }
    private func sync(_ url: URL) throws {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { throw BackupAccessError.unavailable }
        defer { close(fd) }
        guard fsync(fd) == 0 else { throw BackupAccessError.unavailable }
    }

    private func copySnapshot(_ source: URL, to destination: URL) throws -> URL {
        let input = source.resolvingSymlinksInPath().standardizedFileURL.path
        let output = destination.resolvingSymlinksInPath().standardizedFileURL.path
        guard source.isFileURL, destination.isFileURL, input != output,
              !output.hasPrefix(input + "/"), !input.hasPrefix(output + "/") else { throw PortableError.unsafePath }
        guard !exists(destination) else { throw PortableError.destinationExists }
        try directory(destination.deletingLastPathComponent())
        try directory(source)
        guard exists(source.appendingPathComponent("complete.json")), exists(source.appendingPathComponent("manifest.json")) else {
            throw BackupAccessError.notABackup
        }
        let completionData = try read(source, path: "complete.json", maximum: 4096)
        let completion = try JSONDecoder().decode(BackupCompletion.self, from: completionData)
        let manifestData = try read(source, path: "manifest.json", maximum: limit)
        guard completion.format == "jot.snapshot.complete.v1", digest(manifestData) == completion.manifestSHA256 else { throw PortableError.changedFile }
        let manifest = try JSONDecoder().decode(BackupManifest.self, from: manifestData)
        try manifest.library.validate()
        guard completion.snapshotID == manifest.library.snapshotID, manifest.files.count <= 20_000 else { throw PortableError.invalidSnapshot }
        var total = 0
        for (path, file) in manifest.files {
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, ["Notes", "Attachments"].contains(String(parts[0])),
                  parts[1] != ".", parts[1] != "..", !parts[1].isEmpty,
                  !parts[1].contains("\\"), !parts[1].contains(":"),
                  file.byteCount >= 0, file.byteCount <= limit,
                  file.sha256.count == 64, file.sha256.allSatisfy({ "0123456789abcdef".contains($0) }) else { throw PortableError.invalidSnapshot }
            total += file.byteCount
            guard total <= 1_200_000_000 else { throw PortableError.limitExceeded }
        }
        let staging = destination.deletingLastPathComponent().appendingPathComponent(".jot-folder-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        do {
            for name in ["Notes", "Attachments"] { try fm.createDirectory(at: staging.appendingPathComponent(name), withIntermediateDirectories: false) }
            for (path, info) in manifest.files {
                try Task.checkCancellation()
                let bytes = try read(source, path: path, maximum: info.byteCount)
                guard bytes.count == info.byteCount, digest(bytes) == info.sha256 else { throw PortableError.changedFile }
                try write(bytes, to: staging.appendingPathComponent(path))
            }
            try write(manifestData, to: staging.appendingPathComponent("manifest.json"))
            try sync(staging.appendingPathComponent("Notes")); try sync(staging.appendingPathComponent("Attachments"))
            try write(completionData, to: staging.appendingPathComponent("complete.json"))
            try sync(staging)
            try Task.checkCancellation()
            guard !exists(destination) else { throw PortableError.destinationExists }
            try fm.moveItem(at: staging, to: destination)
            try sync(destination.deletingLastPathComponent())
            return destination
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
    }
}

enum BackupAccessError: LocalizedError {
    case unavailable, invalidIdentity, snapshotDestination, notABackup
    var errorDescription: String? {
        switch self {
        case .unavailable: "That folder or backup is unavailable. Make it available in Files, then choose it again."
        case .notABackup: "Choose a completed, downloaded Jot backup folder. Your current library is unchanged."
        case .snapshotDestination: "Choose the parent folder for backups, rather than an existing dated backup folder."
        case .invalidIdentity: "The saved library identity could not be read. Your notes have not been changed."
        }
    }
}

/// No URL/bookmark is retained. False can mean no scope is needed for an app-owned URL.
enum BackupFolderAccess {
    static func begin(_ url: URL) throws -> Bool {
        let started = url.startAccessingSecurityScopedResource()
        if started { return true }
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
        let path = url.resolvingSymlinksInPath().path
        guard url.isFileURL, path.hasPrefix(home + "/") else { throw BackupAccessError.unavailable }
        return false
    }
}
