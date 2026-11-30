import CryptoKit
import Darwin
import Foundation

/// Audio format used for every Watch recording.
///
/// Uncompressed 16-bit mono PCM inside a CAF file. CAF is used because a file whose recording was
/// cut short (app exit, crash, battery) can be repaired by fixing one length field: the audio itself
/// is stored as plain frames, with no index written only at the end (unlike M4A/AAC).
/// The cost is size: about 1.9 MB per minute at 16 kHz.
enum WatchAudioFormat {
    static let identifier = "caf-lpcm-s16le-16khz-mono"
    static let fileExtension = "caf"
    static let sampleRate: Double = 16_000
    static let channels = 1
    static let bitsPerChannel = 16
}

/// A saved Watch recording. Saved recordings are never deleted by the Watch app.
struct WatchRecording: Codable, Equatable, Identifiable, Sendable {
    static let currentVersion = 1

    var version: Int
    var id: UUID
    var startedAt: Date
    var savedAt: Date
    var duration: TimeInterval
    var byteCount: Int64
    /// Lowercase hex SHA-256 of the audio file.
    var sha256: String
    var fileName: String
    var audioFormat: String
    /// True when this was rescued from an unfinished draft at launch rather than saved with Save.
    var recovered: Bool
}

/// An unfinished recording. Its audio file is being written by the recorder.
struct WatchDraft: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var id: UUID
    var startedAt: Date
    /// Set when the user tapped Save, before any file moves. If the app stops part-way through saving,
    /// recovery finishes it as a normal save (not "recovered") with this time.
    var saveRequestedAt: Date?
}

/// What one recovery pass did. Drafts that could not be finished stay on disk for the next launch.
struct WatchRecoveryResult: Equatable, Sendable {
    var recovered: [WatchRecording] = []
    var failed: [UUID] = []
}

enum WatchStoreError: Error, Equatable {
    case draftNotFound
    case alreadySaved
    case unreadableManifest
    case checksumMismatch
}

/// Files-only store for Watch recordings. Platform-neutral (Foundation and CryptoKit only) so a later
/// phone-transfer step can share it.
///
/// Layout under `root`:
/// - `Drafts/<id>.json` and `Drafts/<id>.caf`: a recording in progress.
/// - `Saved/<id>.caf` and `Saved/<id>.json`: a saved recording and its manifest.
///
/// Save order: repair the audio if needed, sync it, move it into `Saved` (an atomic rename),
/// write the manifest (temporary file, sync, atomic rename), then remove the draft manifest.
/// Every intermediate state is finished by `recoverDrafts()` at the next launch.
final class WatchRecordingStore: @unchecked Sendable {
    let root: URL
    private let manager = FileManager.default
    private let lock = NSLock()
    /// Drafts this process is still recording. Recovery never touches them.
    private var activeDraftIDs = Set<UUID>()

    init(root: URL) {
        self.root = root
    }

    static func defaultRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("WatchRecordings", isDirectory: true)
    }

    var draftsDirectory: URL { root.appendingPathComponent("Drafts", isDirectory: true) }
    var savedDirectory: URL { root.appendingPathComponent("Saved", isDirectory: true) }

    // MARK: Drafts

    /// Records the start of a recording before any audio exists, so an interruption is always findable.
    func beginDraft(id: UUID = UUID(), startedAt: Date = .now) throws -> WatchDraft {
        try locked {
            try prepare()
            let draft = WatchDraft(version: WatchDraft.currentVersion, id: id, startedAt: startedAt, saveRequestedAt: nil)
            activeDraftIDs.insert(id)
            do { try durableWrite(JSONEncoder.store.encode(draft), to: draftManifestURL(id)) } catch {
                activeDraftIDs.remove(id)
                throw error
            }
            return draft
        }
    }

    /// Marks a draft as no longer being recorded, so a later recovery pass may finish it.
    func endRecording(_ id: UUID) {
        lock.lock()
        activeDraftIDs.remove(id)
        lock.unlock()
    }

    /// Notes that the user tapped Save. Written before any file moves.
    func markSaveRequested(_ id: UUID, at savedAt: Date) throws {
        try locked {
            guard var draft = try? JSONDecoder.store.decode(WatchDraft.self, from: Data(contentsOf: draftManifestURL(id))),
                  draft.saveRequestedAt == nil else { return }
            draft.saveRequestedAt = savedAt
            try durableWrite(JSONEncoder.store.encode(draft), to: draftManifestURL(id))
        }
    }

    /// Where the recorder must write the draft's audio.
    func draftAudioURL(_ id: UUID) -> URL {
        draftsDirectory.appendingPathComponent("\(id.uuidString).\(WatchAudioFormat.fileExtension)")
    }

    /// Finishes a draft the user chose to Save.
    func saveDraft(_ id: UUID, savedAt: Date = .now) throws -> WatchRecording {
        endRecording(id)
        try markSaveRequested(id, at: savedAt)
        return try locked {
            if let existing = try? readSavedManifest(id) { return existing }
            guard manager.fileExists(atPath: draftManifestURL(id).path)
                    || manager.fileExists(atPath: draftAudioURL(id).path) else { throw WatchStoreError.draftNotFound }
            guard let saved = try finalize(id, savedAt: savedAt, recovered: false) else { throw WatchStoreError.draftNotFound }
            return saved
        }
    }

    /// Removes an unsaved draft after the user confirmed Discard. Refuses to touch saved recordings.
    func discardDraft(_ id: UUID) throws {
        endRecording(id)
        try locked {
            if manager.fileExists(atPath: savedAudioURL(id).path) || manager.fileExists(atPath: savedManifestURL(id).path) {
                throw WatchStoreError.alreadySaved
            }
            try removeIfPresent(draftAudioURL(id))
            try removeIfPresent(draftManifestURL(id))
            syncDirectory(draftsDirectory)
        }
    }

    /// Turns every unfinished draft into a saved recording. Call at launch.
    /// Skips any draft this process is still recording. Drafts that never produced any audio bytes have
    /// nothing to keep and are cleared. A saved recording whose manifest is damaged gets a rebuilt one;
    /// the damaged file is set aside, never deleted. One draft failing does not stop the others.
    @discardableResult
    func recoverDrafts(savedAt: Date = .now) throws -> WatchRecoveryResult {
        try locked {
            try prepare()
            var ids = Set<UUID>()
            for url in try contents(draftsDirectory) {
                if let id = recordingID(url, extensions: ["json", WatchAudioFormat.fileExtension]) { ids.insert(id) }
            }
            for url in try contents(savedDirectory) where url.pathExtension == WatchAudioFormat.fileExtension {
                if let id = recordingID(url, extensions: [WatchAudioFormat.fileExtension]),
                   !manager.fileExists(atPath: savedManifestURL(id).path) || savedManifestIsDamaged(id) { ids.insert(id) }
            }
            var result = WatchRecoveryResult()
            for id in ids.subtracting(activeDraftIDs).sorted(by: { $0.uuidString < $1.uuidString }) {
                do {
                    if let recording = try finalize(id, savedAt: savedAt, recovered: true) { result.recovered.append(recording) }
                } catch {
                    result.failed.append(id) // Files stay where they are; the next launch tries again.
                }
            }
            result.recovered.sort { $0.startedAt < $1.startedAt }
            return result
        }
    }

    // MARK: Saved recordings

    /// Saved recordings, newest first. Unreadable manifests are skipped, never deleted.
    func savedRecordings() throws -> [WatchRecording] {
        try locked {
            try prepare()
            return try contents(savedDirectory)
                .filter { $0.pathExtension == "json" }
                .compactMap { url in recordingID(url, extensions: ["json"]).flatMap { try? readSavedManifest($0) } }
                .sorted { $0.startedAt > $1.startedAt }
        }
    }

    func savedAudioURL(_ id: UUID) -> URL {
        savedDirectory.appendingPathComponent("\(id.uuidString).\(WatchAudioFormat.fileExtension)")
    }

    /// Checks the saved audio still matches its recorded size and checksum.
    func verify(_ recording: WatchRecording) throws {
        let url = savedAudioURL(recording.id)
        let size = try fileSize(url)
        guard size == recording.byteCount, try Self.sha256(of: url) == recording.sha256 else {
            throw WatchStoreError.checksumMismatch
        }
    }

    func handoffRecord(for recording: WatchRecording) -> WatchHandoffRecord {
        WatchHandoffRecord(recording: recording)
    }

    // MARK: Checksum

    /// Streaming SHA-256 so long recordings are never loaded into memory at once.
    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 256 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Finalize

    private func finalize(_ id: UUID, savedAt: Date, recovered: Bool) throws -> WatchRecording? {
        if let existing = try? readSavedManifest(id) {
            try removeIfPresent(draftManifestURL(id))
            return existing
        }
        let draft = try? JSONDecoder.store.decode(WatchDraft.self, from: Data(contentsOf: draftManifestURL(id)))
        let draftAudio = draftAudioURL(id)
        let savedAudio = savedAudioURL(id)

        if manager.fileExists(atPath: draftAudio.path) {
            if try fileSize(draftAudio) == 0 {
                // The recorder never wrote a byte. There is no audio to keep.
                try removeIfPresent(draftAudio)
                try removeIfPresent(draftManifestURL(id))
                syncDirectory(draftsDirectory)
                return nil
            }
            // A file that cannot be parsed is still kept as it is; it is never dropped.
            _ = try? CAFFile.repairIfNeeded(draftAudio)
            try syncFile(draftAudio)
            guard rename(draftAudio.path, savedAudio.path) == 0 else { throw posixError() }
            syncDirectory(draftsDirectory)
            syncDirectory(savedDirectory)
        } else if !manager.fileExists(atPath: savedAudio.path) {
            // Started but no audio file was ever created (for example, permission was refused).
            try removeIfPresent(draftManifestURL(id))
            syncDirectory(draftsDirectory)
            return nil
        } else {
            // Moved into Saved before an interruption; make sure its length field is right.
            if (try? CAFFile.repairIfNeeded(savedAudio)) == true { try syncFile(savedAudio) }
        }

        let startedAt = draft?.startedAt ?? creationDate(savedAudio) ?? savedAt
        let userSavedAt = draft?.saveRequestedAt
        let recording = WatchRecording(
            version: WatchRecording.currentVersion,
            id: id,
            startedAt: startedAt,
            savedAt: userSavedAt ?? savedAt,
            duration: (try? CAFFile.inspect(savedAudio).duration) ?? 0,
            byteCount: try fileSize(savedAudio),
            sha256: try Self.sha256(of: savedAudio),
            fileName: savedAudio.lastPathComponent,
            audioFormat: WatchAudioFormat.identifier,
            recovered: recovered && userSavedAt == nil
        )
        try setAsideDamagedManifest(id)
        try durableWrite(JSONEncoder.store.encode(recording), to: savedManifestURL(id))
        try removeIfPresent(draftManifestURL(id))
        syncDirectory(draftsDirectory)
        return recording
    }

    // MARK: Files

    private func draftManifestURL(_ id: UUID) -> URL { draftsDirectory.appendingPathComponent("\(id.uuidString).json") }
    private func savedManifestURL(_ id: UUID) -> URL { savedDirectory.appendingPathComponent("\(id.uuidString).json") }

    private func readSavedManifest(_ id: UUID) throws -> WatchRecording {
        let url = savedManifestURL(id)
        guard try fileSize(url) < 64 * 1024 else { throw WatchStoreError.unreadableManifest }
        guard let recording = try? JSONDecoder.store.decode(WatchRecording.self, from: Data(contentsOf: url)),
              recording.id == id, recording.version == WatchRecording.currentVersion else {
            throw WatchStoreError.unreadableManifest
        }
        return recording
    }

    /// True only when the manifest could be read but is not a valid recording (never for a read failure).
    private func savedManifestIsDamaged(_ id: UUID) -> Bool {
        let url = savedManifestURL(id)
        guard manager.fileExists(atPath: url.path), (try? Data(contentsOf: url)) != nil else { return false }
        return (try? readSavedManifest(id)) == nil
    }

    /// Keeps a damaged manifest beside the audio under another name, so a rebuilt one can take its place.
    private func setAsideDamagedManifest(_ id: UUID) throws {
        guard savedManifestIsDamaged(id) else { return }
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let aside = savedDirectory.appendingPathComponent("\(id.uuidString).json.damaged-\(stamp)")
        guard rename(savedManifestURL(id).path, aside.path) == 0 else { throw posixError() }
        syncDirectory(savedDirectory)
    }

    private func recordingID(_ url: URL, extensions: Set<String>) -> UUID? {
        guard extensions.contains(url.pathExtension),
              let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
              url.deletingPathExtension().lastPathComponent == id.uuidString else { return nil }
        return id
    }

    private func prepare() throws {
        for directory in [root, draftsDirectory, savedDirectory] where !manager.fileExists(atPath: directory.path) {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            // Keep writing while the Watch is locked (wrist down) after its first unlock.
            #if os(watchOS) || os(iOS)
            try? manager.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                       ofItemAtPath: directory.path)
            #endif
        }
    }

    private func contents(_ directory: URL) throws -> [URL] {
        try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { !$0.lastPathComponent.hasPrefix(".") }
    }

    private func fileSize(_ url: URL) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true, let size = values.fileSize else {
            throw WatchStoreError.unreadableManifest
        }
        return Int64(size)
    }

    private func creationDate(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
    }

    private func durableWrite(_ data: Data, to url: URL) throws {
        let temporary = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
        guard manager.createFile(atPath: temporary.path, contents: nil) else { throw posixError() }
        do {
            let handle = try FileHandle(forWritingTo: temporary)
            try handle.write(contentsOf: data)
            try handle.synchronize()
            try handle.close()
            guard rename(temporary.path, url.path) == 0 else { throw posixError() }
        } catch {
            try? manager.removeItem(at: temporary)
            throw error
        }
        syncDirectory(url.deletingLastPathComponent())
    }

    private func syncFile(_ url: URL) throws {
        let handle = try FileHandle(forUpdating: url)
        try handle.synchronize()
        try handle.close()
    }

    private func syncDirectory(_ url: URL) {
        let descriptor = open(url.path, O_RDONLY)
        guard descriptor >= 0 else { return }
        _ = fsync(descriptor)
        close(descriptor)
    }

    private func removeIfPresent(_ url: URL) throws {
        if manager.fileExists(atPath: url.path) { try manager.removeItem(at: url) }
    }

    private func posixError() -> Error { NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }

    private func locked<T>(_ body: () throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}

private extension JSONEncoder {
    static var store: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var store: JSONDecoder {
        let decoder = JSONDecoder()
        return decoder
    }
}
