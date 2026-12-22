import XCTest

final class ScreenshotsUITests: XCTestCase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
    }

    @MainActor
    func test01TasksScreen() {
        let app = launchForSnapshot(extraArguments: [])
        let tasksList = element(in: app, identifier: "tasksList")
        XCTAssertTrue(tasksList.waitForExistence(timeout: 10), "Tasks list should appear")
        snapshot("01-Tasks")
    }

    @MainActor
    func test02AddTaskScreen() {
        let app = launchForSnapshot(extraArguments: [])
        let tasksList = element(in: app, identifier: "tasksList")
        XCTAssertTrue(tasksList.waitForExistence(timeout: 10), "Tasks list should appear")

        let addTaskButton = button(in: app, identifier: "addTaskButton")
        XCTAssertTrue(addTaskButton.waitForExistence(timeout: 5), "Add Task button should exist")
        addTaskButton.tap()

        let addTaskUrlField = element(in: app, identifier: "addTaskUrlField")
        XCTAssertTrue(addTaskUrlField.waitForExistence(timeout: 5), "Add Task sheet should appear before screenshot")
        snapshot("02-AddTask")
    }

    @MainActor
    func test03ExtensionsScreen() {
        let app = launchForSnapshot(extraArguments: [])
        let tasksList = element(in: app, identifier: "tasksList")
        XCTAssertTrue(tasksList.waitForExistence(timeout: 10), "Tasks list should appear")

        navigate(in: app, tabID: "tab_extensions", sidebarID: "sidebar_extensions", fallbackTitle: "Extensions")
        let extensionsList = element(in: app, identifier: "extensionsList")
        XCTAssertTrue(extensionsList.waitForExistence(timeout: 8), "Extensions list should appear")
        snapshot("03-Extensions")
    }

    @MainActor
    func test04ConfigScreen() {
        let app = launchForSnapshot(extraArguments: [])
        let tasksList = element(in: app, identifier: "tasksList")
        XCTAssertTrue(tasksList.waitForExistence(timeout: 10), "Tasks list should appear")

        navigate(in: app, tabID: "tab_config", sidebarID: "sidebar_config", fallbackTitle: "Config")
        let serverConfigForm = element(in: app, identifier: "serverConfigForm")
        XCTAssertTrue(serverConfigForm.waitForExistence(timeout: 8), "Server config form should appear")
        snapshot("04-Config")
    }

    @MainActor
    func test05ConnectScreen() {
        let app = launchForSnapshot(extraArguments: ["-showConnectScreen", "1"])
        let hostField = element(in: app, identifier: "connectHostField")
        XCTAssertTrue(hostField.waitForExistence(timeout: 10), "Connect screen should appear")
        snapshot("05-Connect")
    }

    // MARK: - Helpers

    @MainActor
    private func launchForSnapshot(extraArguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-snapshotMode", "1"] + extraArguments
        setupSnapshot(app)
        app.launch()
        return app
    }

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
