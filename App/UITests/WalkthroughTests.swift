import XCTest

/// Everyday tasks with test pictures from Scripts/fixtures: find a camera,
/// watch it, take a picture, full screen, settings and what a server that
/// can't be reached looks like.
final class WalkthroughTests: XCTestCase {
    private let base = ProcessInfo.processInfo.environment["CAMERA_MONITOR_FIXTURE_BASE"] ?? "http://127.0.0.1:8796"

    private func launch(_ connections: String?, extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-CameraMonitorIsolatedStore", "YES", "-liveGrid", "YES", "-liveGridOnMeteredNetworks", "YES"] + extra
        if let connections { app.launchArguments += ["-CameraMonitorFixtureConnections", connections] }
        #if os(macOS)
        app.launchArguments += ["-ApplePersistenceIgnoreState", "YES"]
        #endif
        app.launch()
        #if os(iOS)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.press() }
        #endif
        return app
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        guard app.state == .runningForeground else { return XCTFail("another app is in front") }
        #if os(iOS)
        // The app's own picture keeps its portrait frame on a turned iPad.
        let shot = XCTAttachment(screenshot: XCUIDevice.shared.orientation.isLandscape ? XCUIScreen.main.screenshot() : app.screenshot())
        #else
        let shot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        #endif
        shot.name = "walk-" + name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func requireFixtures() throws {
        guard ProcessInfo.processInfo.environment["CAMERA_MONITOR_FIXTURE_BASE"] == nil else { return }
        let done = expectation(description: "fixture")
        var up = false
        URLSession.shared.dataTask(with: URL(string: base + "/hls/index.m3u8")!) { _, response, _ in
            up = (response as? HTTPURLResponse)?.statusCode == 200
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 6)
        try XCTSkipUnless(up, "Start Scripts/fixtures/serve.py first.")
    }

    private func tile(_ app: XCUIApplication, _ name: String) -> XCUIElement { app.buttons["tile.\(name)"].firstMatch }

    func testWatchACameraAndTakeAPicture() throws {
        try requireFixtures()
        let app = launch("Front Door|hls|\(base)/hls/index.m3u8;Garden|mjpeg|\(base)/mjpeg")
        XCTAssertTrue(tile(app, "Front Door").waitForExistence(timeout: 15))
        // Direct streams become Online only when their picture really plays, here in the list.
        let live = NSPredicate(format: "label CONTAINS 'Online'")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: live, object: tile(app, "Front Door")), XCTNSPredicateExpectation(predicate: live, object: tile(app, "Garden"))], timeout: 40), .completed)
        sleep(2)
        keep(app, "cameras")
        for name in ["Garden", "Front Door"] {
            tile(app, name).press()
            let take = app.buttons["detail.picture"].firstMatch
            XCTAssertTrue(take.waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["Online"].firstMatch.waitForExistence(timeout: 30))
            sleep(4)
            keep(app, "camera-\(name)")
            take.press()
            XCTAssertTrue(app.buttons["picture.save"].waitForExistence(timeout: 10), "no picture from \(name)")
            keep(app, "picture-\(name)")
            app.buttons["Done"].firstMatch.press()
            #if os(iOS)
            app.buttons["detail.fullScreen"].press()
            XCTAssertTrue(app.buttons["fullScreen.close"].waitForExistence(timeout: 5))
            sleep(5)
            keep(app, "fullscreen-\(name)")
            app.buttons["fullScreen.close"].press()
            XCTAssertTrue(take.waitForExistence(timeout: 5))
            if app.navigationBars.buttons["Cameras"].exists { app.navigationBars.buttons["Cameras"].press() } else { app.staticTexts["All Cameras"].firstMatch.press() }
            #else
            app.staticTexts["All Cameras"].firstMatch.press()
            #endif
            XCTAssertTrue(tile(app, "Garden").waitForExistence(timeout: 5))
        }
    }

    func testSettingsHoldTheTechnicalParts() throws {
        try requireFixtures()
        let app = launch("Front Door|hls|\(base)/hls/index.m3u8")
        XCTAssertTrue(tile(app, "Front Door").waitForExistence(timeout: 15))
        let gear = app.buttons["open.settings"].firstMatch
        if gear.exists { gear.press() } else { app.staticTexts["Settings"].firstMatch.press() }
        let connections = app.descendants(matching: .any)["settings.connections"].firstMatch
        XCTAssertTrue(connections.waitForExistence(timeout: 5))
        keep(app, "settings")
        connections.press()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Front Door, HLS stream' OR label BEGINSWITH 'HLS stream'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        keep(app, "connections")
    }

    func testAServerThatCannotBeReachedSaysWhatToDo() {
        let app = launch("Home Server|homeServices|http://127.0.0.1:9|token")
        XCTAssertTrue(app.staticTexts["Home Server can’t be reached"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["Try Again"].exists)
        keep(app, "unreachable")
        app.buttons["Open Connections"].press()
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Home Server, Home Services' OR label == 'Home Server'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 8))
    }

    #if os(iOS)
    /// Landscape and the largest text: everything stays reachable.
    func testSidewaysAndLargestText() throws {
        try requireFixtures()
        defer { XCUIDevice.shared.orientation = .portrait; XCUIDevice.shared.appearance = .light }
        XCUIDevice.shared.appearance = .dark
        let app = launch("Front Door|hls|\(base)/hls/index.m3u8;Garden|mjpeg|\(base)/mjpeg", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        XCTAssertTrue(tile(app, "Front Door").waitForExistence(timeout: 15))
        sleep(4)
        keep(app, "large-cameras")
        tile(app, "Front Door").press()
        let take = app.buttons["detail.picture"].firstMatch
        XCTAssertTrue(take.waitForExistence(timeout: 10))
        sleep(4)
        keep(app, "large-camera")
        for _ in 0..<6 where !(app.buttons["detail.settings"].exists && app.buttons["detail.settings"].isHittable) { app.swipeUp() }
        XCTAssertTrue(app.buttons["detail.settings"].isHittable)
        keep(app, "large-camera-more")
        app.terminate()
        let wide = launch("Front Door|hls|\(base)/hls/index.m3u8;Garden|mjpeg|\(base)/mjpeg")
        XCUIDevice.shared.orientation = .portrait
        sleep(1)
        XCUIDevice.shared.orientation = .landscapeRight
        sleep(2)
        print("AUDIT window", wide.windows.firstMatch.frame)
        XCTAssertTrue(tile(wide, "Front Door").waitForExistence(timeout: 15))
        sleep(4)
        keep(wide, "wide-cameras")
        tile(wide, "Front Door").press()
        XCTAssertTrue(wide.buttons["detail.picture"].waitForExistence(timeout: 10))
        sleep(4)
        keep(wide, "wide-camera")
        wide.buttons["detail.fullScreen"].press()
        XCTAssertTrue(wide.buttons["fullScreen.close"].waitForExistence(timeout: 5))
        sleep(4)
        keep(wide, "wide-fullscreen")
    }
    #endif

    /// Read-only, against a real Home Services server: CM_SERVER_URL and CM_SERVER_TOKEN.
    func testARealServersCamera() throws {
        let env = ProcessInfo.processInfo.environment
        guard let url = env["CM_SERVER_URL"], let token = env["CM_SERVER_TOKEN"] else { throw XCTSkip("CM_SERVER_URL/TOKEN not provided") }
        let app = launch("Home Server|homeServices|\(url)|\(token)")
        let camera = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tile.'")).firstMatch
        XCTAssertTrue(camera.waitForExistence(timeout: 30))
        sleep(15)
        keep(app, "server-cameras")
        camera.press()
        XCTAssertTrue(app.buttons["detail.picture"].waitForExistence(timeout: 10))
        sleep(12)
        keep(app, "server-camera")
        print("SERVER", app.staticTexts.allElementsBoundByIndex.map(\.label).filter { !$0.contains("http") }.prefix(20))
        let recordings = app.descendants(matching: .any)["detail.recordings"].firstMatch
        if recordings.exists {
            recordings.press()
            sleep(6)
            keep(app, "server-recordings")
            if app.navigationBars.buttons.element(boundBy: 0).exists { app.navigationBars.buttons.element(boundBy: 0).press() }
            if app.navigationBars.buttons["Cameras"].waitForExistence(timeout: 3) { app.navigationBars.buttons["Cameras"].press() }
        }
        let archive = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'archive.'")).firstMatch
        if archive.waitForExistence(timeout: 5) {
            archive.press()
            sleep(6)
            keep(app, "server-older")
        }
    }

    func testFirstLaunchOffersWaysToAddACamera() {
        let app = launch(nil)
        XCTAssertTrue(app.staticTexts["Add your first camera"].waitForExistence(timeout: 15))
        keep(app, "first-launch")
    }
}

private extension XCUIElement {
    /// On a Mac `tap()` is for the Touch Bar and does nothing to a window.
    func press() {
        #if os(macOS)
        click()
        #else
        tap()
        #endif
    }
}
