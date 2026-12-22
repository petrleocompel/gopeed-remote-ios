import Foundation
@testable import GopeedRemote
import XCTest

final class ServerProfileStoreTests: XCTestCase {
    private var suiteName = ""
    private var userDefaults: UserDefaults!
    private var keychain: InMemoryKeychainStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "cz.peelco.gopeed-remote.tests.\(UUID().uuidString)"
        userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        keychain = InMemoryKeychainStore()
    }

    override func tearDown() {
        userDefaults.removePersistentDomain(forName: suiteName)
        keychain.clear()
        super.tearDown()
    }

    func testSaveProfileStoresMetadataInUserDefaultsAndTokenOnlyInKeychain() throws {
        let secretToken = "test-token-123"
        let store = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)

        let saved = try store.saveProfile(
            ServerProfile(name: "Lab Gopeed", hostURLString: "http://gopeed.test:9999/"),
            apiKey: secretToken,
            makeActive: true
        )

        XCTAssertEqual(saved.hostURLString, "http://gopeed.test:9999")
        XCTAssertEqual(saved.name, "Lab Gopeed")
        XCTAssertEqual(store.activeProfileID, saved.id)
        XCTAssertEqual(store.apiKey(for: saved.id), secretToken)
        XCTAssertEqual(try keychain.loadToken(for: saved.id.uuidString), secretToken)

        let rawData = try XCTUnwrap(userDefaults.data(forKey: "cz.peelco.gopeed-remote.serverProfiles"))
        let serializedProfiles = try XCTUnwrap(String(data: rawData, encoding: .utf8))
        XCTAssertTrue(serializedProfiles.contains("http://gopeed.test:9999"))
        XCTAssertTrue(serializedProfiles.contains("Lab Gopeed"))
        XCTAssertFalse(serializedProfiles.contains(secretToken))

        let persistentDomain = userDefaults.persistentDomain(forName: suiteName) ?? [:]
        for value in persistentDomain.values {
            if let dataValue = value as? Data, let decodedString = String(data: dataValue, encoding: .utf8) {
                XCTAssertFalse(decodedString.contains(secretToken))
            } else if let stringValue = value as? String {
                XCTAssertFalse(stringValue.contains(secretToken))
            }
        }

        let reloaded = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)
        XCTAssertEqual(reloaded.profiles.count, 1)
        XCTAssertEqual(reloaded.activeProfile?.id, saved.id)
        XCTAssertEqual(reloaded.apiKey(for: saved.id), secretToken)
    }

    func testSwitchActiveProfileUpdateVersionAndDeleteRemovesKeychainToken() throws {
        let store = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)

        let first = try store.saveProfile(
            ServerProfile(name: "Primary", hostURLString: "http://primary.gopeed.test:9999"),
            apiKey: "token-primary",
            makeActive: true
        )
        let second = try store.saveProfile(
            ServerProfile(name: "Secondary", hostURLString: "https://secondary.gopeed.test:9999"),
            apiKey: "token-secondary",
            makeActive: false
        )

        XCTAssertEqual(store.activeProfileID, first.id)

        store.setActiveProfile(id: second.id)
        XCTAssertEqual(store.activeProfileID, second.id)

        store.updateLastKnownVersion("2.0.0", for: second.id)
        XCTAssertEqual(store.activeProfile?.lastKnownVersion, "2.0.0")

        let reloadedBeforeDelete = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)
        XCTAssertEqual(reloadedBeforeDelete.activeProfileID, second.id)
        XCTAssertEqual(reloadedBeforeDelete.activeProfile?.lastKnownVersion, "2.0.0")

        try store.deleteProfile(id: second.id)
        XCTAssertEqual(store.profiles.map(\.id), [first.id])
        XCTAssertEqual(store.activeProfileID, first.id)
        XCTAssertNil(try keychain.loadToken(for: second.id.uuidString))
        XCTAssertEqual(try keychain.loadToken(for: first.id.uuidString), "token-primary")

        store.setActiveProfile(id: nil)
        XCTAssertNil(store.activeProfileID)
        XCTAssertTrue(store.isDisconnected)

        let reloadedAfterDisconnect = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)
        XCTAssertEqual(reloadedAfterDisconnect.profiles.count, 1)
        XCTAssertTrue(reloadedAfterDisconnect.isDisconnected)
        XCTAssertNil(reloadedAfterDisconnect.activeProfileID)
        XCTAssertNil(reloadedAfterDisconnect.activeProfile)
    }
}

final class AppSessionTests: XCTestCase {
    private var suiteName = ""
    private var userDefaults: UserDefaults!
    private var keychain: InMemoryKeychainStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "cz.peelco.gopeed-remote.session-tests.\(UUID().uuidString)"
        userDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        keychain = InMemoryKeychainStore()
    }

    override func tearDown() {
        userDefaults.removePersistentDomain(forName: suiteName)
        keychain.clear()
        super.tearDown()
    }

    @MainActor
    private func makeSession(mockClient: MockGopeedAPIClient = MockGopeedAPIClient()) -> AppSession {
        let store = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)
        let session = AppSession(
            environment: AppEnvironment(arguments: [], environment: [:]),
            profileStore: store,
            userDefaults: userDefaults,
            clientFactory: { _, _ in mockClient }
        )
        session.pollingInterval = .manual
        return session
    }

    @MainActor
    func testConnectVerifiesServerInfoSavesProfileAndLoadsTasks() async throws {
        let session = makeSession()

        let info = try await session.connect(
            host: "http://gopeed.test:9999/",
            apiKey: "test-token-123",
            name: "Home Gopeed"
        )

        XCTAssertEqual(info.version, "2.0.0")
        XCTAssertEqual(session.serverInfo?.version, "2.0.0")
        XCTAssertTrue(session.isConnected)
        XCTAssertEqual(session.activeProfile?.name, "Home Gopeed")
        XCTAssertEqual(session.activeProfile?.hostURLString, "http://gopeed.test:9999")
        XCTAssertEqual(session.profileStore.profiles.count, 1)

        let savedID = try XCTUnwrap(session.activeProfile?.id)
        XCTAssertEqual(session.profileStore.apiKey(for: savedID), "test-token-123")
        XCTAssertEqual(session.tasks.count, 8)
    }

    @MainActor
    func testFilteringAndSearchQuery() async throws {
        let session = makeSession()
        _ = try await session.connect(host: "http://gopeed.test:9999", apiKey: "test-token-123", name: "Test")

        session.taskFilter = .active
        XCTAssertEqual(session.taskCount(for: .active), 3)
        XCTAssertEqual(session.filteredTasks.count, 3)
        XCTAssertTrue(session.filteredTasks.allSatisfy(\.status.isActive))

        session.taskFilter = .paused
        XCTAssertEqual(session.taskCount(for: .paused), 1)
        XCTAssertEqual(session.filteredTasks.map(\.id), ["mock-http-paused"])

        session.taskFilter = .completed
        XCTAssertEqual(session.taskCount(for: .completed), 3)
        XCTAssertTrue(session.filteredTasks.allSatisfy { $0.status == .done })

        session.taskFilter = .errors
        XCTAssertEqual(session.taskCount(for: .errors), 1)
        XCTAssertEqual(session.filteredTasks.map(\.id), ["mock-http-error"])

        session.taskFilter = .all
        XCTAssertEqual(session.taskCount(for: .all), 8)
        XCTAssertEqual(session.filteredTasks.count, 8)

        session.searchQuery = "POSTGRESQL"
        XCTAssertEqual(session.filteredTasks.map(\.id), ["mock-http-done-2"])

        session.searchQuery = "magnet:?xt="
        XCTAssertEqual(Set(session.filteredTasks.map(\.id)), ["mock-bt-running", "mock-bt-done"])
    }

    @MainActor
    func testSortingOptions() async throws {
        let session = makeSession()
        _ = try await session.connect(host: "http://gopeed.test:9999", apiKey: "test-token-123", name: "Test")
        session.taskFilter = .all

        session.taskSort = .newestFirst
        let newestDates = session.filteredTasks.map(\.createdAt)
        XCTAssertEqual(newestDates, newestDates.sorted(by: >))

        session.taskSort = .nameAscending
        let names = session.filteredTasks.map(\.displayName)
        let sortedNames = names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        XCTAssertEqual(names, sortedNames)

        session.taskSort = .sizeDescending
        let sizes = session.filteredTasks.map(\.totalSize)
        XCTAssertEqual(sizes, sizes.sorted(by: >))

        session.taskSort = .speedDescending
        let speeds = session.filteredTasks.map(\.progress.speed)
        XCTAssertEqual(speeds, speeds.sorted(by: >))
    }

    @MainActor
    func testPauseContinueDeleteAndDisconnectClearStateCleanly() async throws {
        let session = makeSession()
        _ = try await session.connect(host: "http://gopeed.test:9999", apiKey: "test-token-123", name: "Test")
        await session.refreshExtensions()
        await session.refreshConfig()

        let runningTask = try XCTUnwrap(session.tasks.first { $0.id == "mock-http-running" })
        await session.pauseTask(runningTask)
        let pausedTask = try XCTUnwrap(session.tasks.first { $0.id == "mock-http-running" })
        XCTAssertEqual(pausedTask.status, .pause)
        XCTAssertEqual(pausedTask.progress.speed, 0)

        await session.continueTask(pausedTask)
        let resumedTask = try XCTUnwrap(session.tasks.first { $0.id == "mock-http-running" })
        XCTAssertEqual(resumedTask.status, .running)
        XCTAssertGreaterThan(resumedTask.progress.speed, 0)

        let errorTask = try XCTUnwrap(session.tasks.first { $0.id == "mock-http-error" })
        session.selectedTaskID = errorTask.id
        await session.deleteTask(errorTask, force: true)
        XCTAssertFalse(session.tasks.contains { $0.id == "mock-http-error" })
        XCTAssertNil(session.selectedTaskID)

        session.disconnect()
        XCTAssertFalse(session.isConnected)
        XCTAssertNil(session.client)
        XCTAssertNil(session.activeProfile)
        XCTAssertNil(session.serverInfo)
        XCTAssertTrue(session.tasks.isEmpty)
        XCTAssertTrue(session.extensions.isEmpty)
        XCTAssertNil(session.serverConfig)
        XCTAssertNil(session.selectedTaskID)
        XCTAssertNil(session.profileStore.activeProfileID)
        XCTAssertTrue(session.profileStore.isDisconnected)

        let reloadedStore = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)
        XCTAssertTrue(reloadedStore.isDisconnected)
        XCTAssertNil(reloadedStore.activeProfile)
        XCTAssertNil(reloadedStore.activeProfileID)
    }

    @MainActor
    func testServerSwitchClearsConfigAndRejectsStaleGenerationSave() async throws {
        let clientA = PutConfigSpyClient()
        let clientB = PutConfigSpyClient()
        let store = ServerProfileStore(userDefaults: userDefaults, keychain: keychain)
        let session = AppSession(
            environment: AppEnvironment(arguments: [], environment: [:]),
            profileStore: store,
            userDefaults: userDefaults,
            clientFactory: { url, _ in
                url.host == "server-b.gopeed.test" ? clientB : clientA
            }
        )
        session.pollingInterval = .manual

        _ = try await session.connect(host: "http://server-a.gopeed.test:9999", apiKey: "token-a", name: "Server A")
        let genA = session.connectionGeneration
        await session.refreshConfig()
        let baselineA = try XCTUnwrap(session.serverConfig)
        var draftA = baselineA
        draftA.maxRunning = 99

        _ = try await session.connect(host: "http://server-b.gopeed.test:9999", apiKey: "token-b", name: "Server B")
        XCTAssertGreaterThan(session.connectionGeneration, genA)
        XCTAssertNil(session.serverConfig)

        do {
            _ = try await session.saveConfigChanges(draft: draftA, baseline: baselineA, expectedGeneration: genA)
            XCTFail("Expected stale generation save to be rejected")
        } catch let error as GopeedAPIError {
            XCTAssertEqual(error, .cancelled)
        }

        let putCountA = await clientA.putConfigCallCount
        let putCountB = await clientB.putConfigCallCount
        XCTAssertEqual(putCountA, 0)
        XCTAssertEqual(putCountB, 0)
        let configB = try await clientB.getConfig()
        XCTAssertNotEqual(configB.maxRunning, 99)
    }
}

private actor PutConfigSpyClient: GopeedAPIClientProtocol {
    private let wrapped = MockGopeedAPIClient()
    private(set) var putConfigCallCount = 0

    func getServerInfo() async throws -> ServerInfo { try await wrapped.getServerInfo() }
    func resolve(_ request: ResolveRequest) async throws -> ResolveResult { try await wrapped.resolve(request) }
    func createTask(_ request: CreateTaskWithResolve) async throws -> String { try await wrapped.createTask(request) }
    func createTask(_ request: CreateTaskWithRequest) async throws -> String { try await wrapped.createTask(request) }
    func createTaskBatch(_ request: CreateTaskBatchRequest) async throws -> BatchCreateResponse { try await wrapped.createTaskBatch(request) }
    func getTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus]) async throws -> [GopeedTask] {
        try await wrapped.getTasks(ids: ids, statuses: statuses, notStatuses: notStatuses)
    }
    func getTask(id: String) async throws -> GopeedTask { try await wrapped.getTask(id: id) }
    func patchTask(id: String, request: PatchTaskRequest) async throws { try await wrapped.patchTask(id: id, request: request) }
    func deleteTask(id: String, force: Bool) async throws { try await wrapped.deleteTask(id: id, force: force) }
    func deleteTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus], force: Bool) async throws {
        try await wrapped.deleteTasks(ids: ids, statuses: statuses, notStatuses: notStatuses, force: force)
    }
    func pauseTask(id: String) async throws { try await wrapped.pauseTask(id: id) }
    func pauseTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus]) async throws {
        try await wrapped.pauseTasks(ids: ids, statuses: statuses, notStatuses: notStatuses)
    }
    func continueTask(id: String) async throws { try await wrapped.continueTask(id: id) }
    func continueTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus]) async throws {
        try await wrapped.continueTasks(ids: ids, statuses: statuses, notStatuses: notStatuses)
    }
    func getTaskStats(id: String) async throws -> TaskBtStats { try await wrapped.getTaskStats(id: id) }
    func getConfig() async throws -> DownloaderStoreConfig { try await wrapped.getConfig() }
    func putConfig(_ config: DownloaderStoreConfig) async throws {
        putConfigCallCount += 1
        try await wrapped.putConfig(config)
    }
    func getExtensions() async throws -> [GopeedExtension] { try await wrapped.getExtensions() }
    func getExtension(identity: String) async throws -> GopeedExtension { try await wrapped.getExtension(identity: identity) }
    func installExtension(_ request: InstallExtensionRequest) async throws -> String { try await wrapped.installExtension(request) }
    func deleteExtension(identity: String) async throws { try await wrapped.deleteExtension(identity: identity) }
    func updateExtensionSettings(identity: String, request: UpdateExtensionSettingsRequest) async throws {
        try await wrapped.updateExtensionSettings(identity: identity, request: request)
    }
    func switchExtension(identity: String, enabled: Bool) async throws { try await wrapped.switchExtension(identity: identity, enabled: enabled) }
    func checkExtensionUpdate(identity: String) async throws -> UpdateCheckExtensionResponse {
        try await wrapped.checkExtensionUpdate(identity: identity)
    }
    func updateExtension(identity: String) async throws { try await wrapped.updateExtension(identity: identity) }
}
