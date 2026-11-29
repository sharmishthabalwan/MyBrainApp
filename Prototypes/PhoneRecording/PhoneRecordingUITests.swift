import XCTest
import UIKit

final class PhoneRecordingUITests: XCTestCase {
    @MainActor private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--audio-test-fixture"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15), app.debugDescription)
        app.buttons["recordNoteButton"].tap()
        XCTAssertTrue(app.buttons["pauseResumeRecordingButton"].waitForExistence(timeout: 5))
        return app
    }
    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
    @MainActor func testPausePreviewResumeAndExplicitSaveOnce() {
        let app = launch()
        sleep(2)
        capture("phone-01-recording")
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(app.buttons["playPausedRecordingButton"].waitForExistence(timeout: 5))
        let paused = app.staticTexts["recordingStatus"].label
        let waveform = app.descendants(matching: .any)["recordingWaveform"]
        XCTAssertTrue(waveform.exists)
        let pausedLevels = waveform.value as? String
        XCTAssertFalse(pausedLevels?.isEmpty ?? true)
        sleep(2)
        XCTAssertEqual(app.staticTexts["recordingStatus"].label, paused)
        XCTAssertEqual(waveform.value as? String, pausedLevels)
        app.buttons["playPausedRecordingButton"].tap()
        XCTAssertEqual(app.buttons["playPausedRecordingButton"].label, "Stop preview")
        capture("phone-02-paused-preview")
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingStatus"].label.hasPrefix("Recording"))
        sleep(2)
        app.buttons["saveRecordingButton"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(rows.count, 1)
        app.terminate(); app.launch()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(rows.count, 1)
        rows.firstMatch.tap()
        XCTAssertTrue(app.buttons["playRecordingButton"].waitForExistence(timeout: 5))
        app.buttons["playRecordingButton"].tap()
        XCTAssertFalse(app.staticTexts["audioPlaybackError"].exists)
        capture("phone-03-saved-audio-note")
        let title = app.textFields["noteTitleField"]
        title.tap(); title.typeText("Edited audio title")
        let body = app.textViews["noteContent"]
        if !body.isHittable { app.swipeUp() }
        body.tap(); body.typeText("Added text to saved audio")
        app.buttons["backFromNoteButton"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(rows.firstMatch.label.contains("Edited audio title"))
        rows.firstMatch.tap()
        XCTAssertTrue(app.buttons["playRecordingButton"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textViews["noteContent"].value as? String, "Added text to saved audio")
    }
    @MainActor func testUnavailableSnapshotKeepsResumeAndSave() {
        let app = launch(["--audio-test-preview-unavailable"])
        sleep(1)
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingMessage"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["playPausedRecordingButton"].isEnabled)
        capture("phone-06-unavailable-native-preview-path")
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingStatus"].label.hasPrefix("Recording"))
        app.buttons["saveRecordingButton"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'" )).firstMatch.waitForExistence(timeout: 10))
    }
    @MainActor func testDeleteRequiresConfirmationAndCancelRetainsPausedDraft() {
        let app = launch()
        sleep(1)
        app.buttons["discardRecordingButton"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        capture("phone-04-confirm-delete")
        app.alerts.buttons["Keep recording"].tap()
        XCTAssertTrue(app.staticTexts["recordingStatus"].label.hasPrefix("Paused"))
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingStatus"].label.hasPrefix("Recording"))
        app.buttons["discardRecordingButton"].tap()
        app.alerts.buttons["Delete recording"].tap()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 10))
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recoverRecording-'" )).firstMatch.exists)
    }
    @MainActor func testFailedSaveRetainsTitleAudioAndRetriesOnce() {
        let app = launch(["--fail-first-save"])
        sleep(1)
        app.buttons["saveRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingMessage"].waitForExistence(timeout: 10))
        capture("phone-05-save-retry")
        let title = app.textFields["recordingTitleField"]
        title.tap(); title.typeText("Synthetic retry audio")
        app.buttons["saveRecordingButton"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(rows.count, 1)
    }
}
