import XCTest

final class ControlCentreUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }
    private let kind = "local.mybrainapp.controlharness.openVoiceCapture"
    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }
    func openCentre(from surface: XCUIApplication) {
        surface.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.01))
            .press(forDuration: 0.1, thenDragTo: surface.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.85)))
    }
    func testControlCentreOpensReadyRecorder() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-store", UUID().uuidString, "--audio-test-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["recordNoteButton"].waitForExistence(timeout: 20))
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        openCentre(from: app)
        XCTAssertTrue(springboard.buttons["Add Controls"].waitForExistence(timeout: 5))
        springboard.buttons["Add Controls"].tap()
        let add = springboard.buttons["Add a Control"]
        if add.waitForExistence(timeout: 2) { add.tap() }
        let search = springboard.searchFields["Search Controls"]
        XCTAssertTrue(search.waitForExistence(timeout: 5)); search.tap(); search.typeText("Jot")
        XCTAssertTrue(springboard.buttons.matching(identifier: kind).firstMatch.waitForExistence(timeout: 10))
        shot("Control-01-Gallery")
        springboard.buttons.matching(identifier: kind).firstMatch.tap()
        XCUIDevice.shared.press(.home)
        openCentre(from: springboard)
        XCTAssertTrue(springboard.buttons.matching(identifier: kind).firstMatch.waitForExistence(timeout: 10), springboard.debugDescription)
        shot("Control-02-Installed")
        springboard.buttons.matching(identifier: kind).firstMatch.tap()
        XCTAssertTrue(app.buttons["startRecordingButton"].waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertFalse(app.buttons["stopRecordingButton"].exists)
        shot("Control-03-Ready-recorder")
        app.terminate()
        XCUIDevice.shared.press(.home)
        openCentre(from: springboard)
        XCTAssertTrue(springboard.buttons.matching(identifier: kind).firstMatch.waitForExistence(timeout: 10))
        springboard.buttons.matching(identifier: kind).firstMatch.tap()
        XCTAssertTrue(app.buttons["startRecordingButton"].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(app.buttons["stopRecordingButton"].exists)
        shot("Control-04-Cold-launch")
    }
}
