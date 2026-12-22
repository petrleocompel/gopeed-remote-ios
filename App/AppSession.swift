// swiftlint:disable file_length
import Foundation
import Observation
import SwiftUI

/// Central observable session managing server authentication, live polling, and remote state.
@Observable
@MainActor
public final class AppSession {
    private static let pollingIntervalKey = "cz.peelco.gopeed-remote.pollingInterval"

    public let environment: AppEnvironment
    public let profileStore: ServerProfileStore
    private let userDefaults: UserDefaults
    private let clientFactory: GopeedClientFactory

    // MARK: - Connection State
    public private(set) var client: (any GopeedAPIClientProtocol)?
    public private(set) var activeProfile: ServerProfile?
    public internal(set) var serverInfo: ServerInfo?
    public private(set) var isConnecting: Bool = false
    public private(set) var isRestoringSession: Bool = false
    public var connectionError: String?
    public private(set) var connectionGeneration: UInt64 = 0

    @ObservationIgnored private var connectAttemptGeneration: UInt64 = 0
    @ObservationIgnored private var tasksRefreshGeneration: UInt64 = 0
    @ObservationIgnored private var latestAppliedTasksRefreshGeneration: UInt64 = 0
    @ObservationIgnored private var activeTasksLoadingCount: Int = 0
    @ObservationIgnored private var activeExtensionsLoadingCount: Int = 0
    @ObservationIgnored private var activeConfigLoadingCount: Int = 0

    public var isConnected: Bool {
        client != nil && activeProfile != nil
    }

    // MARK: - Navigation & Filter State
    public var selectedSection: AppSection? = .tasks(.active)
    public var taskFilter: TaskFilter = .active {
        didSet {
            if oldValue != taskFilter {
                recomputeDerivedTaskState()
            }
        }
    }
    public var taskSort: TaskSortOption = .newestFirst {
        didSet {
            if oldValue != taskSort {
                recomputeDerivedTaskState()
            }
        }
    }
    public var searchQuery: String = "" {
        didSet {
            if oldValue != searchQuery {
                recomputeDerivedTaskState()
            }
        }
    }
    public var selectedTaskID: String?
    public var isPresentingAddTask: Bool = false
    public var isPresentingServerManager: Bool = false

    // MARK: - Tasks State
    public internal(set) var tasks: [GopeedTask] = [] {
        didSet {
            recomputeDerivedTaskState()
        }
    }
    public private(set) var filteredTasks: [GopeedTask] = []
    public private(set) var totalDownloadSpeed: Int64 = 0
    public private(set) var totalUploadSpeed: Int64 = 0
    private var countsByFilter: [TaskFilter: Int] = [:]

    public internal(set) var isLoadingTasks: Bool = false
    public internal(set) var tasksError: String?
    public internal(set) var lastUpdatedAt: Date?
    public var actionBannerMessage: String?

    // MARK: - Extensions & Config State
    public internal(set) var extensions: [GopeedExtension] = []
    public internal(set) var isLoadingExtensions: Bool = false
    public internal(set) var extensionsError: String?

    public internal(set) var serverConfig: DownloaderStoreConfig?
    public internal(set) var isLoadingConfig: Bool = false
    public internal(set) var configError: String?

    // MARK: - Polling State
    public var pollingInterval: PollingInterval {
        didSet {
            userDefaults.set(pollingInterval.rawValue, forKey: Self.pollingIntervalKey)
            restartPollingIfNeeded()
        }
    }

    private var pollingTask: Task<Void, Never>?
    private var isSceneActive: Bool = true
    private var hasRestoredLaunchSession: Bool = false

    public init(
        environment: AppEnvironment = AppEnvironment(),
        profileStore: ServerProfileStore? = nil,
        userDefaults: UserDefaults = .standard,
        clientFactory: GopeedClientFactory? = nil
    ) {
        self.environment = environment
        self.userDefaults = userDefaults

        if let profileStore {
            self.profileStore = profileStore
        } else if environment.isSnapshotMode {
            let suiteName = "cz.peelco.gopeed-remote.snapshot.\(UUID().uuidString)"
            let snapshotDefaults = UserDefaults(suiteName: suiteName) ?? userDefaults
            self.profileStore = ServerProfileStore(
                userDefaults: snapshotDefaults,
                keychain: InMemoryKeychainStore()
            )
        } else {
            self.profileStore = ServerProfileStore(userDefaults: userDefaults)
        }

        if let clientFactory {
            self.clientFactory = clientFactory
        } else if environment.isSnapshotMode {
            let sharedMock = MockGopeedAPIClient()
            self.clientFactory = { _, _ in sharedMock }
        } else {
            self.clientFactory = { url, token in
                URLSessionGopeedAPIClient(baseURL: url, apiToken: token)
            }
        }

        if let savedRaw = userDefaults.object(forKey: Self.pollingIntervalKey) as? Int,
           let savedInterval = PollingInterval(rawValue: savedRaw) {
            self.pollingInterval = savedInterval
        } else {
            self.pollingInterval = .balanced
        }
    }
}

// MARK: - Lifecycle & Session Restoration

extension AppSession {
    public func restoreSessionOnLaunchIfNeeded() async {
        guard !hasRestoredLaunchSession else { return }
        hasRestoredLaunchSession = true

        if environment.isSnapshotMode {
            await configureSnapshotSession()
            return
        }

        if let host = environment.launchHostURL {
            do {
                _ = try await connect(
                    host: host,
                    apiKey: environment.launchAPIKey ?? "",
                    name: nil,
                    existingProfileID: nil
                )
                return
            } catch {
                connectionError = error.localizedDescription
                return
            }
        }

        guard let saved = profileStore.activeProfile else { return }
        isRestoringSession = true
        defer { isRestoringSession = false }

        do {
            try await connectToSavedProfile(saved)
        } catch {
            connectionError = error.localizedDescription
        }
    }

    private func configureSnapshotSession() async {
        let demoProfile = ServerProfile(
            name: "Home NAS Gopeed",
            hostURLString: "https://gopeed.home.example:9999",
            lastKnownVersion: "2.0.0"
        )
        let saved = (try? profileStore.saveProfile(demoProfile, apiKey: "snapshot-demo-token", makeActive: true)) ?? demoProfile

        if environment.showConnectScreenOnLaunch {
            activeProfile = nil
            client = nil
            return
        }

        guard let url = saved.normalizedURL else { return }
        let mockClient = clientFactory(url, "snapshot-demo-token")
        connectionGeneration &+= 1
        clearRemoteDataState()
        self.client = mockClient
        self.activeProfile = saved
        self.serverInfo = try? await mockClient.getServerInfo()
        await refreshTasks()
        await refreshExtensions()
        await refreshConfig()
        if selectedTaskID == nil {
            selectedTaskID = filteredTasks.first?.id ?? tasks.first?.id
        }
    }

    public func handleScenePhaseChange(_ phase: ScenePhase) {
        isSceneActive = (phase == .active)
        if isSceneActive {
            restartPollingIfNeeded()
        } else {
            stopPolling()
        }
    }

    // MARK: - Connection & Authentication

    @discardableResult
    public func connect(
        host: String,
        apiKey: String,
        name: String? = nil,
        existingProfileID: UUID? = nil
    ) async throws -> ServerInfo {
        connectAttemptGeneration &+= 1
        let attempt = connectAttemptGeneration
        isConnecting = true
        connectionError = nil
        defer {
            if attempt == connectAttemptGeneration {
                isConnecting = false
            }
        }

        let normalizedURL = try normalizeHostForConnect(host, attempt: attempt)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidateClient = clientFactory(normalizedURL, trimmedKey.isEmpty ? nil : trimmedKey)

        do {
            let info = try await candidateClient.getServerInfo()
            guard attempt == connectAttemptGeneration else {
                return info
            }

            let saved = try persistConnectedProfile(
                normalizedURL: normalizedURL,
                trimmedKey: trimmedKey,
                name: name,
                existingProfileID: existingProfileID,
                version: info.version
            )
            let committedGeneration = commitConnection(
                client: candidateClient,
                profile: saved,
                serverInfo: info
            )

            await refreshTasks()
            guard committedGeneration == connectionGeneration else {
                return info
            }
            if taskCount(for: .active) == 0, !tasks.isEmpty {
                taskFilter = .all
                selectedSection = .tasks(.all)
            }
            restartPollingIfNeeded()
            return info
        } catch {
            if attempt == connectAttemptGeneration {
                connectionError = error.localizedDescription
            }
            throw error
        }
    }

    public func connectToSavedProfile(_ profile: ServerProfile) async throws {
        let key: String
        do {
            key = try profileStore.loadAPIKey(for: profile.id) ?? ""
        } catch {
            connectionError = error.localizedDescription
            throw error
        }
        _ = try await connect(
            host: profile.hostURLString,
            apiKey: key,
            name: profile.name,
            existingProfileID: profile.id
        )
    }

    public func testConnection(host: String, apiKey: String) async throws -> ServerInfo {
        let normalizedURL = try HostURLNormalizer.normalize(host)
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidateClient = clientFactory(normalizedURL, trimmedKey.isEmpty ? nil : trimmedKey)
        return try await candidateClient.getServerInfo()
    }

    public func disconnect() {
        connectAttemptGeneration &+= 1
        connectionGeneration &+= 1
        stopPolling()
        isConnecting = false
        resetLoadingStates()
        client = nil
        activeProfile = nil
        serverInfo = nil
        connectionError = nil
        clearRemoteDataState()
        profileStore.setActiveProfile(id: nil)
    }

    public func deleteSavedProfile(_ profile: ServerProfile) {
        let wasActive = (activeProfile?.id == profile.id)
        do {
            try profileStore.deleteProfile(id: profile.id)
            if wasActive {
                disconnect()
            }
        } catch {
            connectionError = error.localizedDescription
        }
    }

    // MARK: - Polling

    public func restartPollingIfNeeded() {
        stopPolling()
        guard isConnected, isSceneActive, !environment.isSnapshotMode else { return }
        guard let intervalNs = pollingInterval.nanoseconds else { return }

        pollingTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: intervalNs)
                } catch {
                    break
                }
                guard let self, !Task.isCancelled, self.isConnected, self.isSceneActive else { break }
                await self.refreshTasks(silent: true)
            }
        }
    }

    public func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }
}

// MARK: - Internal Generation & Loading Helpers

extension AppSession {
    var hasActivePollingTask: Bool {
        pollingTask != nil
    }

    func nextTasksRefreshGeneration() -> UInt64 {
        tasksRefreshGeneration &+= 1
        return tasksRefreshGeneration
    }

    func isTasksRefreshCurrent(_ refreshGeneration: UInt64) -> Bool {
        refreshGeneration >= latestAppliedTasksRefreshGeneration
    }

    func markTasksRefreshApplied(_ refreshGeneration: UInt64) {
        if refreshGeneration > latestAppliedTasksRefreshGeneration {
            latestAppliedTasksRefreshGeneration = refreshGeneration
        }
    }

    func beginTasksLoading() {
        activeTasksLoadingCount += 1
        isLoadingTasks = true
    }

    func endTasksLoading(for generation: UInt64) {
        guard generation == connectionGeneration else { return }
        activeTasksLoadingCount = max(0, activeTasksLoadingCount - 1)
        isLoadingTasks = activeTasksLoadingCount > 0
    }

    func beginExtensionsLoading() {
        activeExtensionsLoadingCount += 1
        isLoadingExtensions = true
    }

    func endExtensionsLoading(for generation: UInt64) {
        guard generation == connectionGeneration else { return }
        activeExtensionsLoadingCount = max(0, activeExtensionsLoadingCount - 1)
        isLoadingExtensions = activeExtensionsLoadingCount > 0
    }

    func beginConfigLoading() {
        activeConfigLoadingCount += 1
        isLoadingConfig = true
    }

    func endConfigLoading(for generation: UInt64) {
        guard generation == connectionGeneration else { return }
        activeConfigLoadingCount = max(0, activeConfigLoadingCount - 1)
        isLoadingConfig = activeConfigLoadingCount > 0
    }

    private func normalizeHostForConnect(_ host: String, attempt: UInt64) throws -> URL {
        do {
            return try HostURLNormalizer.normalize(host)
        } catch {
            if attempt == connectAttemptGeneration {
                connectionError = error.localizedDescription
            }
            throw error
        }
    }

    private func persistConnectedProfile(
        normalizedURL: URL,
        trimmedKey: String,
        name: String?,
        existingProfileID: UUID?,
        version: String
    ) throws -> ServerProfile {
        let existing = existingProfileID.flatMap { id in profileStore.profiles.first { $0.id == id } }
        let profile = ServerProfile(
            id: existing?.id ?? UUID(),
            name: name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? existing?.name ?? "",
            hostURLString: normalizedURL.absoluteString,
            lastKnownVersion: version,
            createdAt: existing?.createdAt ?? Date()
        )
        return try profileStore.saveProfile(profile, apiKey: trimmedKey, makeActive: true)
    }

    private func commitConnection(
        client candidateClient: any GopeedAPIClientProtocol,
        profile saved: ServerProfile,
        serverInfo info: ServerInfo
    ) -> UInt64 {
        connectionGeneration &+= 1
        stopPolling()
        resetLoadingStates()
        clearRemoteDataState()
        self.client = candidateClient
        self.activeProfile = saved
        self.serverInfo = info
        self.connectionError = nil
        return connectionGeneration
    }

    private func resetLoadingStates() {
        activeTasksLoadingCount = 0
        activeExtensionsLoadingCount = 0
        activeConfigLoadingCount = 0
        isLoadingTasks = false
        isLoadingExtensions = false
        isLoadingConfig = false
    }

    private func clearRemoteDataState() {
        tasks = []
        extensions = []
        serverConfig = nil
        selectedTaskID = nil
        tasksError = nil
        extensionsError = nil
        configError = nil
        lastUpdatedAt = nil
    }
}

// MARK: - Derived Task Metrics

extension AppSession {
    public func taskCount(for filter: TaskFilter) -> Int {
        countsByFilter[filter] ?? 0
    }

    public var selectedTask: GopeedTask? {
        guard let selectedTaskID else { return nil }
        return tasks.first { $0.id == selectedTaskID }
    }

    private func recomputeDerivedTaskState() {
        let metrics = computeTaskMetrics()
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matched = filterTasks(lowercasedQuery: trimmedQuery)
        let sorted = sortTasks(matched, by: taskSort)

        if totalDownloadSpeed != metrics.downloadSpeed {
            totalDownloadSpeed = metrics.downloadSpeed
        }
        if totalUploadSpeed != metrics.uploadSpeed {
            totalUploadSpeed = metrics.uploadSpeed
        }
        if countsByFilter != metrics.counts {
            countsByFilter = metrics.counts
        }
        if filteredTasks != sorted {
            filteredTasks = sorted
        }
    }

    private struct DerivedTaskMetrics {
        let downloadSpeed: Int64
        let uploadSpeed: Int64
        let counts: [TaskFilter: Int]
    }

    private func computeTaskMetrics() -> DerivedTaskMetrics {
        var downloadSpeed: Int64 = 0
        var uploadSpeed: Int64 = 0
        var activeCount = 0
        var pausedCount = 0
        var completedCount = 0
        var errorCount = 0

        for task in tasks {
            if task.status == .running {
                downloadSpeed += task.progress.speed
            }
            if task.status == .running || task.uploading {
                uploadSpeed += task.progress.uploadSpeed
            }
            switch task.status {
            case .ready, .running, .wait: activeCount += 1
            case .pause: pausedCount += 1
            case .done: completedCount += 1
            case .error: errorCount += 1
            }
        }

        return DerivedTaskMetrics(
            downloadSpeed: downloadSpeed,
            uploadSpeed: uploadSpeed,
            counts: [
                .all: tasks.count,
                .active: activeCount,
                .paused: pausedCount,
                .completed: completedCount,
                .errors: errorCount
            ]
        )
    }

    private func filterTasks(lowercasedQuery: String) -> [GopeedTask] {
        tasks.filter { task in
            guard taskFilter.matches(task) else { return false }
            if lowercasedQuery.isEmpty { return true }
            return matchesSearchQuery(task, lowercasedQuery: lowercasedQuery)
        }
    }

    private func matchesSearchQuery(_ task: GopeedTask, lowercasedQuery: String) -> Bool {
        if task.displayName.lowercased().contains(lowercasedQuery) { return true }
        if task.meta.req.url.lowercased().contains(lowercasedQuery) { return true }
        if let rawUrl = task.meta.req.rawUrl?.lowercased(), rawUrl.contains(lowercasedQuery) { return true }
        return false
    }

    private func sortTasks(_ tasksToSort: [GopeedTask], by sortOption: TaskSortOption) -> [GopeedTask] {
        switch sortOption {
        case .newestFirst:
            return tasksToSort.sorted { $0.createdAt > $1.createdAt }
        case .oldestFirst:
            return tasksToSort.sorted { $0.createdAt < $1.createdAt }
        case .nameAscending:
            return tasksToSort
                .map { (task: $0, sortName: $0.displayName) }
                .sorted { $0.sortName.localizedCaseInsensitiveCompare($1.sortName) == .orderedAscending }
                .map(\.task)
        case .sizeDescending:
            return tasksToSort.sorted { $0.totalSize > $1.totalSize }
        case .speedDescending:
            return tasksToSort.sorted { lhs, rhs in
                if lhs.progress.speed != rhs.progress.speed {
                    return lhs.progress.speed > rhs.progress.speed
                }
                return lhs.createdAt > rhs.createdAt
            }
        case .progressDescending:
            return tasksToSort.sorted { lhs, rhs in
                if lhs.fractionCompleted != rhs.fractionCompleted {
                    return lhs.fractionCompleted > rhs.fractionCompleted
                }
                return lhs.createdAt > rhs.createdAt
            }
        }
    }
}
