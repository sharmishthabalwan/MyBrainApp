import Darwin
import Foundation

// Obsidian folder check: an on-device diagnostic, not sync.
// It lists Markdown files by metadata only, and writes, reads and removes exactly one file,
// `Jot-access-check.md`, which it recognises by a marker on its first line. It never changes
// any other file in the chosen folder.
//
// Apple guidance followed (UIKit "Providing access to directories"):
// - start accessing the picker's security-scoped URL before creating the bookmark;
// - on iOS create the bookmark with `.minimalBookmark` (`.withSecurityScope` is macOS only);
// - resolve it later with `URL(resolvingBookmarkData:...)`, start accessing again, and handle stale data;
// - use NSFileCoordinator for every read and write inside the folder.

/// Short, privacy-safe error text: NSError domain and code only, never a message that could carry a path.
func folderCheckCode(_ error: Error) -> String {
    if let failure = error as? FolderCheckFailure { return failure.code }
    let ns = error as NSError
    return "\(ns.domain) \(ns.code)"
}

enum FolderCheckFailure: Error, Equatable {
    case noFolder
    case foreignTestFile
    case testFileNotDownloaded
    case unexpectedItem
    case readBackMismatch
    case coordinationDidNotRun
    var code: String {
        switch self {
        case .noFolder: return "no folder chosen"
        case .foreignTestFile: return "existing Jot-access-check.md was not written by Jot, left untouched"
        case .testFileNotDownloaded: return "Jot-access-check.md is not downloaded from iCloud, so Jot cannot confirm it wrote it; left untouched"
        case .unexpectedItem: return "Jot-access-check.md is not a plain file, left untouched"
        case .readBackMismatch: return "read-back text differs from what was written"
        case .coordinationDidNotRun: return "file coordination did not run"
        }
    }
}

// MARK: - Bookmark store

enum BookmarkResolution: Equatable {
    case none
    case resolved(URL, stale: Bool)
    case failed(code: String)
}

/// Keeps one folder bookmark in UserDefaults, per library scope so UI tests stay isolated.
struct FolderBookmarkStore {
    let defaults: UserDefaults
    let key: String

    init(scope: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        key = "obsidian-folder-check.bookmark.v1." + scope
    }

    var hasBookmark: Bool { defaults.data(forKey: key) != nil }

    /// The caller must already hold the URL's security scope.
    func save(_ url: URL) throws {
        let data = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(data, forKey: key)
    }

    func resolve() -> BookmarkResolution {
        guard let data = defaults.data(forKey: key) else { return .none }
        do {
            var stale = false
            let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
            return .resolved(url, stale: stale)
        } catch {
            return .failed(code: folderCheckCode(error))
        }
    }

    func clear() { defaults.removeObject(forKey: key) }
}

/// Runs `body` while holding the URL's security scope. `granted` is false for URLs that need no
/// scope (for example a folder inside Jot's own container in the Simulator); access is then
/// judged by whether the file operations themselves succeed.
func withFolderAccess<T>(_ url: URL, _ body: (_ granted: Bool) throws -> T) rethrows -> T {
    let granted = url.startAccessingSecurityScopedResource()
    defer { if granted { url.stopAccessingSecurityScopedResource() } }
    return try body(granted)
}

// MARK: - Folder probe

struct FolderListing: Equatable {
    struct Recent: Equatable { var path: String; var modified: Date }
    /// Relative path of every Markdown file found -> modification date (nil when only an iCloud placeholder exists).
    var files: [String: Date?] = [:]
    var notDownloaded = 0
    var truncated = false
    var markdownCount: Int { files.count }
    var newest: Date? { files.values.compactMap { $0 }.max() }
    func recent(_ limit: Int = 5) -> [Recent] {
        files.compactMap { path, date in date.map { Recent(path: path, modified: $0) } }
            .sorted { $0.modified != $1.modified ? $0.modified > $1.modified : $0.path < $1.path }
            .prefix(limit).map { $0 }
    }
}

struct FolderChanges: Equatable {
    var modified = 0, added = 0, removed = 0
    /// Present in both checks but not downloaded in at least one, so there is no modified time to compare.
    var notCompared = 0
    init(previous: FolderListing, current: FolderListing) {
        for (path, date) in current.files {
            guard let before = previous.files[path] else { added += 1; continue }
            if let before, let date { if before != date { modified += 1 } } else { notCompared += 1 }
        }
        removed = previous.files.keys.filter { current.files[$0] == nil }.count
    }
}

extension FolderChanges {
    var text: String {
        var line = "\(modified) modified, \(added) added, \(removed) removed"
        if notCompared > 0 { line += "; \(notCompared) not compared (not downloaded from iCloud)" }
        return line
    }
}

struct TestFileResult: Equatable {
    var wrote = false
    var readBackMatches = false
    var writtenAt: Date?
    var error: String?
}

enum FolderProbe {
    static let testFileName = "Jot-access-check.md"
    static let marker = "<!-- jot-access-check v1 -->"
    static let entryLimit = 100_000

    static func testFileText(at date: Date, id: UUID = UUID()) -> String {
        let stamp = ISO8601DateFormatter.string(from: date, timeZone: .current, formatOptions: [.withInternetDateTime])
        return """
        \(marker)
        # Jot access check

        Jot wrote this file at \(stamp) to check that it can write to this folder.
        It is safe to delete. Jot's "Remove test file" button deletes only this file.

        Check ID: \(id.uuidString)

        """
    }

    /// Metadata-only listing: does not trigger iCloud downloads of note contents.
    static func list(_ folder: URL) throws -> FolderListing {
        var listing = FolderListing()
        var failure: Error?
        try coordinate(reading: folder, options: .immediatelyAvailableMetadataOnly) { root in
            let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .contentModificationDateKey,
                                          .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]
            guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants],
                                                              errorHandler: { _, error in failure = failure ?? error; return true })
            else { throw CocoaError(.fileReadUnknown) }
            let base = root.standardizedFileURL.resolvingSymlinksInPath().pathComponents.count
            var seen = 0
            for case let url as URL in walker {
                seen += 1
                if seen > entryLimit { listing.truncated = true; break }
                let name = url.lastPathComponent
                let values = try? url.resourceValues(forKeys: Set(keys))
                if values?.isDirectory == true {
                    if name.hasPrefix(".") { walker.skipDescendants() } // .obsidian, .trash and other hidden folders
                    continue
                }
                let parts = url.standardizedFileURL.resolvingSymlinksInPath().pathComponents.dropFirst(base)
                let folderPath = parts.dropLast().joined(separator: "/")
                func relative(_ file: String) -> String { folderPath.isEmpty ? file : folderPath + "/" + file }
                if name.hasPrefix("."), name.hasSuffix(".icloud") {
                    // Not-yet-downloaded iCloud item: ".Note.md.icloud" stands for "Note.md".
                    let real = String(name.dropFirst().dropLast(".icloud".count))
                    if real.lowercased().hasSuffix(".md"), real != testFileName || !folderPath.isEmpty {
                        let path = relative(real)
                        if listing.files[path] == nil { listing.files[path] = .some(nil); listing.notDownloaded += 1 }
                    }
                    continue
                }
                guard !name.hasPrefix("."), name.lowercased().hasSuffix(".md"), values?.isRegularFile == true else { continue }
                if folderPath.isEmpty, name == testFileName { continue }
                listing.files[relative(name)] = .some(values?.contentModificationDate)
                if values?.isUbiquitousItem == true, let status = values?.ubiquitousItemDownloadingStatus, status != .current {
                    listing.notDownloaded += 1
                }
            }
        }
        if listing.files.isEmpty, let failure { throw failure }
        return listing
    }

    /// Writes Jot-access-check.md (replacing only an earlier copy written by Jot), then reads it back.
    static func writeAndReadBack(_ folder: URL, now: Date = Date()) -> TestFileResult {
        var result = TestFileResult()
        let file = folder.appendingPathComponent(testFileName, isDirectory: false)
        let text = testFileText(at: now)
        let bytes = Data(text.utf8)
        do {
            try coordinate(writing: file, options: .forReplacing) { target in
                try requireOwnedOrMissing(target)
                try bytes.write(to: target, options: .atomic)
            }
            result.wrote = true
            result.writtenAt = now
            var read = Data()
            try coordinate(reading: file, options: []) { target in read = try Data(contentsOf: target) }
            guard read == bytes else { throw FolderCheckFailure.readBackMismatch }
            result.readBackMatches = true
        } catch {
            result.error = folderCheckCode(error)
        }
        return result
    }

    /// Deletes Jot-access-check.md only if Jot wrote it. Returns false when there was nothing to remove.
    @discardableResult
    static func removeTestFile(_ folder: URL) throws -> Bool {
        let file = folder.appendingPathComponent(testFileName, isDirectory: false)
        var removed = false
        try coordinate(writing: file, options: .forDeleting) { target in
            guard try requireOwnedOrMissing(target) else { return }
            try FileManager.default.removeItem(at: target)
            removed = true
        }
        return removed
    }

    /// True when the file exists and carries Jot's marker; false when missing; throws otherwise.
    @discardableResult
    static func requireOwnedOrMissing(_ url: URL) throws -> Bool {
        // An undownloaded iCloud item with this name may be the owner's own file. Its marker
        // cannot be checked without downloading it, so treat it as not Jot's.
        let placeholder = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud")
        var info = stat()
        if lstat(placeholder.path, &info) == 0 { throw FolderCheckFailure.testFileNotDownloaded }
        let values: URLResourceValues
        do { values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
                                                       .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile { return false }
        catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(ENOENT) { return false }
        guard values.isRegularFile == true, values.isSymbolicLink != true, (values.fileSize ?? 0) <= 64 * 1024 else {
            throw FolderCheckFailure.unexpectedItem
        }
        if values.isUbiquitousItem == true, let status = values.ubiquitousItemDownloadingStatus, status != .current {
            throw FolderCheckFailure.testFileNotDownloaded // dataless item
        }
        let head = try Data(contentsOf: url).prefix(marker.utf8.count)
        guard head == Data(marker.utf8) else { throw FolderCheckFailure.foreignTestFile }
        return true
    }

    private static func coordinate(reading url: URL, options: NSFileCoordinator.ReadingOptions, _ body: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: options, error: &coordinationError) { target in
            result = Result { try body(target) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FolderCheckFailure.coordinationDidNotRun }
        try result.get()
    }

    private static func coordinate(writing url: URL, options: NSFileCoordinator.WritingOptions, _ body: (URL) throws -> Void) throws {
        var coordinationError: NSError?
        var result: Result<Void, Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: options, error: &coordinationError) { target in
            result = Result { try body(target) }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw FolderCheckFailure.coordinationDidNotRun }
        try result.get()
    }
}

// MARK: - Access check (launch and on demand)

enum FolderAccessOutcome: Equatable {
    case notChosen
    case restored(stale: Bool, refreshed: Bool, scopeGranted: Bool)
    case resolveFailed(code: String)
    case accessFailed(code: String)
    var passed: Bool { if case .restored = self { return true }; return false }
}

enum FolderAccessCheck {
    /// Resolves the saved bookmark, opens the folder and lists its top level by metadata.
    /// A stale bookmark is re-saved while access is held, as Apple recommends.
    static func run(_ store: FolderBookmarkStore) -> (FolderAccessOutcome, URL?) {
        switch store.resolve() {
        case .none: return (.notChosen, nil)
        case .failed(let code): return (.resolveFailed(code: code), nil)
        case .resolved(let url, let stale):
            do {
                let (granted, refreshed) = try withFolderAccess(url) { granted -> (Bool, Bool) in
                    var coordinationError: NSError?
                    var result: Result<Void, Error>?
                    NSFileCoordinator().coordinate(readingItemAt: url, options: .immediatelyAvailableMetadataOnly, error: &coordinationError) { target in
                        result = Result { _ = try FileManager.default.contentsOfDirectory(at: target, includingPropertiesForKeys: nil) }
                    }
                    if let coordinationError { throw coordinationError }
                    try (result ?? .failure(FolderCheckFailure.coordinationDidNotRun)).get()
                    var refreshed = false
                    if stale { refreshed = (try? store.save(url)) != nil }
                    return (granted, refreshed)
                }
                return (.restored(stale: stale, refreshed: refreshed, scopeGranted: granted), url)
            } catch {
                return (.accessFailed(code: folderCheckCode(error)), url)
            }
        }
    }
}

/// The first bookmark restore since Jot started. It runs when the check screen is first opened,
/// never at app launch, so Jot does not touch the folder unless the owner opens the screen.
@MainActor
final class ObsidianFolderLaunchCheck: ObservableObject {
    static let shared = ObsidianFolderLaunchCheck()
    @Published private(set) var outcome: FolderAccessOutcome?
    @Published private(set) var checkedAt: Date?
    private var started = false

    func runOnce(scope: String) async {
        guard !started else { return }
        started = true
        let store = FolderBookmarkStore(scope: scope)
        guard store.hasBookmark else { outcome = .notChosen; checkedAt = Date(); return }
        let result = await Task.detached(priority: .utility) { FolderAccessCheck.run(store).0 }.value
        outcome = result
        checkedAt = Date()
    }
}

// MARK: - Plain-text summary

struct FolderCheckReport: Equatable {
    var checkedAt: Date
    var folderChosen: Bool
    var access: FolderAccessOutcome
    var listing: FolderListing?
    var listError: String?
    var testFile: TestFileResult?
    var changes: FolderChanges?
    var testFileRemoved: Bool?
}

enum FolderCheckSummary {
    /// Counts and pass/fail lines only. No note contents and no file or folder names other than the test file.
    static func text(report: FolderCheckReport?, launch: FolderAccessOutcome?, launchAt: Date?,
                     appVersion: String, system: String, timeZone: TimeZone = .current) -> String {
        func stamp(_ date: Date?) -> String {
            guard let date else { return "none" }
            return ISO8601DateFormatter.string(from: date, timeZone: timeZone, formatOptions: [.withInternetDateTime])
        }
        func pass(_ ok: Bool) -> String { ok ? "PASS" : "FAIL" }
        var lines = ["Jot Obsidian folder check (test)", "Jot \(appVersion), \(system)"]
        lines.append("First access since Jot opened: " + describe(launch) + (launchAt.map { " at " + stamp($0) } ?? ""))
        guard let report else {
            lines.append("Folder check: not run yet")
            return lines.joined(separator: "\n")
        }
        lines.append("Checked at: " + stamp(report.checkedAt))
        lines.append("Folder chosen: " + (report.folderChosen ? "yes" : "no"))
        lines.append("Access now: " + describe(report.access))
        if let listing = report.listing {
            lines.append("List Markdown files: PASS" + (listing.truncated ? " (stopped at \(FolderProbe.entryLimit) items)" : ""))
            lines.append("Markdown files: \(listing.markdownCount)")
            lines.append("Not yet downloaded from iCloud: \(listing.notDownloaded)")
            lines.append("Newest note modified: " + stamp(listing.newest))
        } else if let error = report.listError {
            lines.append("List Markdown files: FAIL (\(error))")
        }
        if let changes = report.changes {
            lines.append("Since previous check: " + changes.text)
        }
        if report.testFile == nil, report.testFileRemoved == nil {
            lines.append("Write test: not run (tap Write test file)")
        }
        if let test = report.testFile {
            lines.append("Write \(FolderProbe.testFileName): " + pass(test.wrote) + (test.wrote ? test.writtenAt.map { " at " + stamp($0) } ?? "" : test.error.map { " (\($0))" } ?? ""))
            if test.wrote {
                lines.append("Read back test file: " + pass(test.readBackMatches) + (test.readBackMatches ? "" : test.error.map { " (\($0))" } ?? ""))
            }
        }
        if let removed = report.testFileRemoved {
            lines.append("Remove test file: " + (removed ? "PASS" : "nothing to remove"))
        }
        return lines.joined(separator: "\n")
    }

    static func describe(_ outcome: FolderAccessOutcome?) -> String {
        switch outcome {
        case nil: return "not checked"
        case .notChosen?: return "no folder saved"
        case .restored(let stale, let refreshed, let granted)?:
            var text = "PASS (bookmark restored"
            if stale { text += refreshed ? ", was stale and was refreshed" : ", was stale and could not be refreshed" }
            if !granted { text += ", no security scope needed" }
            return text + ")"
        case .resolveFailed(let code)?: return "FAIL (bookmark could not be resolved: \(code))"
        case .accessFailed(let code)?: return "FAIL (folder could not be opened: \(code))"
        }
    }
}
