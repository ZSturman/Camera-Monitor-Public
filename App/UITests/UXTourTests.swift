import XCTest

/// Read-only walk through the main screens with the app's real saved cameras,
/// for before/after UX reviews. Skipped unless CM_UX_TOUR=1. Changes nothing.
final class UXTourTests: XCTestCase {
    private func capture(_ app: XCUIApplication, _ name: String, wait: UInt32 = 2) {
        sleep(wait)
        // The devices are shared: never photograph or tap someone else's app.
        guard app.state == .runningForeground else {
            continueAfterFailure = false
            return XCTFail("another app is in front; stopping")
        }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "ux-cm-" + name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testTour() throws {
        guard ProcessInfo.processInfo.environment["CM_UX_TOUR"] == "1" else { throw XCTSkip("CM_UX_TOUR not provided") }
        let app = XCUIApplication()
        app.launch()
        capture(app, "1-launch", wait: 8)
        let tile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tile.'")).firstMatch
        if !tile.exists, app.staticTexts["All Cameras"].exists { app.staticTexts["All Cameras"].firstMatch.tap() }
        capture(app, "2-grid", wait: 4)
        if tile.waitForExistence(timeout: 5) {
            tile.tap()
            capture(app, "3-camera", wait: 12)
            app.swipeUp()
            capture(app, "4-camera-more")
        }
    }
}
