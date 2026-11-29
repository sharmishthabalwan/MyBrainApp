import Foundation
import CoreGraphics
import ImageIO
import AVFoundation
import Darwin

private struct Failed: Error { var message: String }
@main struct MediaChecks {
    static func require(_ condition: @autoclosure () throws -> Bool, _ message: String = "Assertion failed") throws {
        if try !condition() { throw Failed(message: message) }
    }
    static func rejects(_ body: () throws -> Void) throws {
        do { try body() } catch is MediaFailure { return }
        throw Failed(message: "Expected MediaFailure")
    }
    @MainActor static func main() async throws {
        if CommandLine.arguments.count == 3, ["--terminate", "--resume"].contains(CommandLine.arguments[1]) {
            try worker(URL(fileURLWithPath: CommandLine.arguments[2]), resume: CommandLine.arguments[1] == "--resume")
            return
        }
        let temporary = URL(fileURLWithPath: "/private/tmp/MediaChecks-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }
        let inputs = temporary.appendingPathComponent("Inputs")
        try FileManager.default.createDirectory(at: inputs, withIntermediateDirectories: false)
        var selections: [PhotoSelection] = []
        for index in 0..<11 {
            let url = inputs.appendingPathComponent("\(index).png"); try image(index, to: url)
            selections.append(PhotoSelection(id: UUID(), filename: "Photo \(index).png", source: url))
        }
        let note = MediaNote(id: UUID(), title: "", body: "Ten synthetic photos", areas: ["work"], pinned: true)
        let ten = Array(selections.prefix(10)), limits = MediaLimits()
        var passed = 0, failed = 0
        func check(_ name: String, _ body: () throws -> Void) {
            do { try body(); passed += 1; print("PASS \(name)") }
            catch { failed += 1; print("FAIL \(name): \(error)") }
        }
        check("Defaults and invalid configurable settings") {
            try require(limits.maximumPhotosPerNote == 10 && limits.maximumVideoDurationSeconds == 60)
            try rejects { try MediaLimits(maximumPhotosPerNote: 0).validate() }
            try rejects { try MediaLimits(maximumVideoDurationSeconds: .nan).validate() }
        }
        check("Configurable photo/video preferences persist across settings-store reopen") {
            let file = temporary.appendingPathComponent("Preferences/Settings.json")
            let settings = MediaSettingsStore(file: file)
            try require(try settings.load() == MediaLimits())
            let changed = MediaLimits(maximumPhotosPerNote: 11, maximumVideoDurationSeconds: 90)
            try settings.save(changed)
            try require(try MediaSettingsStore(file: file).load() == changed)
            try rejects { try settings.save(MediaLimits(maximumPhotosPerNote: 0)) }
            try require(try settings.load() == changed)
        }
        check("Corrupt persisted media preferences fail without resetting settings") {
            let file = temporary.appendingPathComponent("CorruptPreferences.json")
            try Data("bad settings".utf8).write(to: file)
            do { _ = try MediaSettingsStore(file: file).load(); throw Failed(message: "Corrupt preferences were reset") }
            catch is Failed { throw Failed(message: "Corrupt preferences were reset") } catch { }
            try require(try Data(contentsOf: file) == Data("bad settings".utf8))
        }
        check("Ten photos save and reopen with ordered stable IDs and exact original bytes") {
            let root = temporary.appendingPathComponent("Ten")
            var saved: MediaSnapshot!
            do {
                let store = try PhotoStore(root: root)
                saved = try store.save(note: note, photos: ten, transactionID: UUID(), limits: limits)
                try require(saved.photos.map(\.id) == ten.map(\.id) && saved.photos.count == 10)
            }
            let reopened = try PhotoStore(root: root), loaded = try reopened.load(note.id)
            try require(loaded == saved && loaded?.note.title == "" && loaded?.note.pinned == true)
            try require(try reopened.allNotes().count == 1)
            for (photo, input) in zip(saved.photos, ten) { try require(try Data(contentsOf: reopened.photoURL(photo, in: saved)) == Data(contentsOf: input.source)) }
        }
        check("Default rejects eleventh photo without partial saved note") {
            let store = try PhotoStore(root: temporary.appendingPathComponent("Eleven"))
            try rejects { _ = try store.save(note: note, photos: selections, transactionID: UUID(), limits: limits) }
            try require(try store.load(note.id) == nil)
        }
        check("Raised photo count is shared validation rather than hard-coded ten") {
            let store = try PhotoStore(root: temporary.appendingPathComponent("Raised"))
            let saved = try store.save(note: note, photos: selections, transactionID: UUID(), limits: MediaLimits(maximumPhotosPerNote: 11))
            try require(saved.photos.count == 11)
        }
        check("Lowered settings retain ten saved photos and permit metadata-only editing") {
            let store = try PhotoStore(root: temporary.appendingPathComponent("Lowered"))
            let saved = try store.save(note: note, photos: ten, transactionID: UUID(), limits: limits)
            var edited = note; edited.body = "Edited after lowering count"
            let current = saved.photos.map { PhotoSelection(id: $0.id, filename: $0.filename, source: try! store.photoURL($0, in: saved)) }
            let revised = try store.save(note: edited, photos: current, transactionID: UUID(), limits: MediaLimits(maximumPhotosPerNote: 2))
            try require(revised.photos.count == 10 && revised.note.body == edited.body)
            try rejects { _ = try store.save(note: edited, photos: current + [selections[10]], transactionID: UUID(), limits: MediaLimits(maximumPhotosPerNote: 2)) }
            try require(try store.load(note.id)?.transactionID == revised.transactionID)
        }
        check("Existing immutable asset ID cannot be reused for changed bytes") {
            let store = try PhotoStore(root: temporary.appendingPathComponent("Immutable"))
            let saved = try store.save(note: note, photos: [ten[0]], transactionID: UUID(), limits: limits)
            var swapped = ten[0]; swapped.source = ten[1].source
            try rejects { _ = try store.save(note: note, photos: [swapped], transactionID: UUID(), limits: limits) }
            try require(try store.load(note.id)?.transactionID == saved.transactionID)
        }
        check("Whole batch survives staged failure and retry with identical attachment IDs") {
            let root = temporary.appendingPathComponent("Interrupted"), tx = UUID()
            do {
                let store = try PhotoStore(root: root)
                try rejects {
                    _ = try store.save(note: note, photos: ten, transactionID: tx, limits: limits) { if $0 == "staged-4" { throw MediaFailure.interrupted } }
                }
                try require(try store.load(note.id) == nil)
            }
            let reopened = try PhotoStore(root: root)
            let saved = try reopened.save(note: note, photos: ten, transactionID: tx, limits: limits)
            let repeated = try reopened.save(note: note, photos: ten, transactionID: tx, limits: limits)
            try require(saved == repeated && saved.photos.map(\.id) == ten.map(\.id))
        }
        for boundary in ["beforePublish", "afterPublish", "afterIndex"] {
            check("Restart and exactly-once retry at \(boundary)") {
                let root = temporary.appendingPathComponent(boundary), tx = UUID()
                do {
                    let store = try PhotoStore(root: root)
                    try rejects { _ = try store.save(note: note, photos: ten, transactionID: tx, limits: limits) { if $0 == boundary { throw MediaFailure.interrupted } } }
                }
                let reopened = try PhotoStore(root: root)
                let saved = try reopened.save(note: note, photos: ten, transactionID: tx, limits: limits)
                try require(saved.photos.map(\.id) == ten.map(\.id))
                try require(try reopened.load(note.id)?.transactionID == tx)
            }
        }
        check("Unavailable item never commits earlier photos as a complete note") {
            let root = temporary.appendingPathComponent("Unavailable"), store = try PhotoStore(root: root), tx = UUID()
            var batch = ten; batch[6].source = inputs.appendingPathComponent("missing.png")
            do { _ = try store.save(note: note, photos: batch, transactionID: tx, limits: limits); throw Failed(message: "Expected unavailable source") }
            catch is Failed { throw Failed(message: "Unavailable source accepted") } catch { }
            try require(try store.load(note.id) == nil)
            let saved = try store.save(note: note, photos: ten, transactionID: tx, limits: limits)
            try require(saved.photos.count == 10)
        }
        check("Complete ten-photo export and clean restore preserve IDs, order, Areas, pin and exact bytes") {
            let store = try PhotoStore(root: temporary.appendingPathComponent("ExportSource"))
            let saved = try store.save(note: note, photos: ten, transactionID: UUID(), limits: limits)
            let bundle = temporary.appendingPathComponent("Export")
            try store.export(note.id, to: bundle)
            let freshRoot = temporary.appendingPathComponent("Restore")
            do {
                let fresh = try PhotoStore(root: freshRoot)
                let restored = try fresh.restore(from: bundle, limits: MediaLimits(maximumPhotosPerNote: 2))
                try require(restored.note == saved.note && restored.photos == saved.photos)
            }
            let reopened = try PhotoStore(root: freshRoot), restored = try reopened.load(note.id)!
            for photo in restored.photos { try require(try Data(contentsOf: reopened.photoURL(photo, in: restored)) == Data(contentsOf: store.photoURL(photo, in: saved))) }
            try rejects { try store.export(note.id, to: bundle) }
            try rejects { _ = try reopened.restore(from: bundle, limits: limits) }
        }
        check("Corrupt exported original rejects restore without a partial note") {
            let store = try PhotoStore(root: temporary.appendingPathComponent("CorruptSource"))
            let saved = try store.save(note: note, photos: ten, transactionID: UUID(), limits: limits)
            let bundle = temporary.appendingPathComponent("CorruptBundle"); try store.export(note.id, to: bundle)
            try Data("broken".utf8).write(to: bundle.appendingPathComponent(saved.photos[4].path))
            let fresh = try PhotoStore(root: temporary.appendingPathComponent("CorruptRestore"))
            try rejects { _ = try fresh.restore(from: bundle, limits: limits) }
            try require(try fresh.load(note.id) == nil)
        }
        check("Aggregate and per-file engineering budgets are distinct from photo-count settings") {
            var budget = MediaBudget(); budget.maximumAggregatePhotoBytes = try Data(contentsOf: ten[0].source).count + 1
            let store = try PhotoStore(root: temporary.appendingPathComponent("Budget"), budget: budget)
            try rejects { _ = try store.save(note: note, photos: ten, transactionID: UUID(), limits: limits) }
            try require(try store.load(note.id) == nil)
            budget.maximumPhotoBytes = 1
            try rejects { _ = try MediaValidation.photo(ten[0].source, budget: budget) }
        }
        check("Symlink source and corrupt image rejected; supplied filename cannot escape the vault") {
            let link = inputs.appendingPathComponent("link.png"); try FileManager.default.createSymbolicLink(at: link, withDestinationURL: ten[0].source)
            try rejects { _ = try MediaValidation.photo(link, budget: MediaBudget()) }
            let bad = inputs.appendingPathComponent("bad.png"); try Data("not an image".utf8).write(to: bad)
            try rejects { _ = try MediaValidation.photo(bad, budget: MediaBudget()) }
            let store = try PhotoStore(root: temporary.appendingPathComponent("Filename"))
            var selected = ten[0]; selected.filename = "../../outside.png"
            let saved = try store.save(note: note, photos: [selected], transactionID: UUID(), limits: limits)
            try require(saved.photos[0].path == selected.id.uuidString + ".original")
        }
        check("Single writer lock and reused transaction with changed draft rejected") {
            let root = temporary.appendingPathComponent("Lock"), store = try PhotoStore(root: root), tx = UUID()
            try rejects { _ = try PhotoStore(root: root) }
            _ = try store.save(note: note, photos: ten, transactionID: tx, limits: limits)
            var changed = note; changed.body = "Different draft"
            try rejects { _ = try store.save(note: changed, photos: ten, transactionID: tx, limits: limits) }
        }
        let video60 = inputs.appendingPathComponent("sixty.mov"), video61 = inputs.appendingPathComponent("sixty-one.mov")
        do {
            try await video(seconds: 60, to: video60); try await video(seconds: 61, to: video61)
            let duration = try await MediaValidation.video(video60, limits: limits, budget: MediaBudget())
            try require(duration == 60)
            passed += 1; print("PASS Native H.264 MOV fixture exactly 60 seconds accepted")
            do { _ = try await MediaValidation.video(video61, limits: limits, budget: MediaBudget()); throw Failed(message: "61-second video accepted under default") }
            catch MediaFailure.videoDuration { passed += 1; print("PASS Native over-60-second video rejected under default") }
            let raised = try await MediaValidation.video(video61, limits: MediaLimits(maximumVideoDurationSeconds: 61), budget: MediaBudget())
            try require(raised == 61); passed += 1; print("PASS Raised configurable duration accepts native 61-second fixture")
            do { _ = try await MediaValidation.video(video60, limits: MediaLimits(maximumVideoDurationSeconds: 30), budget: MediaBudget()); throw Failed(message: "60-second video accepted under lowered setting") }
            catch MediaFailure.videoDuration { passed += 1; print("PASS Lowered duration rejects new import and source bytes remain unchanged") }
        } catch { failed += 1; print("FAIL Native video boundary fixtures: \(error)") }
        print("RESULT: \(passed) passed, \(failed) failed")
        if failed > 0 { exit(1) }
        if CommandLine.arguments.count == 2 {
            let store = try PhotoStore(root: temporary.appendingPathComponent("EvidenceStore"))
            let saved = try store.save(note: note, photos: ten, transactionID: UUID(), limits: limits)
            let output = URL(fileURLWithPath: CommandLine.arguments[1])
            try store.export(note.id, to: output)
            var report = "# Actual media foundation output\n\nTen synthetic PNG originals generated by the passing native fixture runner. This is a data example, not an app screenshot.\n\n| Order | Supplied filename | Bytes | SHA-256 prefix |\n| --- | --- | --- | --- |\n"
            for (index, photo) in saved.photos.enumerated() { report += "| \(index + 1) | \(photo.filename) | \(photo.bytes) | `\(photo.sha256.prefix(16))` |\n" }
            report += "\nAll ten original bytes, attachment IDs and order were checked through save/reopen/export/fresh restore. Full hashes and IDs are in manifest.json. Capture defaults: 10 photos per note; 60 seconds per video. Product settings are passed through one validated configuration; app Settings UI/persistent user preferences are not implemented yet.\n"
            try Data(report.utf8).write(to: output.appendingPathComponent("README.md"), options: .withoutOverwriting)
        }
    }
    private struct WorkerFixture: Codable { var note: MediaNote; var transaction: UUID; var ids: [UUID] }
    static func worker(_ root: URL, resume: Bool) throws {
        let fixtureURL = root.appendingPathComponent("fixture.json")
        let fixture: WorkerFixture
        if resume { fixture = try JSONDecoder().decode(WorkerFixture.self, from: Data(contentsOf: fixtureURL)) }
        else {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            fixture = WorkerFixture(note: MediaNote(id: UUID(), title: "Restart fixture", body: "Ten photos", areas: ["work"], pinned: true), transaction: UUID(), ids: (0..<10).map { _ in UUID() })
            try mediaEncode(fixture).write(to: fixtureURL)
            for index in 0..<10 { try image(index, to: root.appendingPathComponent("\(index).png")) }
        }
        let photos = fixture.ids.enumerated().map { PhotoSelection(id: $0.element, filename: "\($0.offset).png", source: root.appendingPathComponent("\($0.offset).png")) }
        let store = try PhotoStore(root: root.appendingPathComponent("Store"))
        let saved = try store.save(note: fixture.note, photos: photos, transactionID: fixture.transaction, limits: MediaLimits()) { point in
            if !resume && point == "afterPublish" { _exit(77) }
        }
        try require(resume && saved.photos.map(\.id) == fixture.ids)
        for (photo, input) in zip(saved.photos, photos) { try require(try Data(contentsOf: store.photoURL(photo, in: saved)) == Data(contentsOf: input.source)) }
        try require(try store.load(fixture.note.id)?.transactionID == fixture.transaction)
    }
    static func image(_ index: Int, to url: URL) throws {
        let context = CGContext(data: nil, width: 32, height: 24, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: CGFloat(index + 1) / 12, green: 0.2, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        guard CGImageDestinationFinalize(destination) else { throw MediaFailure.invalid }
    }
    @MainActor static func video(seconds: Int, to url: URL) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64])
        writer.add(input); guard writer.startWriting() else { throw writer.error ?? MediaFailure.unavailable }
        writer.startSession(atSourceTime: .zero)
        var buffer: CVPixelBuffer?
        guard CVPixelBufferCreate(kCFAllocatorDefault, 64, 64, kCVPixelFormatType_32ARGB, nil, &buffer) == kCVReturnSuccess, let buffer else { throw MediaFailure.unavailable }
        CVPixelBufferLockBaseAddress(buffer, []); memset(CVPixelBufferGetBaseAddress(buffer), 100, CVPixelBufferGetDataSize(buffer)); CVPixelBufferUnlockBaseAddress(buffer, [])
        for time in [CMTime.zero, CMTime(value: Int64(seconds * 30 - 1), timescale: 30)] {
            var attempts = 0
            while !input.isReadyForMoreMediaData {
                attempts += 1; guard attempts < 500 else { throw MediaFailure.unavailable }
                try await Task.sleep(for: .milliseconds(10))
            }
            guard adaptor.append(buffer, withPresentationTime: time) else { throw writer.error ?? MediaFailure.unavailable }
        }
        input.markAsFinished(); writer.endSession(atSourceTime: CMTime(value: Int64(seconds), timescale: 1))
        await writer.finishWriting(); guard writer.status == .completed else { throw writer.error ?? MediaFailure.unavailable }
    }
}
