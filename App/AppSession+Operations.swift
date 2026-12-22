import Foundation

extension AppSession {
    // MARK: - Task Operations

    public func refreshTasks(silent: Bool = false) async {
        guard let client else { return }
        let generation = connectionGeneration
        let refreshGeneration = nextTasksRefreshGeneration()
        if !silent {
            beginTasksLoading()
        }
        defer {
            if !silent {
                endTasksLoading(for: generation)
            }
        }

        do {
            let fetched = try await client.getTasks()
            applyRefreshedTasks(fetched, generation: generation, refreshGeneration: refreshGeneration)
        } catch {
            handleTasksRefreshError(
                error,
                silent: silent,
                generation: generation,
                refreshGeneration: refreshGeneration
            )
        }
    }

    private func applyRefreshedTasks(
        _ fetched: [GopeedTask],
        generation: UInt64,
        refreshGeneration: UInt64
    ) {
        guard generation == connectionGeneration, isTasksRefreshCurrent(refreshGeneration) else {
            return
        }
        markTasksRefreshApplied(refreshGeneration)
        tasks = fetched
        tasksError = nil
        lastUpdatedAt = Date()
        if let selectedTaskID, !fetched.contains(where: { $0.id == selectedTaskID }) {
            self.selectedTaskID = nil
        }
        if !hasActivePollingTask {
            restartPollingIfNeeded()
        }
    }

    private func handleTasksRefreshError(
        _ error: Error,
        silent: Bool,
        generation: UInt64,
        refreshGeneration: UInt64
    ) {
        guard generation == connectionGeneration, isTasksRefreshCurrent(refreshGeneration) else {
            return
        }
        if let apiError = error as? GopeedAPIError, apiError.isAuthError {
            tasksError = apiError.localizedDescription
            stopPolling()
            return
        }
        if !silent || tasks.isEmpty {
            tasksError = error.localizedDescription
        }
    }

    public func refreshServerInfo() async {
        guard let client else { return }
        let generation = connectionGeneration
        if let info = try? await client.getServerInfo() {
            guard generation == connectionGeneration else { return }
            serverInfo = info
            if let profileID = activeProfile?.id {
                profileStore.updateLastKnownVersion(info.version, for: profileID)
            }
        }
    }

    public func pauseTask(_ task: GopeedTask) async {
        guard let client else { return }
        let generation = connectionGeneration
        do {
            try await client.pauseTask(id: task.id)
            guard generation == connectionGeneration else { return }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func continueTask(_ task: GopeedTask) async {
        guard let client else { return }
        let generation = connectionGeneration
        do {
            try await client.continueTask(id: task.id)
            guard generation == connectionGeneration else { return }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func deleteTask(_ task: GopeedTask, force: Bool) async {
        guard let client else { return }
        let generation = connectionGeneration
        do {
            try await client.deleteTask(id: task.id, force: force)
            guard generation == connectionGeneration else { return }
            if selectedTaskID == task.id {
                selectedTaskID = nil
            }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func pauseTasks(ids: [String]) async {
        guard let client, !ids.isEmpty else { return }
        let generation = connectionGeneration
        do {
            try await client.pauseTasks(ids: ids)
            guard generation == connectionGeneration else { return }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func continueTasks(ids: [String]) async {
        guard let client, !ids.isEmpty else { return }
        let generation = connectionGeneration
        do {
            try await client.continueTasks(ids: ids)
            guard generation == connectionGeneration else { return }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func deleteTasks(ids: [String], force: Bool) async {
        guard let client, !ids.isEmpty else { return }
        let generation = connectionGeneration
        do {
            try await client.deleteTasks(ids: ids, force: force)
            guard generation == connectionGeneration else { return }
            if let selectedTaskID, ids.contains(selectedTaskID) {
                self.selectedTaskID = nil
            }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func pauseAllActive() async {
        guard let client else { return }
        let generation = connectionGeneration
        do {
            try await client.pauseTasks(statuses: [.running, .wait, .ready])
            guard generation == connectionGeneration else { return }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func continueAllPaused() async {
        guard let client else { return }
        let generation = connectionGeneration
        do {
            try await client.continueTasks(statuses: [.pause, .error])
            guard generation == connectionGeneration else { return }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func clearCompleted(force: Bool = false) async {
        guard let client else { return }
        let generation = connectionGeneration
        do {
            try await client.deleteTasks(statuses: [.done], force: force)
            guard generation == connectionGeneration else { return }
            await refreshTasks(silent: true)
        } catch {
            guard generation == connectionGeneration else { return }
            tasksError = error.localizedDescription
        }
    }

    public func patchTask(id: String, request: PatchTaskRequest) async throws {
        guard let client else { throw GopeedAPIError.invalidURL }
        let generation = connectionGeneration
        try await client.patchTask(id: id, request: request)
        guard generation == connectionGeneration else { return }
        await refreshTasks(silent: true)
    }

    public func fetchTaskStats(id: String) async throws -> TaskBtStats {
        guard let client else { throw GopeedAPIError.invalidURL }
        return try await client.getTaskStats(id: id)
    }

    // MARK: - Extensions Operations

    public func refreshExtensions() async {
        guard let client else { return }
        let generation = connectionGeneration
        beginExtensionsLoading()
        defer {
            endExtensionsLoading(for: generation)
        }
        do {
            let fetched = try await client.getExtensions()
            guard generation == connectionGeneration else { return }
            extensions = fetched
            extensionsError = nil
        } catch {
            guard generation == connectionGeneration else { return }
            extensionsError = error.localizedDescription
        }
    }

    public func toggleExtension(_ ext: GopeedExtension, enabled: Bool) async throws {
        guard let client else { throw GopeedAPIError.invalidURL }
        let generation = connectionGeneration
        try await client.switchExtension(identity: ext.identity, enabled: enabled)
        guard generation == connectionGeneration else { return }
        await refreshExtensions()
    }

    public func installExtension(url: String, devMode: Bool = false) async throws -> String {
        guard let client else { throw GopeedAPIError.invalidURL }
        let generation = connectionGeneration
        let identity = try await client.installExtension(InstallExtensionRequest(url: url, devMode: devMode))
        guard generation == connectionGeneration else { return identity }
        await refreshExtensions()
        return identity
    }

    public func deleteExtension(_ ext: GopeedExtension) async throws {
        guard let client else { throw GopeedAPIError.invalidURL }
        let generation = connectionGeneration
        try await client.deleteExtension(identity: ext.identity)
        guard generation == connectionGeneration else { return }
        await refreshExtensions()
    }

    public func updateExtensionSettings(_ ext: GopeedExtension, settings: [String: JSONValue]) async throws {
        guard let client else { throw GopeedAPIError.invalidURL }
        let generation = connectionGeneration
        try await client.updateExtensionSettings(
            identity: ext.identity,
            request: UpdateExtensionSettingsRequest(settings: settings)
        )
        guard generation == connectionGeneration else { return }
        await refreshExtensions()
    }

    public func checkExtensionUpdate(_ ext: GopeedExtension) async throws -> UpdateCheckExtensionResponse {
        guard let client else { throw GopeedAPIError.invalidURL }
        return try await client.checkExtensionUpdate(identity: ext.identity)
    }

    public func upgradeExtension(_ ext: GopeedExtension) async throws {
        guard let client else { throw GopeedAPIError.invalidURL }
        let generation = connectionGeneration
        try await client.updateExtension(identity: ext.identity)
        guard generation == connectionGeneration else { return }
        await refreshExtensions()
    }

    // MARK: - Config Operations

    public func refreshConfig() async {
        guard let client else { return }
        let generation = connectionGeneration
        beginConfigLoading()
        defer {
            endConfigLoading(for: generation)
        }
        do {
            let fetched = try await client.getConfig()
            guard generation == connectionGeneration else { return }
            serverConfig = fetched
            configError = nil
        } catch {
            guard generation == connectionGeneration else { return }
            configError = error.localizedDescription
        }
    }

    public func saveConfig(_ config: DownloaderStoreConfig) async throws {
        guard let client else { throw GopeedAPIError.invalidURL }
        let generation = connectionGeneration
        try await client.putConfig(config)
        guard generation == connectionGeneration else { return }
        serverConfig = config
        configError = nil
    }

    @discardableResult
    public func saveConfigChanges(
        draft: DownloaderStoreConfig,
        baseline: DownloaderStoreConfig,
        expectedGeneration: UInt64
    ) async throws -> DownloaderStoreConfig {
        guard expectedGeneration == connectionGeneration else {
            throw GopeedAPIError.cancelled
        }
        guard let client else {
            throw GopeedAPIError.invalidURL
        }

        let freshConfig = try await client.getConfig()
        guard expectedGeneration == connectionGeneration else {
            throw GopeedAPIError.cancelled
        }

        let mergedConfig = freshConfig.mergingModifiedTopLevelKeys(from: draft, baseline: baseline)
        try await client.putConfig(mergedConfig)
        guard expectedGeneration == connectionGeneration else {
            throw GopeedAPIError.cancelled
        }

        serverConfig = mergedConfig
        configError = nil
        return mergedConfig
    }
}
