import XCTest
import UIKit

final class BackupControlsUITests: XCTestCase {
    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name; image.lifetime = .keepAlways; add(image)
    }
    @MainActor
    private func selectCurrentFolder(_ app: XCUIApplication) {
        let open = app.buttons["DOCPicker.actionButton"]
        guard open.waitForExistence(timeout: 45) else { XCTFail("Folder action unavailable: " + app.debugDescription); return }
        open.tap()
        if !open.waitForNonExistence(timeout: 5) {
            // A provider can finish changing directories after its navigation animation.
            // Retry the visible system action only if the picker is still on screen.
            open.tap()
            XCTAssertTrue(open.waitForNonExistence(timeout: 10), app.debugDescription)
        }
    }
    @MainActor
    private func dismissFolderPicker(_ app: XCUIApplication) {
        let bar = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10), app.debugDescription)
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.96))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(app.buttons["DOCPicker.actionButton"].waitForNonExistence(timeout: 10), app.debugDescription)
    }
    @MainActor
    func testFolderExportRestorePreviewRelaunchAndPickerCancel() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["newNoteButton"].waitForExistence(timeout: 15))
        app.buttons["newNoteButton"].tap()
        let title = app.textFields["noteTitleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("Weekend reference")
        let body = app.textViews["noteBodyEditor"]
        body.tap(); body.typeText("Take a quiet walk by the river.")
        app.buttons["saveNoteButton"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        app.buttons["pinNoteButton"].tap()
        app.buttons["editNoteAreasButton"].tap()
        let work = app.buttons["assignArea-initial-lavender"]
        XCTAssertTrue(work.waitForExistence(timeout: 5)); work.tap()
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(app.buttons["openBackups"].waitForExistence(timeout: 5))
        app.buttons["openBackups"].tap()
        XCTAssertTrue(app.buttons["exportBackupButton"].waitForExistence(timeout: 5))
        capture("Backup-01-Controls", app)
        app.buttons["exportBackupButton"].tap()
        XCTAssertTrue(app.buttons["DOCPicker.actionButton"].waitForExistence(timeout: 45), app.debugDescription)
        capture("Backup-02-System-folder-picker", app)
        selectCurrentFolder(app)
        let status = app.staticTexts["backupStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(status.label.contains("Backup saved"), app.debugDescription)
        capture("Backup-03-Export-saved", app)
        app.buttons["restoreBackupButton"].tap()
        let folder = app.cells.matching(NSPredicate(format: "label CONTAINS 'Jot-Backup-'")).firstMatch
        if folder.waitForExistence(timeout: 10) { folder.tap() }
        else {
            let item = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Jot-Backup-'")).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), app.debugDescription)
            item.tap()
        }
        selectCurrentFolder(app)
        let recovered = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'recoveredLibrary-'")).firstMatch
        for _ in 0..<3 {
            if recovered.exists && recovered.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(recovered.waitForExistence(timeout: 20), app.debugDescription)
        capture("Backup-04-Recovered-copy-ready", app)
        recovered.tap()
        XCTAssertTrue(app.staticTexts["recoveredNoteCount"].waitForExistence(timeout: 10))
        let recoveredNote = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'recoveredNote-'")).firstMatch
        XCTAssertTrue(recoveredNote.waitForExistence(timeout: 5))
        capture("Backup-05-Recovered-library", app)
        recoveredNote.tap()
        XCTAssertTrue(app.textViews["recoveredNoteContent"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textViews["recoveredNoteContent"].value as? String, "Take a quiet walk by the river.")
        XCTAssertFalse(app.buttons["pinNoteButton"].exists)
        XCTAssertTrue(app.staticTexts["Work"].exists)
        XCTAssertTrue(app.staticTexts["Pinned"].exists)
        capture("Backup-06-Read-only-note", app)
        app.terminate(); app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertTrue(row.label.contains("Weekend reference"))
        XCTAssertTrue((row.value as? String)?.contains("Pinned") == true)
        app.buttons["openBackups"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "lastSuccessfulBackup").firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<3 {
            if recovered.exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(recovered.waitForExistence(timeout: 5))
        app.swipeDown()
        app.buttons["exportBackupButton"].tap()
        dismissFolderPicker(app)
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("cancelled"))
        capture("Backup-07-Cancel-retains-history", app)
        app.buttons["restoreBackupButton"].tap()
        selectCurrentFolder(app) // The parent folder is not itself a completed snapshot.
        XCTAssertTrue(app.staticTexts["backupError"].waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "lastSuccessfulBackup").firstMatch.exists)
        capture("Backup-08-Wrong-folder-keeps-library", app)
    }
    @MainActor
    func testBackupControlsAtLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue]
        app.launch()
        XCTAssertTrue(app.buttons["openBackups"].waitForExistence(timeout: 15))
        app.buttons["openBackups"].tap()
        XCTAssertTrue(app.navigationBars["Backups"].waitForExistence(timeout: 5))
        capture("Backup-09-Large-text", app)
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped])
        let restore = app.buttons["restoreBackupButton"]
        for _ in 0..<4 {
            if restore.exists && restore.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(restore.isHittable)
        capture("Backup-10-Large-text-restore", app)
    }

    @MainActor
    func testFolderPickerSwipeDismissalReportsCancellation() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["openBackups"].waitForExistence(timeout: 15))
        app.buttons["openBackups"].tap()
        let export = app.buttons["exportBackupButton"]
        XCTAssertTrue(export.waitForExistence(timeout: 10))
        export.tap()
        XCTAssertTrue(app.buttons["DOCPicker.actionButton"].waitForExistence(timeout: 45))
        dismissFolderPicker(app)
        let status = app.staticTexts["backupStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(status.label.contains("cancelled"))
    }

}
