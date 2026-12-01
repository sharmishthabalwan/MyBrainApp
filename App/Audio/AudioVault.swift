import AVFoundation
import CryptoKit
import Darwin
import Foundation

/// Private app files, serialized independently of Core Data. Journals bridge the file/DB commit.
actor AudioVault {
    static let maximumBytes: Int64 = 25 * 1024 * 1024
    let root: URL
    private let manager = FileManager.default
    /// Drafts started in this run and not yet saved or deleted. Recovery never touches them, even
    /// before the recorder has had a chance to register the draft as its own.
    private var capturing: Set<UUID> = []
    /// The parts each paused-playback file was built from, so it is rebuilt only when they change.
    private var previewParts: [UUID: [String]] = [:]
    #if DEBUG
    private var failNextEncode = false
    /// Test hook: the next Save encode fails as if the disk were full.
    func failNextEncodeForTesting() { failNextEncode = true }
    #endif

    init(root: URL) { self.root = root }

    func begin() throws -> AudioDraft {
        try prepare()
        let draft = AudioDraft(id: UUID(), noteID: UUID(), createdAt: .now, title: "", asset: nil, published: false)
        capturing.insert(draft.id)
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
        if current.asset == nil, !manager.fileExists(atPath: stagingURL(draft.id).path) {
            try assembleParts(draft.id)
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

    /// A new, empty file for the next stretch of recording between pauses. Parts are uncompressed
    /// Core Audio Format files: CAF leaves the audio data size open ("unknown") until the file is
    /// closed, so a part stays readable up to its last written audio even if iOS ends Jot while it
    /// is recording. AAC (.m4a) parts were unreadable until stopped. Save encodes AAC once.
    func nextPartURL(_ draft: AudioDraft) throws -> URL {
        let current = try readJournal(draft.id)
        guard current.noteID == draft.noteID, !current.published, current.asset == nil else { throw AudioCaptureError.changedFile }
        let folder = partsFolder(draft.id)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let values = try folder.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
        guard values.isSymbolicLink != true, values.isDirectory == true else { throw AudioCaptureError.unavailable }
        try manager.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: folder.path)
        // A new part makes the paused-playback file stale; it is a disposable copy, so it goes now.
        try removePreview(draft.id)
        let url = folder.appendingPathComponent(String(format: "part-%03d.caf", try partURLs(draft.id).count))
        guard !manager.fileExists(atPath: url.path) else { throw AudioCaptureError.changedFile }
        return url
    }

    /// Playback of everything recorded so far while paused. The parts are only read; the
    /// joined copy is a disposable derivative and the original parts are never changed.
    func pausedPreviewURL(_ draft: AudioDraft) throws -> URL {
        let current = try readJournal(draft.id)
        guard current.noteID == draft.noteID, !current.published else { throw AudioCaptureError.changedFile }
        let readable = try partURLs(draft.id).filter(Self.isReadable)
        guard !readable.isEmpty else { throw AudioCaptureError.invalidRecording }
        if readable.count == 1 { try removePreview(draft.id); return readable[0] }
        let preview = pausedPreviewFile(draft.id)
        let names = readable.map(\.lastPathComponent)
        if previewParts[draft.id] == names, manager.fileExists(atPath: preview.path) { return preview }
        try removePreview(draft.id)
        // Uncompressed, so preparing paused playback stays quick; it is not the saved original.
        let rate = try AVAudioFile(forReading: readable[0]).processingFormat.sampleRate
        do {
            try Self.join(readable, into: preview, settings: Self.partSettings(rate: rate))
        } catch {
            try? removePreview(draft.id)
            throw error
        }
        previewParts[draft.id] = names
        return preview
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
        capturing.remove(draft.id)
        try removeIfPresent(partsFolder(draft.id))
        try removeIfPresent(stagingURL(draft.id))
        try removeIfPresent(journalURL(draft.id))
        try syncDirectory(root.appendingPathComponent("Staging"))
    }

    /// Called only after a DB check and explicit confirmation for an unsaved session.
    func discard(_ draft: AudioDraft) throws {
        let current = try readJournal(draft.id)
        guard current.noteID == draft.noteID else { throw AudioCaptureError.changedFile }
        capturing.remove(draft.id)
        if let asset = current.asset, manager.fileExists(atPath: root.appendingPathComponent(asset.relativePath).path) {
            let url = try verifiedURL(asset)
            try manager.removeItem(at: url)
            try syncDirectory(root.appendingPathComponent("Files"))
        }
        try removeIfPresent(partsFolder(draft.id))
        try removeIfPresent(stagingURL(draft.id))
        try removeIfPresent(journalURL(draft.id))
        try syncDirectory(root.appendingPathComponent("Staging"))
    }

    /// `excluding` names a draft that is still being recorded; it is left untouched, as is any
    /// draft this vault started in this run. `issues` are combined, never overwritten.
    /// `keptParts` lists kept parts not yet reported; the caller marks them reported with
    /// `markKeptPartsReported` only once it has shown the message.
    /// `cutOff` names drafts that were still being recorded (or paused) when the app ended: their
    /// parts had never been through Save. A draft left by a failed Save, or by an earlier build
    /// without parts, is not in it.
    func recover(excluding excluded: Set<UUID> = []) throws -> (drafts: [AudioDraft], issue: String?, keptParts: [String], cutOff: Set<UUID>) {
        try prepare()
        let active = excluded.union(capturing)
        var drafts: [AudioDraft] = []
        var issues: [String] = []
        var cutOff: Set<UUID> = []
        func note(_ text: String) { if !issues.contains(text) { issues.append(text) } }
        let files = try manager.contentsOfDirectory(at: root.appendingPathComponent("Staging"), includingPropertiesForKeys: nil)
        for file in files where file.pathExtension == "m4a" {
            if !manager.fileExists(atPath: file.deletingPathExtension().appendingPathExtension("json").path) {
                note("Some audio files have no readable recovery journal. They have been retained.")
            }
        }
        for file in files where file.pathExtension == "json" {
            do {
                guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                      file.lastPathComponent == id.uuidString + ".json" else { throw AudioCaptureError.invalidRecording }
                if active.contains(id) { continue }
                var draft = try readJournal(id)
                if draft.asset == nil, manager.fileExists(atPath: partsFolder(id).path),
                   !manager.fileExists(atPath: stagingURL(id).path) { cutOff.insert(id) }
                // Salvage only files the native decoder can actually reopen. Never erase failures.
                if let ready = try? finish(draft) { draft = ready }
                drafts.append(draft)
            } catch {
                note("Some recording recovery files could not be read. They have been retained.")
            }
        }
        // Kept parts are returned on their own (not in `issue`), so a caller shows them once.
        let kept = (try? unreportedKeptParts(noteID: nil)) ?? []
        return (drafts.sorted { $0.createdAt < $1.createdAt }, issues.isEmpty ? nil : issues.joined(separator: " "), kept, cutOff)
    }

    /// Parts set aside because they could not be read, filed under the note they belong to
    /// (`Kept/<note id>/`), plus any left in `Staging/Unreadable` by earlier test builds. They are
    /// never deleted. Returns those not yet reported (for one note, or all when `noteID` is nil).
    /// Parts that opened but held no audio ("empty-") are kept and never reported as lost audio.
    func unreportedKeptParts(noteID: UUID?) throws -> [String] {
        let kept = root.appendingPathComponent("Kept", isDirectory: true)
        let reported = reportedKeptParts()
        var all: [String] = []
        if manager.fileExists(atPath: kept.path) {
            let folders = noteID.map { [$0.uuidString] } ?? ((try? manager.contentsOfDirectory(atPath: kept.path)) ?? [])
            for folder in folders where UUID(uuidString: folder) != nil {
                let names = (try? manager.contentsOfDirectory(atPath: kept.appendingPathComponent(folder).path)) ?? []
                all += names.filter { !$0.hasPrefix(".") && !$0.hasPrefix("empty-") }.map { folder + "/" + $0 }
            }
        }
        if noteID == nil {
            let legacy = (try? manager.contentsOfDirectory(atPath: root.appendingPathComponent("Staging/Unreadable").path)) ?? []
            all += legacy.filter { !$0.hasPrefix(".") }.map { "Staging/Unreadable/" + $0 }
        }
        return all.filter { !reported.contains($0) }.sorted()
    }

    /// Records parts as reported, after the message about them has been shown.
    func markKeptPartsReported(_ names: [String]) throws {
        guard !names.isEmpty else { return }
        let kept = root.appendingPathComponent("Kept", isDirectory: true)
        try manager.createDirectory(at: kept, withIntermediateDirectories: true)
        let reported = reportedKeptParts().union(names)
        try durableWrite(JSONEncoder().encode(reported.sorted()), to: kept.appendingPathComponent("reported.json"))
    }

    private func reportedKeptParts() -> Set<String> {
        let ledger = root.appendingPathComponent("Kept/reported.json")
        return Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: ledger))) ?? [])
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

    private func pausedPreviewFile(_ id: UUID) -> URL { partsFolder(id).appendingPathComponent("preview.caf") }

    private func removePreview(_ id: UUID) throws {
        previewParts[id] = nil
        try removeIfPresent(pausedPreviewFile(id))
    }

    private func partsFolder(_ id: UUID) -> URL { root.appendingPathComponent("Staging/\(id.uuidString)-parts", isDirectory: true) }

    private func partURLs(_ id: UUID) throws -> [URL] {
        let folder = partsFolder(id)
        guard manager.fileExists(atPath: folder.path) else { return [] }
        // .m4a parts come from builds before parts were recorded as CAF.
        return try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("part-") && ["caf", "m4a"].contains($0.pathExtension) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Joins the recorded parts into the single staging file that becomes the saved original: AAC,
    /// encoded once from the uncompressed parts. A part that cannot be opened is moved to
    /// `Kept/<note id>/` and kept, never deleted; an opened part with no audio is moved there too.
    private func assembleParts(_ id: UUID) throws {
        let noteID = try readJournal(id).noteID
        let parts = try partURLs(id)
        let readable = parts.filter(Self.isReadable)
        guard !readable.isEmpty else { throw AudioCaptureError.invalidRecording }
        let aside = parts.filter { !readable.contains($0) }
        if !aside.isEmpty {
            let kept = root.appendingPathComponent("Kept/\(noteID.uuidString)", isDirectory: true)
            try manager.createDirectory(at: kept, withIntermediateDirectories: true)
            for part in aside {
                let destination = kept.appendingPathComponent("\(id.uuidString)-\(part.lastPathComponent)")
                if Self.opensEmpty(part) {
                    // Opens fine but holds no audio (ended the instant it started): kept as "empty-",
                    // and not reported as lost audio.
                    try manager.moveItem(at: part, to: kept.appendingPathComponent("empty-" + destination.lastPathComponent))
                } else {
                    try manager.moveItem(at: part, to: destination)
                }
            }
            try syncDirectory(kept)
        }
        // Free the paused-playback copy before encoding, so a full disk fails with it already gone.
        try removePreview(id)
        let joined = partsFolder(id).appendingPathComponent("joined.m4a")
        try removeIfPresent(joined)
        do {
            #if DEBUG
            if failNextEncode { failNextEncode = false; throw AudioCaptureError.unavailable }
            #endif
            if readable.count == 1, readable[0].pathExtension == "m4a" {
                // A single part from an earlier build is already AAC: keep its exact bytes.
                try manager.copyItem(at: readable[0], to: joined)
            } else {
                let rate = try AVAudioFile(forReading: readable[0]).processingFormat.sampleRate
                try Self.join(readable, into: joined, settings: Self.savedSettings(rate: rate))
            }
        } catch {
            // Only the partial joined copy is removed; every recorded part stays for a retry.
            try? removeIfPresent(joined)
            throw error
        }
        try syncFile(joined)
        try manager.moveItem(at: joined, to: stagingURL(id))
        try syncDirectory(root.appendingPathComponent("Staging"))
    }

    /// 64 kbps mono AAC at normal rates; lower rates (e.g. a 16 kHz headset) need a lower bit rate.
    nonisolated static func encoderBitRate(for sampleRate: Double) -> Int {
        sampleRate >= 32000 ? 64000 : 24000
    }

    /// Recording parts: 16-bit mono linear PCM in a CAF file.
    nonisolated static func partSettings(rate: Double) -> [String: Any] {
        [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
         AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
         AVLinearPCMIsNonInterleaved: false]
    }

    /// The saved original: mono AAC.
    nonisolated static func savedSettings(rate: Double) -> [String: Any] {
        [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1,
         AVEncoderBitRateKey: encoderBitRate(for: rate)]
    }

    nonisolated static func isReadable(_ url: URL) -> Bool {
        guard let file = try? AVAudioFile(forReading: url) else { return false }
        return file.length > 0
    }

    nonisolated static func opensEmpty(_ url: URL) -> Bool {
        (try? AVAudioFile(forReading: url))?.length == 0
    }

    /// Decodes each part and writes them, in order, into one file at the first part's sample rate
    /// with `settings`. Parts recorded at another rate (for example after switching to a Bluetooth
    /// headset) are converted.
    nonisolated static func join(_ parts: [URL], into destination: URL, settings: [String: Any]) throws {
        let output = try AVAudioFile(forWriting: destination, settings: settings)
        let target = output.processingFormat
        let chunk: AVAudioFrameCount = 8192
        for part in parts {
            try autoreleasepool {
                let input = try AVAudioFile(forReading: part)
                let source = input.processingFormat
                if source == target {
                    while input.framePosition < input.length {
                        guard let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: chunk) else { throw AudioCaptureError.invalidRecording }
                        try input.read(into: buffer, frameCount: chunk)
                        if buffer.frameLength == 0 { break }
                        try output.write(from: buffer)
                    }
                    return
                }
                guard let converter = AVAudioConverter(from: source, to: target) else { throw AudioCaptureError.invalidRecording }
                var finished = false
                var readError: Error?
                while true {
                    let capacity = AVAudioFrameCount(Double(chunk) * target.sampleRate / source.sampleRate) + 1024
                    guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { throw AudioCaptureError.invalidRecording }
                    var conversionError: NSError?
                    let status = converter.convert(to: out, error: &conversionError) { _, state in
                        if finished || input.framePosition >= input.length {
                            finished = true; state.pointee = .endOfStream; return nil
                        }
                        guard let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: chunk) else {
                            finished = true; state.pointee = .endOfStream; return nil
                        }
                        do { try input.read(into: buffer, frameCount: chunk) }
                        catch { readError = error; finished = true; state.pointee = .endOfStream; return nil }
                        state.pointee = .haveData
                        return buffer
                    }
                    if let conversionError { throw conversionError }
                    if let readError { throw readError }
                    if out.frameLength > 0 { try output.write(from: out) }
                    if status == .endOfStream || status == .error { break }
                }
            }
        }
        output.close()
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
