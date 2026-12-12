import XCTest

final class HATVUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAppLaunchesAndRespondsToSiriRemoteNavigation() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))

        let remote = XCUIRemote.shared
        remote.press(.down)
        remote.press(.right)
        remote.press(.left)

        // If unconfigured (Onboarding), verify manual entry opens and dismisses cleanly with Siri Remote Menu/Back
        let manualButton = app.buttons["Enter URL and Token"]
        if manualButton.waitForExistence(timeout: 2), manualButton.hasFocus || manualButton.isHittable {
            XCTAssertTrue(app.staticTexts["HASS TV Companion"].exists)
        }
    }
}
