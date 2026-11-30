import XCTest
@testable import MyBrainApp

final class ObsidianFolderCheckTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("FolderCheck-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        suite = "FolderCheckTests-" + UUID().uuidString
        defaults = UserDefaults(suiteName: suite)
    }
    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: suite)
    }

    private func write(_ path: String, _ text: String, modified: Date? = nil) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        if let modified { try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path) }
    }
    private func snapshot() throws -> [String: Data] {
        var result: [String: Data] = [:]
        let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])!
        for case let url as URL in walker where (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true {
            result[url.lastPathComponent + "@" + url.deletingLastPathComponent().lastPathComponent] = try Data(contentsOf: url)
        }
        return result
    }
    private func sampleVault() throws {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<7 { try write("Notes/Note \(i).md", "Synthetic \(i)\n", modified: base.addingTimeInterval(Double(i) * 60)) }
        try write("Top.md", "Top\n", modified: base.addingTimeInterval(-60))
        try write("Notes/.Cloud only.md.icloud", "placeholder")
        try write("Notes/.Picture.png.icloud", "placeholder")
        try write("Image.png", "png")
        try write(".obsidian/hidden.md", "settings")
        try write(".trash/Deleted.md", "deleted")
    }

    // MARK: Bookmark store

    func testBookmarkRoundTripAndClear() throws {
        let store = FolderBookmarkStore(scope: "test", defaults: defaults)
        XCTAssertEqual(store.resolve(), .none)
        XCTAssertFalse(store.hasBookmark)
        try withFolderAccess(root) { _ in try store.save(root) }
        XCTAssertTrue(store.hasBookmark)
        guard case .resolved(let url, let stale) = store.resolve() else { return XCTFail("bookmark did not resolve") }
        XCTAssertFalse(stale)
        XCTAssertEqual(url.standardizedFileURL.resolvingSymlinksInPath().path, root.standardizedFileURL.resolvingSymlinksInPath().path)
        store.clear()
        XCTAssertEqual(store.resolve(), .none)
    }

    func testBookmarkSurvivesNewStoreInstanceAndIsScoped() throws {
        try withFolderAccess(root) { _ in try FolderBookmarkStore(scope: "a", defaults: defaults).save(root) }
        XCTAssertTrue(FolderBookmarkStore(scope: "a", defaults: defaults).hasBookmark, "a fresh store (as after relaunch) reads the saved bookmark")
        XCTAssertFalse(FolderBookmarkStore(scope: "b", defaults: defaults).hasBookmark)
        let (outcome, url) = FolderAccessCheck.run(FolderBookmarkStore(scope: "a", defaults: defaults))
        XCTAssertTrue(outcome.passed, "\(outcome)")
        XCTAssertNotNil(url)
    }

    func testCorruptBookmarkFailsPlainly() {
        let store = FolderBookmarkStore(scope: "bad", defaults: defaults)
        defaults.set(Data("not a bookmark".utf8), forKey: store.key)
        guard case .failed = store.resolve() else { return XCTFail("corrupt data should fail") }
        guard case .resolveFailed = FolderAccessCheck.run(store).0 else { return XCTFail("should report resolve failure") }
    }

    func testMovedAwayFolderReportsAccessFailure() throws {
        let store = FolderBookmarkStore(scope: "gone", defaults: defaults)
        let folder = root.appendingPathComponent("Vault", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try store.save(folder)
        try FileManager.default.removeItem(at: folder)
        XCTAssertFalse(FolderAccessCheck.run(store).0.passed)
    }

    // MARK: Probe

    func testListingCountsMarkdownSkipsHiddenAndCountsPlaceholders() throws {
        try sampleVault()
        let listing = try FolderProbe.list(root)
        XCTAssertEqual(listing.markdownCount, 9, "7 notes + Top + one placeholder; hidden folders and non-Markdown skipped")
        XCTAssertEqual(listing.notDownloaded, 1)
        XCTAssertTrue(listing.files.keys.contains("Notes/Cloud only.md"))
        XCTAssertFalse(listing.files.keys.contains { $0.hasPrefix(".") })
        let recent = listing.recent()
        XCTAssertEqual(recent.map(\.path), ["Notes/Note 6.md", "Notes/Note 5.md", "Notes/Note 4.md", "Notes/Note 3.md", "Notes/Note 2.md"])
        XCTAssertEqual(listing.newest, Date(timeIntervalSince1970: 1_800_000_000 + 360))
    }

    func testWriteReadBackTouchesOnlyTestFileAndIsExcludedFromCounts() throws {
        try sampleVault()
        let before = try snapshot()
        let result = FolderProbe.writeAndReadBack(root, now: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertTrue(result.wrote); XCTAssertTrue(result.readBackMatches); XCTAssertNil(result.error)
        var after = try snapshot()
        let test = try XCTUnwrap(after.removeValue(forKey: FolderProbe.testFileName + "@" + root.lastPathComponent))
        XCTAssertTrue(String(decoding: test, as: UTF8.self).hasPrefix(FolderProbe.marker))
        XCTAssertEqual(after, before, "no other file changed")
        XCTAssertEqual(try FolderProbe.list(root).markdownCount, 9)
        // A second check replaces Jot's own earlier test file.
        XCTAssertTrue(FolderProbe.writeAndReadBack(root).readBackMatches)
        XCTAssertTrue(try FolderProbe.removeTestFile(root))
        XCTAssertEqual(try snapshot(), before)
        XCTAssertFalse(try FolderProbe.removeTestFile(root), "nothing left to remove")
    }

    func testForeignFileWithTestNameIsNeverOverwrittenOrDeleted() throws {
        try write(FolderProbe.testFileName, "The owner's own note with this name.\n")
        let original = try Data(contentsOf: root.appendingPathComponent(FolderProbe.testFileName))
        let result = FolderProbe.writeAndReadBack(root)
        XCTAssertFalse(result.wrote)
        XCTAssertEqual(result.error, FolderCheckFailure.foreignTestFile.code)
        XCTAssertThrowsError(try FolderProbe.removeTestFile(root))
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent(FolderProbe.testFileName)), original)
    }

    func testChangeDetectionAfterMacEdit() throws {
        try sampleVault()
        let first = try FolderProbe.list(root)
        try write("Notes/Note 1.md", "Edited on the Mac\n", modified: Date(timeIntervalSince1970: 1_900_000_000))
        try write("New.md", "Added\n")
        try FileManager.default.removeItem(at: root.appendingPathComponent("Top.md"))
        let second = try FolderProbe.list(root)
        XCTAssertEqual(FolderChanges(previous: first, current: second), {
            var c = FolderChanges(previous: first, current: first); c.modified = 1; c.added = 1; c.removed = 1; return c
        }())
        XCTAssertEqual(second.recent(1).first?.path, "Notes/Note 1.md")
    }

    func testUndownloadedFileWithTestNameIsTreatedAsForeign() throws {
        // The owner's own Jot-access-check.md, evicted from this iPhone: only the iCloud placeholder exists.
        try write("." + FolderProbe.testFileName + ".icloud", "placeholder")
        let before = try snapshot()
        let result = FolderProbe.writeAndReadBack(root)
        XCTAssertFalse(result.wrote)
        XCTAssertEqual(result.error, FolderCheckFailure.testFileNotDownloaded.code)
        XCTAssertThrowsError(try FolderProbe.removeTestFile(root)) { error in
            XCTAssertEqual(error as? FolderCheckFailure, .testFileNotDownloaded)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent(FolderProbe.testFileName).path))
        XCTAssertEqual(try snapshot(), before, "nothing written, nothing removed")
    }

    func testPlaceholderNotesAreReportedAsNotCompared() throws {
        try sampleVault()
        let first = try FolderProbe.list(root)
        // Mac edit while this note was evicted: it becomes downloaded with a new time.
        try FileManager.default.removeItem(at: root.appendingPathComponent("Notes/.Cloud only.md.icloud"))
        try write("Notes/Cloud only.md", "Edited on the Mac\n", modified: Date(timeIntervalSince1970: 1_900_000_000))
        let second = try FolderProbe.list(root)
        let changes = FolderChanges(previous: first, current: second)
        XCTAssertEqual(changes.modified, 0)
        XCTAssertEqual(changes.notCompared, 1)
        XCTAssertEqual(changes.text, "0 modified, 0 added, 0 removed; 1 not compared (not downloaded from iCloud)")
        XCTAssertEqual(FolderChanges(previous: second, current: second).text, "0 modified, 0 added, 0 removed")
    }

    // MARK: Summary

    func testSummaryHasCountsAndPassFailLinesButNoFileNames() throws {
        try sampleVault()
        let listing = try FolderProbe.list(root)
        let test = FolderProbe.writeAndReadBack(root)
        var changes = FolderChanges(previous: listing, current: listing); changes.modified = 2
        let report = FolderCheckReport(checkedAt: Date(timeIntervalSince1970: 1_800_000_000), folderChosen: true,
                                       access: .restored(stale: false, refreshed: false, scopeGranted: true),
                                       listing: listing, testFile: test, changes: changes)
        let text = FolderCheckSummary.text(report: report, launch: .restored(stale: true, refreshed: true, scopeGranted: true),
                                           launchAt: Date(timeIntervalSince1970: 1_799_999_000),
                                           appVersion: "1.0 (1)", system: "iOS 27.2", timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertTrue(text.contains("First access since Jot opened: PASS (bookmark restored, was stale and was refreshed) at 2027-01-15T07:43:20Z"), text)
        XCTAssertTrue(text.contains("Access now: PASS (bookmark restored)"), text)
        XCTAssertTrue(text.contains("Markdown files: 9"), text)
        XCTAssertTrue(text.contains("Not yet downloaded from iCloud: 1"), text)
        XCTAssertTrue(text.contains("Since previous check: 2 modified, 0 added, 0 removed"), text)
        XCTAssertTrue(text.contains("Write Jot-access-check.md: PASS"), text)
        XCTAssertTrue(text.contains("Read back test file: PASS"), text)
        for name in ["Note", "Top", "Cloud only", "Notes", root.lastPathComponent, "Synthetic"] {
            XCTAssertFalse(text.contains(name), "summary leaked \(name): \(text)")
        }
    }

    func testSummaryReportsFailuresAndNotRun() {
        let notRun = FolderCheckSummary.text(report: nil, launch: .notChosen, launchAt: nil, appVersion: "1", system: "iOS")
        XCTAssertTrue(notRun.contains("First access since Jot opened: no folder saved"))
        XCTAssertTrue(notRun.contains("Folder check: not run yet"))
        let failed = FolderCheckReport(checkedAt: Date(), folderChosen: true, access: .accessFailed(code: "NSCocoaErrorDomain 257"),
                                       listError: nil, testFile: TestFileResult(wrote: false, error: "NSCocoaErrorDomain 513"))
        let text = FolderCheckSummary.text(report: failed, launch: .resolveFailed(code: "NSCocoaErrorDomain 259"), launchAt: nil, appVersion: "1", system: "iOS")
        XCTAssertTrue(text.contains("First access since Jot opened: FAIL (bookmark could not be resolved: NSCocoaErrorDomain 259)"), text)
        XCTAssertTrue(text.contains("Access now: FAIL (folder could not be opened: NSCocoaErrorDomain 257)"), text)
        XCTAssertTrue(text.contains("Write Jot-access-check.md: FAIL (NSCocoaErrorDomain 513)"), text)
        XCTAssertFalse(text.contains("Read back"))
        let listOnly = FolderCheckReport(checkedAt: Date(), folderChosen: true, access: .restored(stale: false, refreshed: false, scopeGranted: true),
                                         listing: FolderListing())
        XCTAssertTrue(FolderCheckSummary.text(report: listOnly, launch: nil, launchAt: nil, appVersion: "1", system: "iOS")
            .contains("Write test: not run (tap Write test file)"))
    }
}
