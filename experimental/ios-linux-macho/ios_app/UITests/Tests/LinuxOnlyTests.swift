import CoreLocation
import XCTest

/// Assertions about this virtual device, including actions that must fail explicitly.
final class LinuxOnlyTests: FixtureTests {
    @MainActor func testAuditClipping() throws {
        app.launchArguments = ["--check-clipping"]
        app.launch()
        var reported = Set<String>()
        try app.performAccessibilityAudit(for: .hitRegion) { issue in
            if let id = issue.element?.identifier { reported.insert(id) }
            return true
        }
        XCTAssertTrue(reported.contains("outside"))
        XCTAssertFalse(reported.contains("clipped"))
    }

    @MainActor func testRelaunchInPredicate() {
        let target = app!
        var launched = false
        let query = target.buttons.matching(NSPredicate { _, _ in
            if !launched {
                launched = true
                target.launch()
            }
            return true
        })
        XCTAssertFalse(query.firstMatch.exists)
        XCTAssertTrue(launched)
        XCTAssertTrue(target.buttons["Show Details"].exists)
    }

    @MainActor func testLostFocus() {
        app.launchArguments = ["--disable-after-edit"]
        app.launch()
        open("Form")
        let field = app.textFields["name"]
        field.tap()
        continueAfterFailure = true
        field.typeText("ab")
        XCTAssertEqual(field.value as? String, "a")
    }

    @MainActor func testLogicalKeyScreenshot() {
        open("Form")
        app.textFields["name"].tap()
        _ = app.keyboards.buttons["shift"].screenshot()
    }

    @MainActor private func verifyReset(_ expected: String) {
        let device = XCUIDevice.shared
        defer { device.location = nil }
        device.location = XCUILocation(location: CLLocation(latitude: 1, longitude: 2))
        app.launchArguments = ["--watch-location"]
        app.launch()
        XCTAssertTrue(app.staticTexts["1.000000 2.000000"].waitForExistence(timeout: 5))
        device.location = nil
        XCTAssertTrue(app.staticTexts[expected].waitForExistence(timeout: 5))
        app.launch()
        XCTAssertTrue(app.staticTexts[expected].waitForExistence(timeout: 5))
    }

    @MainActor func testRestoreLocation() { verifyReset("3.000000 4.000000") }
    @MainActor func testClearLocation() { verifyReset("No fix") }

    @MainActor func testVirtualButtons() {
        let device = XCUIDevice.shared
        XCTAssertTrue(device.hasHardwareButton(.home))
        XCTAssertFalse(device.hasHardwareButton(.action))
        XCTAssertFalse(device.hasHardwareButton(.camera))
        XCTAssertEqual(app.state, .runningForeground)
        app.terminate()
        XCTAssertTrue(device.hasHardwareButton(.home))
        XCTAssertFalse(device.hasHardwareButton(.action))
        XCTAssertFalse(device.hasHardwareButton(.camera))
        XCTAssertEqual(app.state, .notRunning)
    }

    // The runner must report the unavailable press by name, even without an app.
    @MainActor func testPressAction() {
        continueAfterFailure = true
        XCUIDevice.shared.press(.action)
        XCTAssertEqual(app.state, .runningForeground)
    }

    @MainActor func testPressCamera() {
        continueAfterFailure = true
        app.terminate()
        XCUIDevice.shared.press(.camera)
        XCTAssertEqual(app.state, .notRunning)
    }
}
