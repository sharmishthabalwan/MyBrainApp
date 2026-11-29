import XCTest
import UIKit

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
    private func start(_ app: XCUIApplication) {
        app.buttons["recordNoteButton"].tap()
        XCTAssertTrue(app.staticTexts["audioFixtureNotice"].waitForExistence(timeout: 5))
        let stop = app.buttons["stopRecordingButton"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5), app.debugDescription)

    }

    @MainActor
    func testFixtureRecordPlaybackSaveAndRelaunchWithoutTitle() {
        let app = launch()
        start(app)
        app.buttons["stopRecordingButton"].tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-' AND label CONTAINS 'Audio recording'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.staticTexts["Untitled note"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        row.tap()
        let play = app.buttons["playRecordingButton"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()
        XCTAssertFalse(app.staticTexts["audioPlaybackError"].exists)
        capture("17-Audio-note", app)
    }

    @MainActor
    func testSaveFailureRelaunchRecoveryAndTitleSearch() {
        let app = launch(["--fail-first-save"])
        start(app)
        app.buttons["stopRecordingButton"].tap()
        XCTAssertTrue(app.staticTexts["recordingMessage"].waitForExistence(timeout: 10))
        let title = app.textFields["recordingTitleField"]
        title.tap(); title.typeText("Nebula audio")
        capture("18-Audio-save-retry", app)
        app.terminate()
        app.launch()
        let recovery = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recoverRecording-'")).firstMatch
        XCTAssertTrue(recovery.waitForExistence(timeout: 15), app.debugDescription)
        recovery.tap()
        XCTAssertTrue(app.buttons["saveRecordingButton"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["recordingTitleField"].value as? String, "Nebula audio")
        // The fail-once hook starts fresh per process; retry once in this new process.
        app.buttons["saveRecordingButton"].tap()
        if app.buttons["saveRecordingButton"].waitForNonExistence(timeout: 3) == false {
            app.buttons["saveRecordingButton"].tap()
        }
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-' AND label CONTAINS 'Nebula audio'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'")).count, 1)
        app.buttons["openLibrarySearch"].tap()
        let search = app.searchFields.firstMatch
        search.tap(); search.typeText("NEBULA")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertFalse(recovery.exists)
    }

    @MainActor
    func testDeniedMicrophoneAndExplicitDiscard() {
        let denied = launch(["--audio-test-denied"])
        denied.buttons["recordNoteButton"].tap()
        XCTAssertTrue(denied.staticTexts["recordingMessage"].waitForExistence(timeout: 5))
        XCTAssertFalse(denied.buttons["stopRecordingButton"].exists)
        XCTAssertFalse(denied.buttons["saveRecordingButton"].exists)
        denied.buttons["closeRecordingButton"].tap()
        XCTAssertTrue(denied.buttons["firstNoteButton"].exists)
        denied.terminate()
        let app = launch()
        start(app)
        app.buttons["discardRecordingButton"].tap()
        app.alerts.buttons["Keep recording"].tap()
        XCTAssertTrue(app.buttons["stopRecordingButton"].exists)
        app.buttons["discardRecordingButton"].tap()
        app.alerts.buttons["Discard recording"].tap()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["firstNoteButton"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'recoverRecording-'")).firstMatch.exists)
    }

    @MainActor
    func testLargestTextRecordingReviewAudit() throws {
        let app = launch(["--fail-first-save", "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue])
        start(app)
        app.buttons["stopRecordingButton"].tap()
        let save = app.buttons["saveRecordingButton"]
        if !save.isHittable { app.swipeUp() }
        XCTAssertTrue(save.isHittable)
        capture("19-Large-audio-review", app)
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait]) { issue in
            let element = issue.element
            print("AUDIO_AUDIT_FINDING: \(issue.compactDescription); \(issue.detailedDescription); label=\(element?.label ?? "nil"); id=\(element?.identifier ?? "nil"); frame=\(String(describing: element?.frame)); hittable=\(String(describing: element?.isHittable))")
            return false // Record every issue; never suppress findings to make a test green.
        }
        let error = app.staticTexts["recordingMessage"]
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        XCTAssertTrue(error.isHittable)
        capture("20-Large-audio-save-error", app)
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .hitRegion, .sufficientElementDescription, .textClipped, .trait]) { issue in
            let element = issue.element
            print("AUDIO_AUDIT_FINDING: \(issue.compactDescription); \(issue.detailedDescription); label=\(element?.label ?? "nil"); id=\(element?.identifier ?? "nil"); frame=\(String(describing: element?.frame)); hittable=\(String(describing: element?.isHittable))")
            return false // Record every issue; never suppress findings to make a test green.
        }
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}
