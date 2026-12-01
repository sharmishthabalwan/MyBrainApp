import XCTest

final class TranscriptionUITests: XCTestCase {
    @MainActor
    private func openRecording(useTranscriptFixture: Bool) -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--audio-test-fixture"]
        if useTranscriptFixture { app.launchArguments.append("--transcript-test-fixture") }
        app.launch()
        let record = app.buttons["recordNoteButton"]
        XCTAssertTrue(record.waitForExistence(timeout: 15))
        record.tap()
        let save = app.buttons["saveRecordingButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        sleep(2) // About two seconds of generated audio.
        save.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        row.tap()
        return (app, row)
    }

    @MainActor
    func testGeneratedTranscriptPersistsAndMatchesSearch() {
        let (app, row) = openRecording(useTranscriptFixture: true)
        let transcribe = app.buttons["transcribeButton"]
        XCTAssertTrue(transcribe.waitForExistence(timeout: 10))
        transcribe.tap()
        let transcript = app.staticTexts["savedTranscript"]
        XCTAssertTrue(transcript.waitForExistence(timeout: 10))
        XCTAssertTrue(transcript.label.contains("cobalt telescope"))
        XCTAssertTrue(app.staticTexts["transcriptFixtureNotice"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        let searchButton = app.buttons["openLibrarySearch"]
        searchButton.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("COBALT telescope")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(transcript.waitForExistence(timeout: 5))
        let play = app.buttons["playRecordingButton"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()
        XCTAssertFalse(app.staticTexts["audioPlaybackError"].exists)
    }

    @MainActor
    func testAppleUnavailableStillOffersOriginalPlayback() {
        let (app, _) = openRecording(useTranscriptFixture: false)
        XCTAssertTrue(app.staticTexts["transcriptionUnavailable"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["savedTranscript"].exists)
        XCTAssertFalse(app.buttons["transcribeButton"].exists)
        let play = app.buttons["playRecordingButton"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()
        XCTAssertFalse(app.staticTexts["audioPlaybackError"].exists)
    }

    /// Simulator, generated audio and generated transcript. The real delay is one minute; this test
    /// shortens it to three seconds. The person never taps Transcribe.
    @MainActor
    func testVoiceNoteIsTranscribedAutomaticallyAfterTheDelay() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--audio-test-fixture",
                               "--transcript-test-fixture", "--auto-transcribe-delay", "3"]
        app.launch()
        let record = app.buttons["recordNoteButton"]
        XCTAssertTrue(record.waitForExistence(timeout: 15))
        record.tap()
        let save = app.buttons["saveRecordingButton"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        sleep(2)
        save.tap()
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'noteRow-'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        row.tap()
        let transcript = app.staticTexts["savedTranscript"]
        XCTAssertTrue(transcript.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(transcript.label.contains("cobalt telescope"))
        // Saved with the note: still there after a relaunch, and found by search.
        app.terminate(); app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        app.buttons["openLibrarySearch"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap(); search.typeText("cobalt")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
    }
}
