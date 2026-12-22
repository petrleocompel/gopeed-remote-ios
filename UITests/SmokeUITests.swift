import XCTest

final class SmokeUITests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    @MainActor
    func testSnapshotModeTasksAndNavigation() {
        let app = XCUIApplication()
        app.launchArguments = ["-snapshotMode", "1"]
        app.launch()

        let tasksList = element(in: app, identifier: "tasksList")
        XCTAssertTrue(tasksList.waitForExistence(timeout: 10), "Tasks list should appear in snapshot mode")

        let firstTaskRowVisible = tasksList.cells.firstMatch.waitForExistence(timeout: 5)
            || app.staticTexts["ubuntu-24.04.2-desktop-arm64.iso"].waitForExistence(timeout: 5)
        XCTAssertTrue(firstTaskRowVisible, "Snapshot fixture task rows should be displayed")

        let addTaskButton = button(in: app, identifier: "addTaskButton")
        XCTAssertTrue(addTaskButton.waitForExistence(timeout: 5), "Add Task button should exist")
        addTaskButton.tap()

        let addTaskUrlField = element(in: app, identifier: "addTaskUrlField")
        XCTAssertTrue(addTaskUrlField.waitForExistence(timeout: 5), "Add Task sheet should appear")

        dismissAddTaskSheet(in: app)
        XCTAssertTrue(
            addTaskUrlField.waitForNonExistence(timeout: 5),
            "Add Task sheet should dismiss completely"
        )
        XCTAssertTrue(tasksList.waitForExistence(timeout: 5), "Tasks list should be visible after dismissing Add Task")

        navigate(in: app, tabID: "tab_extensions", sidebarID: "sidebar_extensions", fallbackTitle: "Extensions")
        let extensionsList = element(in: app, identifier: "extensionsList")
        XCTAssertTrue(extensionsList.waitForExistence(timeout: 8), "Extensions list should appear")

        navigate(in: app, tabID: "tab_config", sidebarID: "sidebar_config", fallbackTitle: "Config")
        let serverConfigForm = element(in: app, identifier: "serverConfigForm")
        XCTAssertTrue(serverConfigForm.waitForExistence(timeout: 8), "Server config form should appear")

        navigate(in: app, tabID: "tab_server", sidebarID: "sidebar_server", fallbackTitle: "Server")
        let disconnectButton = element(in: app, identifier: "disconnectServerButton")
        if !disconnectButton.waitForExistence(timeout: 4) {
            app.swipeUp()
        }
        XCTAssertTrue(disconnectButton.waitForExistence(timeout: 6), "Disconnect server button should appear")
    }

    @MainActor
    func testConnectScreenSignInFlow() {
        let app = XCUIApplication()
        app.launchArguments = ["-snapshotMode", "1", "-showConnectScreen", "1"]
        app.launch()

        let hostField = textInput(in: app, identifier: "connectHostField", secure: false)
        let apiKeyField = textInput(in: app, identifier: "connectApiKeyField", secure: true)
        let submitButton = button(in: app, identifier: "connectSubmitButton")

        XCTAssertTrue(hostField.waitForExistence(timeout: 10), "Connect host field should exist")
        XCTAssertTrue(apiKeyField.waitForExistence(timeout: 5), "Connect API key field should exist")
        XCTAssertTrue(submitButton.waitForExistence(timeout: 5), "Connect submit button should exist")

        enterText("https://gopeed.demo.local:9999", into: hostField)
        enterText("demo-secret-token", into: apiKeyField)

        if !submitButton.isHittable {
            app.swipeUp()
        }
        submitButton.tap()

        let tasksList = element(in: app, identifier: "tasksList")
        XCTAssertTrue(tasksList.waitForExistence(timeout: 10), "Tasks list should appear after connecting")
    }

    // MARK: - Helpers

    private func element(in app: XCUIApplication, identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func button(in app: XCUIApplication, identifier: String) -> XCUIElement {
        let directButton = app.buttons[identifier].firstMatch
        if directButton.exists {
            return directButton
        }
        return app.descendants(matching: .any)[identifier].firstMatch
    }

    private func textInput(in app: XCUIApplication, identifier: String, secure: Bool) -> XCUIElement {
        if secure {
            let secureField = app.secureTextFields[identifier].firstMatch
            if secureField.exists {
                return secureField
            }
        }
        let textField = app.textFields[identifier].firstMatch
        if textField.exists {
            return textField
        }
        return app.descendants(matching: .any)[identifier].firstMatch
    }

    private func enterText(_ text: String, into field: XCUIElement) {
        field.tap()
        if let existing = field.value as? String, existing.hasPrefix("http") {
            let deleteSequence = String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count)
            field.typeText(deleteSequence)
        }
        field.typeText(text)
    }

    private func dismissAddTaskSheet(in app: XCUIApplication) {
        let cancelCandidates = [
            app.buttons["cancelAddTaskButton"].firstMatch,
            app.navigationBars.buttons["Cancel"].firstMatch,
            app.buttons["Cancel"].firstMatch,
            app.navigationBars.buttons["Close"].firstMatch,
            app.buttons["Close"].firstMatch
        ]
        for candidate in cancelCandidates where candidate.waitForExistence(timeout: 1.5) && candidate.isHittable {
            candidate.tap()
            return
        }
        app.swipeDown()
    }

    private func navigate(
        in app: XCUIApplication,
        tabID: String,
        sidebarID: String,
        fallbackTitle: String
    ) {
        let sidebarItem = element(in: app, identifier: sidebarID)
        if sidebarItem.exists && sidebarItem.isHittable {
            sidebarItem.tap()
            return
        }

        let tabBarButton = app.tabBars.buttons[tabID].firstMatch
        if tabBarButton.exists && tabBarButton.isHittable {
            tabBarButton.tap()
            return
        }

        let tabAny = element(in: app, identifier: tabID)
        if tabAny.exists && tabAny.isHittable {
            tabAny.tap()
            return
        }

        let tabByTitle = app.tabBars.buttons[fallbackTitle].firstMatch
        if tabByTitle.exists && tabByTitle.isHittable {
            tabByTitle.tap()
            return
        }

        let sidebarToggleCandidates = [
            app.buttons["ToggleSidebar"].firstMatch,
            app.buttons["Show Sidebar"].firstMatch,
            app.navigationBars.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar'")).firstMatch
        ]
        for toggle in sidebarToggleCandidates where toggle.exists && toggle.isHittable {
            toggle.tap()
            if sidebarItem.waitForExistence(timeout: 3) {
                sidebarItem.tap()
                return
            }
        }

        if sidebarItem.waitForExistence(timeout: 3) {
            sidebarItem.tap()
        } else {
            let fallbackButton = app.buttons[fallbackTitle].firstMatch
            if fallbackButton.waitForExistence(timeout: 3) {
                fallbackButton.tap()
            }
        }
    }
}
