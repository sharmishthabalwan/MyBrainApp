import XCTest

/// Watch Simulator journeys with generated audio (`-JotWatchSyntheticAudio`) and an isolated store.
final class WatchRecordingUITests: XCTestCase {
    private var storeName = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        storeName = "UITest\(UUID().uuidString.prefix(8))"
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-JotWatchSyntheticAudio", "-JotWatchStoreName", storeName] + extra
        app.launch()
        return app
    }

    func testRecordPauseResumeSaveAndRelaunch() throws {
        var app = launch()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["watch.waiting.count"].label, "0")
        snapshot(app, "1 Ready to record")

        app.buttons["watch.record"].tap()
        XCTAssertTrue(app.buttons["watch.pause"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["watch.status"].label, "Recording")
        sleep(2)
        snapshot(app, "2 Recording")

        app.buttons["watch.pause"].tap()
        XCTAssertTrue(app.buttons["watch.resume"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["watch.status"].label, "Paused")
        let pausedAt = app.staticTexts["watch.elapsed"].label
        sleep(2)
        XCTAssertEqual(app.staticTexts["watch.elapsed"].label, pausedAt, "time does not advance while paused")
        snapshot(app, "3 Paused")

        app.buttons["watch.resume"].tap()
        XCTAssertTrue(app.buttons["watch.pause"].waitForExistence(timeout: 5))
        sleep(1)
        snapshot(app, "4 Resumed")

        app.buttons["watch.save"].tap()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        waitForCount(app, "1")
        snapshot(app, "5 Saved")

        app.terminate()
        app = launch()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        waitForCount(app, "1") // saved recording is still there after relaunch
        snapshot(app, "6 After relaunch")

        app.buttons["watch.waiting"].tap()
        let row = app.descendants(matching: .any)["watch.waiting.row"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.label.contains("0:0"), "row shows a duration: \(row.label)")
        snapshot(app, "7 Waiting for phone list")
    }

    func testRecordingCutOffByAppExitIsRecoveredAtLaunch() throws {
        var app = launch()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        app.buttons["watch.record"].tap()
        XCTAssertTrue(app.buttons["watch.pause"].waitForExistence(timeout: 5))
        sleep(2)
        app.terminate() // No Save: the app is stopped mid-recording.

        app = launch()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        waitForCount(app, "1")
        XCTAssertTrue(app.staticTexts["watch.message"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["watch.message"].label.contains("Recovered 1"))
        snapshot(app, "8 Recovered after app exit")
        app.buttons["watch.waiting"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["watch.waiting.row"].waitForExistence(timeout: 5))
        snapshot(app, "9 Recovered recording in list")
    }

    func testRecorderStoppingByItselfIsShownAndSaveKeepsTheAudio() throws {
        let app = launch(["-JotWatchSimulateRecorderStopAfter", "2"])
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        app.buttons["watch.record"].tap()
        XCTAssertTrue(app.buttons["watch.pause"].waitForExistence(timeout: 5))

        let status = app.staticTexts["watch.status"]
        XCTAssertTrue(status.wait(for: \.label, toEqual: "Stopped", timeout: 15))
        XCTAssertFalse(app.buttons["watch.pause"].exists)
        XCTAssertFalse(app.buttons["watch.resume"].exists, "Resume is not offered after the recorder ended")
        XCTAssertTrue(app.staticTexts["watch.message"].label.contains("Save keeps"))
        let stoppedAt = app.staticTexts["watch.elapsed"].label
        sleep(2)
        XCTAssertEqual(app.staticTexts["watch.elapsed"].label, stoppedAt, "the timer stops")
        snapshot(app, "11 Recorder stopped")

        app.buttons["watch.save"].tap()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        waitForCount(app, "1")
    }

    func testDiscardNeedsConfirmationAndKeepsSavedRecordings() throws {
        let app = launch()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        app.buttons["watch.record"].tap()
        XCTAssertTrue(app.buttons["watch.save"].waitForExistence(timeout: 5))
        sleep(1)
        app.buttons["watch.save"].tap()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))

        app.buttons["watch.record"].tap()
        XCTAssertTrue(app.buttons["watch.discard"].waitForExistence(timeout: 5))
        app.buttons["watch.discard"].tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Discard'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        snapshot(app, "10 Discard confirmation")
        // Cancelling (watchOS shows it as the close button) keeps recording.
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.buttons["watch.save"].waitForExistence(timeout: 5))

        app.buttons["watch.discard"].tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.buttons["watch.record"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["watch.waiting.count"].label, "1", "discard removed only the unsaved take")
    }

    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitForCount(_ app: XCUIApplication, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        let count = app.staticTexts["watch.waiting.count"]
        XCTAssertTrue(count.wait(for: \.label, toEqual: value, timeout: 10), "waiting count is \(count.label)", file: file, line: line)
    }
}
