import XCTest

#if os(iOS)
final class Pulse224UITests: XCTestCase {
    @MainActor
    func testDemoLeggeIlPDFEAggiungeUnaProposta() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--lia-ui-test", "-role.v1", "paziente", "-onboardingDone.v1", "YES"]
        app.launch()

        let upload = app.buttons["today.import"]
        XCTAssertTrue(upload.waitForExistence(timeout: 8))
        if !upload.isHittable { app.swipeUp() }
        upload.tap()

        let example = app.buttons["document.example"]
        XCTAssertTrue(example.waitForExistence(timeout: 5))
        example.tap()
        XCTAssertTrue(app.descendants(matching: .any)["document.review"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Visita già in agenda"].exists)

        let addTask = app.buttons.matching(identifier: "document.addProposal").firstMatch
        if !addTask.isHittable { app.swipeUp() }
        XCTAssertTrue(addTask.isHittable)
        addTask.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "document.proposalAdded").firstMatch.exists)
    }
}
#endif
