import XCTest

final class AppFlowTests: XCTestCase {
    @MainActor private func launch(largeText: Bool = false, reader: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["WAQTI_OFFLINE_TESTS"] = "1"
        if reader { app.launchEnvironment["WAQTI_READER_SAMPLE"] = "1" }
        app.launchArguments = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_JO"]
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"] }
        app.launch()
        XCTAssertTrue(app.buttons[reader ? "reader.next" : "dock.today"].waitForExistence(timeout: 15))
        return app
    }

    @MainActor func testMainDestinations() {
        let app = launch()
        app.buttons["dock.library"].tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 10))
        app.buttons["dock.ask"].tap()
        let send = app.buttons["question.send"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertFalse(send.isEnabled)
        app.buttons["dock.account"].tap()
        XCTAssertTrue(app.staticTexts["قارئ بلا حساب"].waitForExistence(timeout: 5))
        app.buttons["dock.today"].tap()
        XCTAssertTrue(app.buttons["dock.focus"].isHittable)
    }

    @MainActor func testTimerCanOpenAndClose() {
        let app = launch()
        app.buttons["dock.focus"].tap()
        let close = app.buttons["focus.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        close.tap()
        XCTAssertTrue(app.buttons["dock.today"].waitForExistence(timeout: 5))
    }

    @MainActor func testReaderRemembersBookmarkWhenPagingAndRotating() {
        let app = launch(reader: true)
        let mark = app.buttons["reader.mark"]
        mark.tap()
        XCTAssertEqual(mark.label, "أزل الفاصل")
        app.buttons["reader.next"].tap()
        let controls = app.buttons["reader.controls"]
        XCTAssertTrue(controls.waitForExistence(timeout: 6))
        controls.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 6))
        XCTAssertEqual(mark.label, "احفظ فاصلًا")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let previous = app.buttons["reader.previous"]
        XCTAssertTrue(previous.waitForExistence(timeout: 8))
        previous.tap()
        XCTAssertTrue(controls.waitForExistence(timeout: 6))
        controls.tap()
        XCTAssertTrue(mark.waitForExistence(timeout: 6))
        XCTAssertEqual(mark.label, "أزل الفاصل")
        app.buttons["reader.close"].tap()
        XCTAssertTrue(app.buttons["dock.today"].waitForExistence(timeout: 6))
    }

    @MainActor func testLargeTypeAndRotation() {
        let app = launch(largeText: true)
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["dock.library"].waitForExistence(timeout: 8))
        app.buttons["dock.library"].tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 8))
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["dock.account"].waitForExistence(timeout: 8))
    }
}
