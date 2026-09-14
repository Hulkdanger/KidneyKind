import XCTest

/// End-to-end smoke test: sign in with an existing, already-confirmed account, log a fluid entry,
/// and confirm it shows up on the dashboard. Never creates an account.
final class SmokeTests: XCTestCase {
    // Credentials come from the environment so they never land in git (xcodebuild strips the TEST_RUNNER_ prefix).
    static let testEmail = ProcessInfo.processInfo.environment["KK_TEST_EMAIL"] ?? ""
    static let testPassword = ProcessInfo.processInfo.environment["KK_TEST_PASSWORD"] ?? ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        if Self.testEmail.isEmpty || Self.testPassword.isEmpty {
            throw XCTSkip("Set TEST_RUNNER_KK_TEST_EMAIL and TEST_RUNNER_KK_TEST_PASSWORD to run UI tests.")
        }
    }

    func testSignInLogAndSeeDashboard() throws {
        let app = XCUIApplication()
        app.launch()
        signOutIfSignedIn(app)
        signIn(app)

        let logTab = app.tabBars.buttons["Log"]
        XCTAssertTrue(logTab.waitForExistence(timeout: 20), "Expected the tab bar to appear after signing in.")
        sleep(1) // let the auth → tabs crossfade finish so the tap lands
        logTab.tap()

        // Element type differs by iOS version (TextField on 26, textView on 17/18): match by identifier only.
        let composer = app.descendants(matching: .any).matching(identifier: "log.composer").firstMatch
        if !composer.waitForExistence(timeout: 5) {
            logTab.tap()
        }
        if !composer.waitForExistence(timeout: 10) {
            let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KK_SHOTS"] ?? NSTemporaryDirectory())
            try? app.debugDescription.write(to: dir.appendingPathComponent("smoke-failure-tree.txt"), atomically: true, encoding: .utf8)
            try? app.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("smoke-failure.png"))
            XCTFail("Expected the log composer (tree + screenshot written to KK_SHOTS).")
        }
        sleep(1) // let the tab's entrance animations finish before tapping
        focus(composer, in: app)
        app.typeText("16 oz water")
        XCTAssertTrue(app.buttons["log.send"].waitForExistence(timeout: 5), "Expected the send button.")
        app.buttons["log.send"].tap()

        let entryPredicate = NSPredicate(format: "identifier BEGINSWITH 'log.entry.'")
        let entry = app.descendants(matching: .any).matching(entryPredicate).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "Expected a new log entry to appear.")

        dismissKeyboard(app)
        let todayTab = app.tabBars.buttons["Today"]
        if todayTab.isHittable {
            todayTab.tap()
        } else {
            // Keyboard still up: use the in-app shortcut, which also drops the composer's focus.
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Today so far'")).firstMatch.tap()
        }

        let fluidTotal = app.staticTexts["dashboard.total.fluid"]
        XCTAssertTrue(fluidTotal.waitForExistence(timeout: 10), "Expected today's fluid total to be visible.")

        XCTContext.runActivity(named: "Dashboard fluid total") { _ in
            print("dashboard.total.fluid label: \(fluidTotal.label)")
        }

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// The composer keeps focus after a send (by design), so the keyboard covers the tab bar. Drag the list to dismiss it.
    private func dismissKeyboard(_ app: XCUIApplication) {
        guard app.keyboards.count > 0 else { return }
        // Interactive dismissal: drag the list content down into the keyboard.
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.38))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97))
        start.press(forDuration: 0.15, thenDragTo: end)
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 3)
    }

    /// Taps a text field until it actually holds keyboard focus (SwiftUI can swallow a tap that lands mid-animation).
    private func focus(_ field: XCUIElement, in app: XCUIApplication) {
        for attempt in 0..<3 {
            field.tap()
            if app.keyboards.firstMatch.waitForExistence(timeout: 3) { return }
            if (field.value(forKey: "hasKeyboardFocus") as? Bool) == true { return }
            if attempt == 1 { field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        }
        XCTFail("The composer never took keyboard focus.")
    }

    // MARK: - Helpers

    /// Already signed in from a previous run: sign out to reach the auth screen.
    private func signOutIfSignedIn(_ app: XCUIApplication) {
        guard app.tabBars.buttons["Profile"].waitForExistence(timeout: 5) else { return }
        app.tabBars.buttons["Profile"].tap()
        let signOut = app.buttons["profile.signOut"]
        var scrollAttempts = 0
        while !signOut.isHittable && scrollAttempts < 6 {
            app.swipeUp()
            scrollAttempts += 1
        }
        XCTAssertTrue(signOut.waitForExistence(timeout: 5), "Expected a sign out button while already signed in.")
        signOut.tap()
        XCTAssertTrue(app.buttons["auth.submit"].waitForExistence(timeout: 10), "Expected the auth screen after signing out.")
    }

    /// Signs in with the existing, confirmed test account. Never creates an account.
    private func signIn(_ app: XCUIApplication) {
        let signInSegment = app.segmentedControls.buttons["Sign in"]
        if signInSegment.exists { signInSegment.tap() }

        let emailField = app.textFields["auth.email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 10), "Expected the email field.")
        emailField.tap()
        emailField.typeText(Self.testEmail)

        let passwordField = app.secureTextFields["auth.password"]
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5), "Expected the password field.")
        passwordField.tap()
        passwordField.typeText(Self.testPassword)

        app.buttons["auth.submit"].tap()
        dismissSavePasswordPrompt()
    }

    /// iOS offers to save the password after a successful sign-in. It is a system (SpringBoard) alert,
    /// so it blocks every tap until dismissed and never shows up in `app.alerts`.
    private func dismissSavePasswordPrompt() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Not Now", "Not now"] {
            let button = springboard.buttons[label]
            if button.waitForExistence(timeout: 4) {
                button.tap()
                return
            }
        }
    }

    // MARK: - Screenshot tour (for visual review; PNGs land in $TEST_RUNNER_KK_SHOTS)

    func testScreenshotTour() throws {
        let app = XCUIApplication()
        app.launch()
        let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["KK_SHOTS"] ?? NSTemporaryDirectory())
        func shot(_ name: String) {
            try? app.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
        }
        func settle(_ seconds: UInt32 = 2) { sleep(seconds) }

        if !app.tabBars.buttons["Today"].waitForExistence(timeout: 5) {
            settle(1)
            shot("00-auth")
            signIn(app)
        }
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 20), "Expected the tab bar.")
        settle(3)
        shot("01-today")
        app.swipeUp()
        settle(1)
        shot("01b-today-scrolled")

        app.tabBars.buttons["Log"].tap()
        settle()
        shot("02-log")
        try? app.debugDescription.write(to: dir.appendingPathComponent("log-tree.txt"), atomically: true, encoding: .utf8)
        let entry = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'log.entry.'")).firstMatch
        if entry.waitForExistence(timeout: 5) {
            entry.tap()
            settle(1)
            shot("02b-log-detail")
            app.swipeDown()
            settle(1)
            app.swipeDown()
            settle(1)
        }

        app.tabBars.buttons["Recipes"].tap()
        settle()
        shot("03-recipes")
        let field = app.textFields["recipes.ingredientField"]
        if field.waitForExistence(timeout: 3) {
            for ingredient in ["chicken", "rice", "bell pepper"] {
                focus(field, in: app)
                app.typeText(ingredient)
                app.buttons["recipes.add"].tap()
            }
            settle(1)
            shot("03b-recipes-ingredients")
            if app.buttons["recipes.generate"].waitForExistence(timeout: 3) {
                app.buttons["recipes.generate"].tap()
                settle(5)
                shot("03c-recipes-result")
            }
        }

        app.tabBars.buttons["Profile"].tap()
        settle()
        shot("04-profile")
        app.swipeUp()
        settle(1)
        shot("04b-profile-scrolled")
    }
}
