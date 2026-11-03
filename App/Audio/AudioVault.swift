import AVFoundation
import CryptoKit
import Darwin
import Foundation

/// Private app files, serialized independently of Core Data. Journals bridge the file/DB commit.
actor AudioVault {
    static let maximumBytes: Int64 = 25 * 1024 * 1024
    let root: URL
    private let manager = FileManager.default

    init(root: URL) { self.root = root }

    func begin() throws -> AudioDraft {
        try prepare()
        let draft = AudioDraft(id: UUID(), noteID: UUID(), createdAt: .now, title: "", asset: nil, published: false)
        try writeJournal(draft)
        return draft
    }

    func recordingURL(_ draft: AudioDraft) throws -> URL {
        let current = try readJournal(draft.id)
        guard current.noteID == draft.noteID, !current.published else { throw AudioCaptureError.changedFile }
        return stagingURL(draft.id)
    }

    func updateTitle(_ draft: AudioDraft, title: String) throws {
        var current = try readJournal(draft.id)
        guard current.noteID == draft.noteID else { throw AudioCaptureError.changedFile }
        current.title = title
        try writeJournal(current)
    }

    func finish(_ draft: AudioDraft) throws -> AudioDraft {
        var current = try readJournal(draft.id)
        guard current.noteID == draft.noteID else { throw AudioCaptureError.changedFile }
        if current.published {
            guard let asset = current.asset else { throw AudioCaptureError.invalidRecording }
            _ = try verifiedURL(asset)
            return current
        }
        let asset = try inspect(stagingURL(draft.id), draft: current)
        if let previous = current.asset, previous != asset { throw AudioCaptureError.changedFile }
        current.asset = asset
        try writeJournal(current)
        return current
    }

    func publish(_ draft: AudioDraft, title: String) throws -> AudioDraft {
        var current = try finish(draft)
        current.title = title
        // Persist user input before either file or database publication.
        try writeJournal(current)
        guard let asset = current.asset else { throw AudioCaptureError.invalidRecording }
        let destination = root.appendingPathComponent(asset.relativePath)
        if manager.fileExists(atPath: destination.path) {
            _ = try verifiedURL(asset)
        } else {
            let data = try readAudio(stagingURL(draft.id))
            guard digest(data) == asset.checksum else { throw AudioCaptureError.changedFile }
            try durableWrite(data, to: destination)
            _ = try verifiedURL(asset)
        }
        current.published = true
        try writeJournal(current)
        return current
    }

    func verifiedURL(_ asset: AudioAsset) throws -> URL {
        try prepare()
        try asset.validate()
        let url = root.appendingPathComponent(asset.relativePath)
        let data = try readAudio(url)
        guard Int64(data.count) == asset.byteCount, digest(data) == asset.checksum else { throw AudioCaptureError.changedFile }
        let file = try AVAudioFile(forReading: url)
        guard file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatMPEG4AAC,
              file.processingFormat.sampleRate == asset.sampleRate,
              Int(file.processingFormat.channelCount) == asset.channels,
              abs(Double(file.length) / asset.sampleRate - asset.duration) < 0.001 else {
            throw AudioCaptureError.changedFile
        }
        return url
    }

    func previewURL(_ draft: AudioDraft) throws -> URL {
        let ready = try finish(draft)
        guard let asset = ready.asset else { throw AudioCaptureError.invalidRecording }
        if ready.published { return try verifiedURL(asset) }
        return stagingURL(draft.id)
    }

    /// Caller must establish that the note/asset transaction is committed first.
    func acknowledge(_ draft: AudioDraft) throws {
        guard let asset = draft.asset else { throw AudioCaptureError.invalidRecording }
        _ = try verifiedURL(asset)
        let current = try readJournal(draft.id)
        guard current.asset == asset, current.noteID == draft.noteID else { throw AudioCaptureError.changedFile }
        // Never remove the saved original. Only its private recovery copies/journal.
        try removeIfPresent(stagingURL(draft.id))
        try removeIfPresent(journalURL(draft.id))
        try syncDirectory(root.appendingPathComponent("Staging"))
    }

    /// Called only after a DB check and explicit confirmation for an unsaved session.
    func discard(_ draft: AudioDraft) throws {
        let current = try readJournal(draft.id)
        guard current.noteID == draft.noteID else { throw AudioCaptureError.changedFile }
        if let asset = current.asset, manager.fileExists(atPath: root.appendingPathComponent(asset.relativePath).path) {
            let url = try verifiedURL(asset)
            try manager.removeItem(at: url)
            try syncDirectory(root.appendingPathComponent("Files"))
        }
        try removeIfPresent(stagingURL(draft.id))
        try removeIfPresent(journalURL(draft.id))
        try syncDirectory(root.appendingPathComponent("Staging"))
    }

    func recover() throws -> (drafts: [AudioDraft], issue: String?) {
        try prepare()
        var drafts: [AudioDraft] = []
        var issue: String?
        let files = try manager.contentsOfDirectory(at: root.appendingPathComponent("Staging"), includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "m4a" {
            if !manager.fileExists(atPath: file.deletingPathExtension().appendingPathExtension("json").path) {
                issue = "Some audio files have no readable recovery journal. They have been retained."
            }
        }
        for file in files where file.pathExtension == "json" {
            do {
                guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                      file.lastPathComponent == id.uuidString + ".json" else { throw AudioCaptureError.invalidRecording }
                var draft = try readJournal(id)
                // Salvage only files the native decoder can actually reopen. Never erase failures.
                if let ready = try? finish(draft) { draft = ready }
                drafts.append(draft)
            } catch {
                issue = "Some recording recovery files could not be read. They have been retained."
            }
        }
        return (drafts.sorted { $0.createdAt < $1.createdAt }, issue)
    }

    func hasUnreferencedFiles(knownIDs: Set<UUID>) throws -> Bool {
        try prepare()
        let files = try manager.contentsOfDirectory(at: root.appendingPathComponent("Files"), includingPropertiesForKeys: nil)
        return files.contains { file in
            guard !file.lastPathComponent.hasPrefix(".") else { return false }
            guard file.pathExtension == "m4a", let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { return true }
            return !knownIDs.contains(id)
        }
    }

    private func inspect(_ url: URL, draft: AudioDraft) throws -> AudioAsset {
        let data = try readAudio(url)
        try syncFile(url)
        let file = try AVAudioFile(forReading: url)
        let rate = file.processingFormat.sampleRate
        let duration = Double(file.length) / rate
        guard file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatMPEG4AAC else {
            throw AudioCaptureError.invalidRecording
        }
        let asset = AudioAsset(id: draft.id, noteID: draft.noteID, relativePath: "Files/\(draft.id.uuidString).m4a",
                               createdAt: draft.createdAt, duration: duration, codec: "aac", sampleRate: rate,
                               channels: Int(file.processingFormat.channelCount), byteCount: Int64(data.count), checksum: digest(data))
        try asset.validate()
        return asset
    }

    private func readAudio(_ url: URL) throws -> Data {
        do {
            let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
            guard values.isSymbolicLink != true, values.isRegularFile == true,
                  let size = values.fileSize, size > 0, Int64(size) <= Self.maximumBytes else { throw AudioCaptureError.invalidRecording }
            return try Data(contentsOf: url)
        } catch let error as AudioCaptureError { throw error }
        catch { throw AudioCaptureError.changedFile }
    }

    private func readJournal(_ id: UUID) throws -> AudioDraft {
        try prepare()
        let url = journalURL(id)
        let values = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
        guard values.isSymbolicLink != true, values.isRegularFile == true, (values.fileSize ?? .max) < 64 * 1024 else {
            throw AudioCaptureError.invalidRecording
        }
        let draft = try JSONDecoder().decode(AudioDraft.self, from: Data(contentsOf: url))
        guard draft.version == 1, draft.id == id, draft.title.utf8.count < 32 * 1024,
              draft.asset == nil || (draft.asset?.id == id && draft.asset?.noteID == draft.noteID) else {
            throw AudioCaptureError.invalidRecording
        }
        if let asset = draft.asset { try asset.validate() }
        return draft
    }

    private func writeJournal(_ draft: AudioDraft) throws {
        guard draft.title.utf8.count < 32 * 1024 else { throw AudioCaptureError.invalidRecording }
        try durableWrite(JSONEncoder().encode(draft), to: journalURL(draft.id))
    }

    private func prepare() throws {
        for directory in [root, root.appendingPathComponent("Staging"), root.appendingPathComponent("Files")] {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            let values = try directory.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
            guard values.isSymbolicLink != true, values.isDirectory == true else { throw AudioCaptureError.unavailable }
            try manager.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: directory.path)
        }
    }

    private func durableWrite(_ data: Data, to url: URL) throws {
        if let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]) {
            guard values.isSymbolicLink != true, values.isRegularFile == true else { throw AudioCaptureError.changedFile }
        }
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        try syncFile(url)
        try syncDirectory(url.deletingLastPathComponent())
    }

    private func syncFile(_ url: URL) throws {
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else { throw AudioCaptureError.unavailable }
        defer { Darwin.close(fd) }
        guard Darwin.fsync(fd) == 0 else { throw AudioCaptureError.unavailable }
    }

    private func syncDirectory(_ url: URL) throws { try syncFile(url) }
    private func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
    private func journalURL(_ id: UUID) -> URL { root.appendingPathComponent("Staging/\(id.uuidString).json") }
    private func stagingURL(_ id: UUID) -> URL { root.appendingPathComponent("Staging/\(id.uuidString).m4a") }
    private func removeIfPresent(_ url: URL) throws {
        if manager.fileExists(atPath: url.path) { try manager.removeItem(at: url) }
    }
}
