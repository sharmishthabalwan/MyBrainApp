import XCTest

/// Uses a synthetic folder inside Jot's own Documents. It proves the screen, bookmark save and
/// restore, listing, write/read-back and removal flow in the Simulator. It cannot prove iCloud
/// Drive or Obsidian behaviour; that needs the owner's real-device script.
final class ObsidianFolderCheckUITests: XCTestCase {
    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name; image.lifetime = .keepAlways; add(image)
    }
    @MainActor
    private func text(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    @MainActor
    private func reveal(_ element: XCUIElement, _ app: XCUIApplication, down: Bool = true) {
        for _ in 0..<5 {
            if element.exists && element.isHittable { return }
            if down { app.swipeUp() } else { app.swipeDown() }
        }
    }
    @MainActor
    private func openCheck(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["openBackups"].waitForExistence(timeout: 15))
        app.buttons["openBackups"].tap()
        let link = app.buttons["openObsidianFolderCheck"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        reveal(link, app)
        link.tap()
        XCTAssertTrue(app.navigationBars["Obsidian folder check"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testChooseCheckRemoveAndRelaunchRestoresAccess() {
        let app = XCUIApplication()
        let store = UUID().uuidString
        app.launchArguments = ["--ui-test-store", store, "--folder-check-fixture"]
        app.launch()
        openCheck(app)
        let firstStatus = text("folderCheckLaunchStatus", app)
        XCTAssertTrue(firstStatus.waitForExistence(timeout: 10))
        let settled = NSPredicate(format: "label == 'no folder saved'")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: settled, object: firstStatus)], timeout: 30), .completed, firstStatus.label)
        capture("FolderCheck-01-Before-choosing", app)

        app.buttons["folderCheckChoose"].tap()
        let open = app.buttons["DOCPicker.actionButton"]
        XCTAssertTrue(open.waitForExistence(timeout: 45), app.debugDescription)
        capture("FolderCheck-02-System-folder-picker", app)
        // Wait until the picker has loaded the synthetic folder; tapping Open while it still shows
        // "Loading" does nothing.
        // The picker may ignore the requested start folder and open at the last location,
        // so walk into Jot's synthetic fixture folder by name.
        let any = app.descendants(matching: .any)
        let loaded = any.matching(NSPredicate(format: "label BEGINSWITH 'Welcome' OR label BEGINSWITH 'Ideas'")).firstMatch
        let fixture = any.matching(NSPredicate(format: "label BEGINSWITH %@", "FolderCheckFixture-" + store.prefix(8))).firstMatch
        let jot = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'Jot'")).firstMatch
        for _ in 0..<8 where !loaded.exists {
            if fixture.waitForExistence(timeout: 10) { fixture.tap() }
            else if jot.exists { jot.tap() }
            _ = loaded.waitForExistence(timeout: 10)
        }
        XCTAssertTrue(loaded.waitForExistence(timeout: 30), app.debugDescription)
        capture("FolderCheck-02b-Fixture-folder-in-picker", app)
        for _ in 0..<4 where open.exists {
            open.tap()
            _ = open.waitForNonExistence(timeout: 10)
        }
        XCTAssertFalse(open.exists, "folder picker did not close")

        // Choosing the folder only lists it; nothing is written until Write test file is tapped.
        let count = text("folderCheckMarkdownCount", app)
        reveal(count, app)
        XCTAssertTrue(count.waitForExistence(timeout: 60), app.debugDescription)
        XCTAssertEqual(count.label, "Markdown files, 3")
        XCTAssertFalse(text("folderCheckWrite", app).exists, "no write without a tap")
        XCTAssertEqual(text("folderCheckNotDownloaded", app).label, "Not yet downloaded, 1")
        XCTAssertTrue(text("folderCheckAccess", app).label.hasPrefix("Access now, PASS"))
        capture("FolderCheck-03-First-check-list-only", app)

        let writeTest = app.buttons["folderCheckWriteTest"]
        reveal(writeTest, app, down: false)
        writeTest.tap()
        let write = text("folderCheckWrite", app)
        reveal(write, app)
        XCTAssertTrue(write.waitForExistence(timeout: 60), app.debugDescription)
        XCTAssertEqual(write.label, "Write test file, PASS")
        XCTAssertEqual(text("folderCheckReadBack", app).label, "Read back, PASS")
        capture("FolderCheck-03b-Write-test", app)

        let again = app.buttons["folderCheckAgain"]
        reveal(again, app, down: false)
        again.tap()
        let changes = text("folderCheckChanges", app)
        reveal(changes, app)
        XCTAssertTrue(changes.waitForExistence(timeout: 60))
        XCTAssertEqual(changes.label, "Since previous check, 0 modified, 0 added, 0 removed; 1 not compared (not downloaded from iCloud)")

        let summary = text("folderCheckSummary", app)
        reveal(summary, app)
        XCTAssertTrue(summary.label.contains("Write Jot-access-check.md: PASS"), summary.label)
        XCTAssertFalse(summary.label.contains("Welcome"), "summary must not contain note names")
        capture("FolderCheck-04-Summary", app)

        let remove = app.buttons["folderCheckRemoveTestFile"]
        reveal(remove, app, down: false)
        remove.tap()
        let removed = text("folderCheckRemoved", app)
        reveal(removed, app)
        XCTAssertTrue(removed.waitForExistence(timeout: 60))
        XCTAssertEqual(removed.label, "Remove test file, PASS")

        app.terminate(); app.launch()
        openCheck(app)
        let launch = text("folderCheckLaunchStatus", app)
        XCTAssertTrue(launch.waitForExistence(timeout: 30))
        XCTAssertTrue(launch.label.hasPrefix("PASS (bookmark restored"), launch.label)
        let recount = text("folderCheckMarkdownCount", app)
        reveal(recount, app)
        XCTAssertTrue(recount.waitForExistence(timeout: 60), "screen lists the saved folder on open")
        XCTAssertEqual(recount.label, "Markdown files, 3")
        XCTAssertFalse(text("folderCheckWrite", app).exists, "opening the screen never writes")
        capture("FolderCheck-05-After-relaunch", app)
    }
}
