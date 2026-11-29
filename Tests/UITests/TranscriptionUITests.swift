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
        let stop = app.buttons["stopRecordingButton"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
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
}
