import XCTest

@MainActor
final class DufapClientUITests: XCTestCase {
    func testEditingAndReplacingRoutePreservesParentState() {
        let app = launch()
        let draft = app.textFields["draft"]
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        draft.tap()
        draft.typeText("maple\n")
        expect("Draft maple", in: app)

        tap("open", in: app)
        expect("Item 1", in: app)
        tap("replace", in: app)
        expect("Item 2", in: app)
        tap("close", in: app)

        expect("Draft maple", in: app)
        XCTAssertEqual(app.textFields["draft"].value as? String, "maple")
    }

    func testLateRefreshCannotOverwriteNewerResult() {
        let app = launch()
        tap("open", in: app)
        tap("start-A", in: app)
        // A reply button appears only after the corresponding continuation is installed.
        XCTAssertTrue(app.buttons["reply-A"].waitForExistence(timeout: 5))
        tap("start-B", in: app)
        tap("reply-B", in: app)
        expect("Result B", in: app)

        tap("reply-A", in: app)
        expect("Discarded A", in: app)
        expect("Result B", in: app)
        XCTAssertTrue(app.buttons["start-A"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["start-B"].waitForExistence(timeout: 5))
    }

    func testLeavingDetailCancelsPendingRefresh() {
        let app = launch()
        tap("open", in: app)
        tap("start-A", in: app)
        XCTAssertTrue(app.buttons["reply-A"].waitForExistence(timeout: 5))

        tap("close", in: app)

        XCTAssertTrue(app.buttons["open"].waitForExistence(timeout: 5))
        expect("Discarded A", in: app)
        expect("Result none", in: app)
        tap("open", in: app)
        XCTAssertTrue(app.buttons["start-A"].waitForExistence(timeout: 5))
    }

    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        return app
    }

    private func tap(
        _ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing button \(id)", file: file, line: line)
        button.tap()
    }

    private func expect(
        _ text: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5), text, file: file, line: line)
    }
}
