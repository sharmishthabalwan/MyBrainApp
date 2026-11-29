import XCTest
import UIKit

final class ScreenReviewTests: XCTestCase {
    @MainActor
    func testBrowseThreeTabsAndReturnToCapture() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        let tabs = app.tabBars.firstMatch
        XCTAssertTrue(tabs.buttons["All"].waitForExistence(timeout: 15))
        for name in ["Areas", "Insights", "All"] {
            let button = tabs.buttons[name]
            button.tap()
            XCTAssertTrue(button.isSelected, app.debugDescription)
            capture("Browse-\(name)")
        }
        app.buttons["newNoteButton"].tap()
        XCTAssertTrue(app.textViews["noteBodyEditor"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testHomeFilterAndPersistentSort() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        for body in ["Read https://example.com/article", "A plain text note"] {
            let compose = app.buttons["newNoteButton"]
            XCTAssertTrue(compose.waitForExistence(timeout: 15))
            compose.tap()
            let field = app.textViews["noteBodyEditor"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.typeText(body)
            app.buttons["saveNoteButton"].tap()
            XCTAssertTrue(field.waitForNonExistence(timeout: 10))
        }
        capture("Browse-All-with-notes")
        app.buttons["homeFilter"].tap()
        app.buttons["Contains a link"].tap()
        app.buttons["Oldest first"].tap()
        app.buttons["Show 1 note"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'"))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("example.com"))
        XCTAssertEqual(app.buttons["homeSort"].label, "Oldest first")
        app.terminate()
        app.launch()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(app.buttons["homeSort"].label.contains("Oldest first"))
    }

    @MainActor
    func testTextCapturePasteEditAndRestart() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15))
        capture("01-Empty-library")
        app.buttons["newNoteButton"].tap()
        let save = app.buttons["saveNoteButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        let title = app.textFields["noteTitleField"]
        title.tap()
        title.typeText("Offline text check")
        XCTAssertFalse(save.isEnabled)
        let body = app.textViews["noteBodyEditor"]
        body.tap()
        let pastedText = "  A thought from the clipboard.\nSecond line: café.\nhttps://example.com/A%20B?x=1&y=%2F#KeepCase  "
        let previousClipboard = UIPasteboard.general.items
        defer { UIPasteboard.general.items = previousClipboard }
        UIPasteboard.general.string = pastedText
        body.press(forDuration: 1.2)
        let pasteMenuItem = app.menuItems["Paste"]
        if pasteMenuItem.waitForExistence(timeout: 3) { pasteMenuItem.tap() }
        else { app.buttons["Paste"].tap() }
        XCTAssertEqual(body.value as? String, pastedText)
        capture("02-Editor")
        // The system paste-privacy banner temporarily covers the navigation bar.
        // It has no element in the app's AX tree; allow its brief display to finish.
        Thread.sleep(forTimeInterval: 3)
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 10), "Committed save should dismiss the editor")
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))
        capture("03-Saved-library")
        noteButton(in: app, title: "Offline text check").tap()
        let content = app.descendants(matching: .any).matching(identifier: "noteContent").firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, pastedText)
        capture("04-Saved-note")

        let editor = app.textViews["noteContent"]
        editor.tap()
        editor.typeText(" A saved addition.")
        let editedText = try XCTUnwrap(editor.value as? String)
        let editingTitle = app.textFields["noteTitleField"]
        editingTitle.tap()
        editingTitle.typeText(" revised")
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 15))
        noteButton(in: app, title: "Offline text check").tap()
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, editedText)
        XCTAssertTrue(app.textFields["noteTitleField"].exists)
        capture("05-After-restart")
    }

    @MainActor
    func testSaveAndStartupFailureAllowRetryWithoutLosingText() throws {
        let app = XCUIApplication()
        let storeID = UUID().uuidString
        app.launchArguments = ["--ui-test-store", storeID, "--fail-first-save"]
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15))
        app.buttons["newNoteButton"].tap()
        let title = app.textFields["noteTitleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Retry keeps my thought")
        let editor = app.textViews["noteBodyEditor"]
        editor.tap()
        let text = "Keep this draft after an unsuccessful save."
        editor.typeText(text)
        app.buttons["saveNoteButton"].tap()
        XCTAssertTrue(app.staticTexts["saveErrorMessage"].waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, text)
        capture("06-Save-error-keeps-draft")
        app.buttons["retrySaveButton"].tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))
        XCTAssertEqual(noteButtons(in: app, title: "Retry keeps my thought").count, 1)

        app.terminate()
        app.launchArguments = ["--ui-test-store", storeID, "--fail-first-load"]
        app.launch()
        let retry = app.buttons["retryLoadButton"]
        XCTAssertTrue(retry.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["newNoteButton"].isEnabled)
        capture("07-Library-error")
        retry.tap()
        let note = noteButton(in: app, title: "Retry keeps my thought")
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        let content = app.descendants(matching: .any).matching(identifier: "noteContent").firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, text)
    }

    @MainActor
    func testNewNoteAcceptsTypingImmediatelyWithOptionalTitle() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15))
        app.buttons["newNoteButton"].tap()
        let body = app.textViews["noteBodyEditor"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Your thought"].exists)
        XCTAssertTrue(app.staticTexts["pasteSupportHint"].exists)
        // No tap on a text field: the new note must already own keyboard focus.
        let text = "Typed immediately. https://example.com/Keep%20This?x=1&y=2#Case"
        app.typeText(text)
        XCTAssertEqual(body.value as? String, text)
        capture("08-New-note-focused-body")
        app.buttons["saveNoteButton"].tap()
        let note = noteButton(in: app, title: text)
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        note.tap()
        let content = app.descendants(matching: .any).matching(identifier: "noteContent").firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, text)
        let title = app.textFields["noteTitleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("An optional title")
        XCTAssertEqual(content.value as? String, text)
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        let renamed = noteButton(in: app, title: "An optional title")
        XCTAssertTrue(renamed.waitForExistence(timeout: 15))
        renamed.tap()
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, text)
    }

    @MainActor
    private func noteButtons(in app: XCUIApplication, title: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title))
    }

    @MainActor
    private func noteButton(in app: XCUIApplication, title: String) -> XCUIElement {
        noteButtons(in: app, title: title).firstMatch
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIApplication().screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

final class ShareSheetTests: XCTestCase {
    @MainActor
    func testCombinedCaptureWithMainAppTerminatedAndRelaunch() throws {
        let target = try prepareTarget()
        let text = "  Shared café\nKeep both lines.  "
        let url = "https://example.com/A%20B?x=1&y=%2F#Case"
        let host = try presentShare(text: text, url: url)
        let title = host.textFields["shareTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), host.debugDescription)
        title.tap()
        title.typeText("A shared capture")
        let attachment = XCTAttachment(screenshot: host.screenshot())
        attachment.name = "09-Share-review"
        attachment.lifetime = .keepAlways
        add(attachment)
        host.buttons["shareSave"].tap()
        XCTAssertTrue(host.buttons["shareFixtureButton"].waitForExistence(timeout: 10), host.debugDescription)
        target.launch()
        let row = target.buttons.matching(NSPredicate(format: "label CONTAINS %@", "A shared capture")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), target.debugDescription)
        row.tap()
        let content = target.descendants(matching: .any).matching(identifier: "noteContent").firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, text + "\n\n" + url)
        XCTAssertFalse(target.staticTexts["Source links"].exists)
        target.terminate()
        target.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertEqual(target.buttons.matching(NSPredicate(format: "label CONTAINS %@", "A shared capture")).count, 1)
        host.terminate()
    }

    @MainActor
    func testTextShareCancellationLeavesLibraryEmpty() throws {
        let target = try prepareTarget()
        let host = try presentShare(text: "Cancel this capture", url: nil)
        XCTAssertTrue(host.buttons["shareCancel"].waitForExistence(timeout: 10), host.debugDescription)
        host.buttons["shareCancel"].tap()
        host.terminate()
        target.launch()
        XCTAssertTrue(target.buttons["firstNoteButton"].waitForExistence(timeout: 10), target.debugDescription)
        target.terminate()
        let retryHost = try presentShare(text: "Keep this text-only capture", url: nil)
        XCTAssertTrue(retryHost.buttons["shareSave"].waitForExistence(timeout: 10), retryHost.debugDescription)
        retryHost.buttons["shareSave"].tap()
        XCTAssertTrue(retryHost.buttons["shareFixtureButton"].waitForExistence(timeout: 10))
        target.launch()
        let row = target.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Keep this text-only capture")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), target.debugDescription)
        row.tap()
        XCTAssertEqual(target.descendants(matching: .any).matching(identifier: "noteContent").firstMatch.value as? String, "Keep this text-only capture")
        retryHost.terminate()
    }

    @MainActor
    func testURLOnlyShareSavesWithoutOpeningMainApp() throws {
        let target = try prepareTarget()
        let url = "https://example.com/Offline%20Capture?Keep=Case#Original"
        let host = try presentShare(text: nil, url: url)
        XCTAssertTrue(host.buttons["shareSave"].waitForExistence(timeout: 10), host.debugDescription)
        host.buttons["shareSave"].tap()
        XCTAssertTrue(host.buttons["shareFixtureButton"].waitForExistence(timeout: 10))
        target.launch()
        let row = target.buttons.matching(NSPredicate(format: "label CONTAINS %@", url)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), target.debugDescription)
        row.tap()
        let content = target.descendants(matching: .any).matching(identifier: "noteContent").firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, url)
        host.terminate()
    }

    @MainActor
    func testImportFailureDoesNotBlockLocalSavingAndCanRetry() throws {
        let target = try prepareTarget(extraArguments: ["--fail-first-save"])
        let host = try presentShare(text: "Queued through a failed import", url: nil)
        XCTAssertTrue(host.buttons["shareSave"].waitForExistence(timeout: 10))
        host.buttons["shareSave"].tap()
        XCTAssertTrue(host.buttons["shareFixtureButton"].waitForExistence(timeout: 10))
        target.launch()
        XCTAssertTrue(target.staticTexts["shareImportError"].waitForExistence(timeout: 10), target.debugDescription)
        XCTAssertTrue(target.buttons["newNoteButton"].isEnabled)
        target.buttons["newNoteButton"].tap()
        let editor = target.textViews["noteBodyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        target.typeText("Local capture still works.")
        target.buttons["saveNoteButton"].tap()
        XCTAssertTrue(target.buttons["retryShareImport"].waitForExistence(timeout: 5))
        target.buttons["retryShareImport"].tap()
        let queued = target.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Queued through a failed import")).firstMatch
        XCTAssertTrue(queued.waitForExistence(timeout: 10), target.debugDescription)
        XCTAssertFalse(target.staticTexts["shareImportError"].exists)
        XCTAssertTrue(target.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Local capture still works.")).firstMatch.exists)
        host.terminate()
    }

    @MainActor
    func testSafariURLShareWithMainAppTerminated() throws {
        let target = try prepareTarget()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.terminate() // Start without a restored Page Menu or address-editing overlay.
        safari.launch()
        // Safari may temporarily replace the URL text with "Translation Available".
        // Its capsule container remains stable while that status changes.
        let capsule = safari.otherElements.matching(NSPredicate(format:
            "identifier BEGINSWITH 'CapsuleNavigationBar?'")).firstMatch
        if capsule.waitForExistence(timeout: 5) {
            capsule.tap()
        } else {
            let address = safari.descendants(matching: .any).matching(NSPredicate(format:
                "identifier == 'TabBarItemTitle' OR identifier == 'URL' OR label == 'Address and Search'")).firstMatch
            XCTAssertTrue(address.waitForExistence(timeout: 10), safari.debugDescription)
            address.tap()
        }
        let field = safari.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), safari.debugDescription)
        field.tap()
        let url = "https://example.com/MyBrainShare/Keep%20Case?x=1&y=2#Source"
        if let existing = field.value as? String, !existing.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }
        field.typeText(url)
        XCTAssertEqual(field.value as? String, url)
        field.typeText("\n")
        let share = safari.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Share' OR identifier == 'ShareButton'")).firstMatch
        if !share.exists {
            let menu = safari.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'MoreMenuButton'")).firstMatch
            XCTAssertTrue(menu.waitForExistence(timeout: 5), safari.debugDescription)
            menu.tap()
        }
        // On this Safari build the first Page Menu interaction can activate Reader.
        // Its selected Reader control opens the observed menu containing Share.
        if !share.waitForExistence(timeout: 3) {
            let readerMenu = safari.buttons.matching(NSPredicate(format:
                "identifier BEGINSWITH 'MoreMenuButton?selectedIndicator=reader'")).firstMatch
            if readerMenu.exists { readerMenu.tap() }
        }
        XCTAssertTrue(share.waitForExistence(timeout: 10), safari.debugDescription)
        share.tap()
        let activity = safari.descendants(matching: .any).matching(identifier: "Jot").firstMatch
        if !activity.waitForExistence(timeout: 3), safari.buttons["More"].exists { safari.buttons["More"].tap() }
        XCTAssertTrue(activity.waitForExistence(timeout: 10), safari.debugDescription)
        activity.tap()
        // Safari's remote extension can cold-start slowly in this Simulator.
        // Still require the actual review screen before attempting Save.
        XCTAssertTrue(safari.buttons["shareSave"].waitForExistence(timeout: 30), safari.debugDescription)
        safari.buttons["shareSave"].tap()
        target.launch()
        let row = target.buttons.matching(NSPredicate(format: "label CONTAINS %@", url)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), target.debugDescription)
        row.tap()
        let content = target.descendants(matching: .any).matching(identifier: "noteContent").firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        XCTAssertEqual(content.value as? String, url)
        safari.terminate()
    }

    @MainActor
    private func prepareTarget(extraArguments: [String] = []) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--ui-test-import-shares"] + extraArguments
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertFalse(app.staticTexts["shareImportError"].exists, app.debugDescription)
        app.terminate()
        return app
    }

    @MainActor
    private func presentShare(text: String?, url: String?) throws -> XCUIApplication {
        let host = XCUIApplication(bundleIdentifier: "local.mybrainapp.sharetesthost")
        host.launchArguments = []
        if let text { host.launchArguments += ["--text-base64", Data(text.utf8).base64EncodedString()] }
        if let url { host.launchArguments += ["--url", url] }
        host.launch()
        XCTAssertTrue(host.buttons["shareFixtureButton"].waitForExistence(timeout: 10))
        if let text { XCTAssertEqual(host.staticTexts["fixtureSourceText"].label, text) }
        host.buttons["shareFixtureButton"].tap()
        let activity = host.descendants(matching: .any).matching(identifier: "Jot").firstMatch
        if !activity.waitForExistence(timeout: 3) {
            let more = host.buttons["More"]
            if more.exists { more.tap() }
        }
        XCTAssertTrue(activity.waitForExistence(timeout: 10), host.debugDescription)
        activity.tap()
        return host
    }
}

final class NotePresentationUITests: XCTestCase {
    @MainActor
    func testBodyFirstUntitledNoteAndInlineLinkOpening() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString]
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15))
        app.buttons["newNoteButton"].tap()
        let editor = app.textViews["noteBodyEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        let url = "https://example.com"
        app.typeText(url)
        app.buttons["saveNoteButton"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", url)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Untitled note"].exists)
        capture("10-Body-first-list", app: app)
        row.tap()
        let body = app.descendants(matching: .any).matching(identifier: "noteContent").firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(body.label == url || body.value as? String == url, "Native URL text is exposed as a Link label or TextView value")
        XCTAssertFalse(app.staticTexts["Source links"].exists)
        capture("11-Inline-web-link", app: app)
        let link = app.links.firstMatch
        if link.waitForExistence(timeout: 3) {
            link.tap()
        } else {
            // A one-line URL has a known text region; XCTest may group native Text links.
            body.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        }
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 10))
        app.activate()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(body.label == url || body.value as? String == url, "Native URL text is exposed as a Link label or TextView value")
        let title = app.textFields["noteTitleField"]
        XCTAssertFalse((title.value as? String ?? "").contains("Untitled note"))
        app.buttons["backFromNoteButton"].tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Untitled note"].exists)
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
