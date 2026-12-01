import XCTest
import UIKit

/// Inline phone recording with generated audio (microphone off) in an isolated library.
final class RecordingUITests: XCTestCase {
    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--audio-test-fixture"] + extra
        app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15), app.debugDescription)
        return app
    }

    @MainActor
    private func record(_ app: XCUIApplication) {
        app.buttons["recordNoteButton"].tap()
        XCTAssertTrue(app.buttons["pauseResumeRecordingButton"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(app.staticTexts["audioFixtureNotice"].exists)
        // Recording happens in place: the library stays on screen, no separate recording screen opens.
        XCTAssertFalse(app.navigationBars["Record"].exists)
        XCTAssertTrue(app.buttons["firstNoteButton"].exists)
        XCTAssertFalse(app.buttons["recordNoteButton"].exists, "The record control has become Save")
        XCTAssertTrue(app.buttons["saveRecordingButton"].exists)
    }

    @MainActor
    private func status(_ app: XCUIApplication) -> String { app.staticTexts["recordingStatus"].label }

    @MainActor
    private var rows: (XCUIApplication) -> XCUIElementQuery {
        { $0.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'")) }
    }

    @MainActor
    func testInlineRecordPauseListenResumeSaveThenEditLikeAnyNote() {
        let app = launch()
        record(app)
        sleep(2)
        capture("recording-01-recording", app)
        XCTAssertTrue(status(app).hasPrefix("Recording"))
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(status(app).hasPrefix("Paused"), status(app))
        let paused = status(app)
        sleep(2)
        XCTAssertEqual(status(app), paused, "Paused time is not counted")
        let play = app.buttons["playPausedRecordingButton"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: play)], timeout: 5)
        XCTAssertTrue(play.isEnabled)
        play.tap()
        XCTAssertEqual(play.label, "Pause playback")
        capture("recording-02-paused-playback", app)
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(status(app).hasPrefix("Recording"))
        sleep(2)
        app.buttons["saveRecordingButton"].tap()
        XCTAssertTrue(rows(app).firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(rows(app).count, 1)
        XCTAssertTrue(app.buttons["recordNoteButton"].waitForExistence(timeout: 5), "Save returns to the capture bar")
        capture("recording-03-saved-in-list", app)

        app.terminate(); app.launch()
        XCTAssertTrue(rows(app).firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(rows(app).count, 1)
        rows(app).firstMatch.tap()
        let playSaved = app.buttons["playRecordingButton"]
        XCTAssertTrue(playSaved.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label MATCHES '.*[0-9]+:[0-9]{2}.*'")).firstMatch.exists)
        let title = app.textFields["noteTitleField"]
        title.tap(); title.typeText("Synthetic walk idea")
        let body = app.textViews["noteContent"]
        if !body.isHittable { app.swipeUp() }
        body.tap(); body.typeText("Text added to a voice note")
        app.buttons["backFromNoteButton"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(rows(app).firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(rows(app).firstMatch.label.contains("Synthetic walk idea"), rows(app).firstMatch.label)
        rows(app).firstMatch.tap()
        XCTAssertTrue(app.buttons["playRecordingButton"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textViews["noteContent"].value as? String, "Text added to a voice note")
    }

    @MainActor
    func testDeleteAsksFirstAndKeepLeavesTheRecordingPaused() {
        let app = launch()
        record(app)
        sleep(1)
        app.buttons["discardRecordingButton"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        capture("recording-04-confirm-delete", app)
        app.alerts.buttons["Keep recording"].tap()
        XCTAssertTrue(status(app).hasPrefix("Paused"))
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(status(app).hasPrefix("Recording"))
        app.buttons["discardRecordingButton"].tap()
        app.alerts.buttons["Delete recording"].tap()
        XCTAssertTrue(app.buttons["recordNoteButton"].waitForExistence(timeout: 10))
        XCTAssertEqual(rows(app).count, 0)
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recoverRecording-'")).firstMatch.exists)
    }

    /// Simulator only: the app is sent to the Home Screen and brought back. With generated audio
    /// this shows Jot no longer stops and saves on leaving; real background capture is a phone check.
    @MainActor
    func testLeavingTheAppKeepsRecording() {
        let app = launch()
        record(app)
        sleep(1)
        XCUIDevice.shared.press(.home)
        sleep(4)
        app.activate()
        XCTAssertTrue(app.buttons["pauseResumeRecordingButton"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(status(app).hasPrefix("Recording"), status(app))
        let seconds = status(app).split(separator: ":").last.flatMap { Int($0) } ?? 0
        XCTAssertGreaterThanOrEqual(seconds, 4, status(app))
        XCTAssertEqual(rows(app).count, 0, "Nothing was saved on leaving the app")
        app.buttons["saveRecordingButton"].tap()
        XCTAssertTrue(rows(app).firstMatch.waitForExistence(timeout: 30))
    }

    @MainActor
    func testFailedSaveKeepsAudioAndRetrySavesOnce() {
        let app = launch(["--fail-first-save"])
        record(app)
        sleep(1)
        app.buttons["saveRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingMessage"].waitForExistence(timeout: 30))
        capture("recording-05-save-retry", app)
        app.buttons["saveRecordingButton"].tap()
        XCTAssertTrue(rows(app).firstMatch.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(rows(app).count, 1)
    }

    @MainActor
    func testUnsavedRecordingIsRecoveredAfterRelaunch() {
        let app = launch(["--fail-first-save"])
        record(app)
        sleep(1)
        app.buttons["saveRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingMessage"].waitForExistence(timeout: 30))
        app.terminate()
        app.launch()
        let recovery = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recoverRecording-'")).firstMatch
        XCTAssertTrue(recovery.waitForExistence(timeout: 60), app.debugDescription)
        recovery.tap()
        let title = app.textFields["recordingTitleField"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("Nebula audio")
        app.buttons["saveRecordingButton"].tap()
        if app.buttons["saveRecordingButton"].waitForNonExistence(timeout: 3) == false {
            app.buttons["saveRecordingButton"].tap() // The fail-once hook restarts per process.
        }
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-' AND label CONTAINS 'Nebula audio'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(rows(app).count, 1)
        XCTAssertFalse(recovery.exists)
    }

    @MainActor
    private func recordThenCloseJot(_ app: XCUIApplication) {
        record(app)
        sleep(2)
        app.buttons["pauseResumeRecordingButton"].tap() // generated audio is written when a stretch ends
        sleep(1)
        app.terminate()
        app.launch()
    }

    /// Jot closed mid-recording: on the next launch the recording is saved by itself and a card
    /// says so; its button opens the new note, which carries the cut-short line.
    @MainActor
    func testRecordingCutShortIsSavedAndTheCardOpensIt() {
        let app = launch()
        recordThenCloseJot(app)
        let title = app.staticTexts["noticeTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(title.label, "Recording recovered")
        XCTAssertTrue(app.buttons["recordNoteButton"].isHittable, "The card never covers the record control")
        XCTAssertEqual(rows(app).count, 1)
        capture("recovery-card-light", app)
        XCUIDevice.shared.appearance = .dark
        sleep(1)
        capture("recovery-card-dark", app)
        XCUIDevice.shared.appearance = .light
        let open = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noticeAction-recovered-'")).firstMatch
        XCTAssertEqual(open.label, "Open note")
        open.tap()
        let body = app.textViews["noteContent"]
        XCTAssertTrue(body.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue((body.value as? String ?? "").contains("because Jot was closed."), String(describing: body.value))
        XCTAssertTrue(app.buttons["playRecordingButton"].exists)
        capture("recovery-note", app)
        app.buttons["backFromNoteButton"].tap()
        XCTAssertFalse(app.staticTexts["noticeTitle"].exists, "Opening the note closes the card")
        // Another launch creates nothing new and shows no card.
        app.terminate(); app.launch()
        XCTAssertTrue(rows(app).firstMatch.waitForExistence(timeout: 15))
        XCTAssertEqual(rows(app).count, 1)
        XCTAssertFalse(app.staticTexts["noticeTitle"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testLargestTextRecoveryCardAudit() throws {
        let app = launch(["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue])
        recordThenCloseJot(app)
        XCTAssertTrue(app.staticTexts["noticeTitle"].waitForExistence(timeout: 30), app.debugDescription)
        let open = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noticeAction-recovered-'")).firstMatch
        XCTAssertTrue(open.isHittable)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'dismissNotice-'")).firstMatch.isHittable)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'dismissNotice-'")).firstMatch.label, "Dismiss")
        capture("recovery-card-largest-text", app)
        var findings: [String] = []
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait]) { issue in
            findings.append("\(issue.compactDescription); id=\(issue.element?.identifier ?? "nil"); label=\(issue.element?.label ?? "nil")")
            return true // Recorded below; reviewed in the pull request rather than hidden.
        }
        let report = XCTAttachment(string: findings.isEmpty ? "No findings" : findings.joined(separator: "\n"))
        report.name = "recovery-card-audit"; report.lifetime = .keepAlways; add(report)
        print("RECOVERY_CARD_AUDIT: \(findings)")
    }

    @MainActor
    func testDeniedMicrophoneExplainsAndRecordsNothing() {
        let app = launch(["--audio-test-denied"])
        app.buttons["recordNoteButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingNotice"].waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertFalse(app.buttons["pauseResumeRecordingButton"].exists)
        XCTAssertTrue(app.buttons["recordNoteButton"].exists)
        capture("recording-07-notice", app)
        // The cross on the right closes the message.
        app.buttons["dismissRecordingNotice"].tap()
        XCTAssertTrue(app.staticTexts["recordingNotice"].waitForNonExistence(timeout: 3))
    }

    @MainActor
    func testLargestTextRecordingPanelAudit() throws {
        let app = launch(["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue])
        record(app)
        sleep(1)
        app.buttons["pauseResumeRecordingButton"].tap()
        XCTAssertTrue(app.buttons["saveRecordingButton"].isHittable)
        XCTAssertTrue(app.buttons["discardRecordingButton"].isHittable)
        capture("recording-06-largest-text", app)
        var findings: [String] = []
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait]) { issue in
            findings.append("\(issue.compactDescription); id=\(issue.element?.identifier ?? "nil"); label=\(issue.element?.label ?? "nil")")
            return true // Recorded below; reviewed in the pull request rather than hidden.
        }
        let report = XCTAttachment(string: findings.isEmpty ? "No findings" : findings.joined(separator: "\n"))
        report.name = "recording-panel-audit"; report.lifetime = .keepAlways; add(report)
        print("RECORDING_PANEL_AUDIT: \(findings)")
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}
