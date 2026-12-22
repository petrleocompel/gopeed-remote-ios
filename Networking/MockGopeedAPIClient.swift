// swiftlint:disable file_length
import Foundation

/// Stateful in-memory mock implementation of `GopeedAPIClientProtocol` for previews,
/// UI snapshots, and deterministic unit tests.
public actor MockGopeedAPIClient: GopeedAPIClientProtocol {
    public var serverInfo: ServerInfo
    public var tasks: [GopeedTask]
    public var btStatsByTaskID: [String: TaskBtStats]
    public var config: DownloaderStoreConfig
    public var extensions: [GopeedExtension]
    public var extensionUpdateVersions: [String: String]
    public var forcedError: GopeedAPIError?

    private var resolvedResources: [String: (request: DownloadRequest, resource: ResourceInfo)] = [:]
    private var nextGeneratedID = 100

    public init(
        serverInfo: ServerInfo = MockGopeedAPIClient.defaultServerInfo(),
        tasks: [GopeedTask] = MockGopeedAPIClient.defaultTasks(),
        btStatsByTaskID: [String: TaskBtStats] = MockGopeedAPIClient.defaultBtStats(),
        config: DownloaderStoreConfig = MockGopeedAPIClient.defaultConfig(),
        extensions: [GopeedExtension] = MockGopeedAPIClient.defaultExtensions(),
        extensionUpdateVersions: [String: String] = ["gopeed-dev@youtube-downloader": "1.5.0"],
        forcedError: GopeedAPIError? = nil
    ) {
        self.serverInfo = serverInfo
        self.tasks = tasks
        self.btStatsByTaskID = btStatsByTaskID
        self.config = config
        self.extensions = extensions
        self.extensionUpdateVersions = extensionUpdateVersions
        self.forcedError = forcedError
    }

    public func setForcedError(_ error: GopeedAPIError?) {
        self.forcedError = error
    }

    // MARK: - Info

    public func getServerInfo() async throws -> ServerInfo {
        try checkForcedError()
        return serverInfo
    }

    // MARK: - Tasks

    public func resolve(_ request: ResolveRequest) async throws -> ResolveResult {
        try checkForcedError()
        let resolveID = "res-\(nextID())"
        let isMagnet = request.req.url.lowercased().hasPrefix("magnet:")
        let fileName = inferFilename(from: request.req.url, fallback: isMagnet ? "Resolved-Torrent-Bundle" : "download.bin")

        let resource: ResourceInfo
        if isMagnet {
            let files = [
                FileInfo(name: "README.txt", path: fileName, size: 14_336),
                FileInfo(name: "\(fileName)-part1.mkv", path: fileName, size: 1_824_522_240),
                FileInfo(name: "\(fileName)-part2.mkv", path: fileName, size: 1_512_046_592)
            ]
            resource = ResourceInfo(
                name: fileName,
                size: files.reduce(0) { $0 + $1.size },
                range: true,
                files: files,
                hash: "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b"
            )
        } else {
            let size: Int64 = 524_288_000
            resource = ResourceInfo(
                name: "",
                size: size,
                range: true,
                files: [FileInfo(name: fileName, path: "", size: size)]
            )
        }

        resolvedResources[resolveID] = (request.req, resource)
        return ResolveResult(id: resolveID, res: resource)
    }

    public func createTask(_ request: CreateTaskWithResolve) async throws -> String {
        try checkForcedError()
        return insertResolvedTask(rid: request.rid, opts: request.opts)
    }

    public func createTask(_ request: CreateTaskWithRequest) async throws -> String {
        try checkForcedError()
        return insertDirectTask(req: request.req, opts: request.opts)
    }

    public func createTaskBatch(_ request: CreateTaskBatchRequest) async throws -> BatchCreateResponse {
        try checkForcedError()
        var createdIDs: [String] = []
        createdIDs.reserveCapacity(request.reqs.count)
        for item in request.reqs {
            let effectiveOpts = item.opts ?? request.opts
            if let rid = item.rid {
                createdIDs.append(insertResolvedTask(rid: rid, opts: effectiveOpts))
            } else if let req = item.req {
                createdIDs.append(insertDirectTask(req: req, opts: effectiveOpts))
            }
        }
        return BatchCreateResponse(taskIds: createdIDs, parentId: nil)
    }

    public func getTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) async throws -> [GopeedTask] {
        try checkForcedError()
        return tasks.filter { matches($0, ids: ids, statuses: statuses, notStatuses: notStatuses) }
    }

    public func getTask(id: String) async throws -> GopeedTask {
        try checkForcedError()
        guard let task = tasks.first(where: { $0.id == id }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Task not found")
        }
        return task
    }

    public func patchTask(id: String, request: PatchTaskRequest) async throws {
        try checkForcedError()
        guard let index = tasks.firstIndex(where: { $0.id == id }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Task not found")
        }
        if let req = request.req {
            tasks[index].meta.req = req
        }
        if let opts = request.opts {
            tasks[index].meta.opts = opts
            if let customName = opts.name, !customName.isEmpty {
                tasks[index].name = customName
            }
        }
        tasks[index].updatedAt = GopeedDateParser.format(Date())
    }

    public func deleteTask(id: String, force: Bool) async throws {
        try checkForcedError()
        tasks.removeAll { $0.id == id }
        btStatsByTaskID.removeValue(forKey: id)
    }

    public func deleteTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus],
        force: Bool
    ) async throws {
        try checkForcedError()
        let removedIDs = Set(
            tasks
                .filter { matches($0, ids: ids, statuses: statuses, notStatuses: notStatuses) }
                .map(\.id)
        )
        tasks.removeAll { removedIDs.contains($0.id) }
        for removedID in removedIDs {
            btStatsByTaskID.removeValue(forKey: removedID)
        }
    }

    public func pauseTask(id: String) async throws {
        try checkForcedError()
        guard let index = tasks.firstIndex(where: { $0.id == id }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Task not found")
        }
        pauseTaskAtIndex(index)
    }

    public func pauseTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) async throws {
        try checkForcedError()
        for index in tasks.indices where matches(tasks[index], ids: ids, statuses: statuses, notStatuses: notStatuses) {
            pauseTaskAtIndex(index)
        }
    }

    public func continueTask(id: String) async throws {
        try checkForcedError()
        guard let index = tasks.firstIndex(where: { $0.id == id }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Task not found")
        }
        continueTaskAtIndex(index)
    }

    public func continueTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) async throws {
        try checkForcedError()
        for index in tasks.indices where matches(tasks[index], ids: ids, statuses: statuses, notStatuses: notStatuses) {
            continueTaskAtIndex(index)
        }
    }

    public func getTaskStats(id: String) async throws -> TaskBtStats {
        try checkForcedError()
        guard tasks.contains(where: { $0.id == id }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Task not found")
        }
        return btStatsByTaskID[id] ?? TaskBtStats()
    }

    // MARK: - Config

    public func getConfig() async throws -> DownloaderStoreConfig {
        try checkForcedError()
        return config
    }

    public func putConfig(_ config: DownloaderStoreConfig) async throws {
        try checkForcedError()
        self.config = config
    }

}

// MARK: - Extensions

extension MockGopeedAPIClient {
    public func getExtensions() async throws -> [GopeedExtension] {
        try checkForcedError()
        return extensions
    }

    public func getExtension(identity: String) async throws -> GopeedExtension {
        try checkForcedError()
        guard let ext = extensions.first(where: { $0.identity == identity }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Extension not found")
        }
        return ext
    }

    public func installExtension(_ request: InstallExtensionRequest) async throws -> String {
        try checkForcedError()
        let slug = inferFilename(from: request.url, fallback: "custom-extension")
            .replacingOccurrences(of: ".git", with: "")
        let identity = "community@\(slug)"
        let now = GopeedDateParser.format(Date())
        let installed = GopeedExtension(
            identity: identity,
            name: slug,
            author: "community",
            title: slug.replacingOccurrences(of: "-", with: " ").capitalized,
            description: "Installed from \(request.url)",
            version: "1.0.0",
            repository: ExtensionRepository(url: request.url),
            scripts: [ExtensionScript(event: "onResolve", entry: "index.js")],
            settings: [],
            disabled: false,
            devMode: request.devMode ?? false,
            createdAt: now,
            updatedAt: now
        )
        extensions.removeAll { $0.identity == identity }
        extensions.append(installed)
        return identity
    }

    public func deleteExtension(identity: String) async throws {
        try checkForcedError()
        extensions.removeAll { $0.identity == identity }
        extensionUpdateVersions.removeValue(forKey: identity)
    }

    public func updateExtensionSettings(identity: String, request: UpdateExtensionSettingsRequest) async throws {
        try checkForcedError()
        guard let index = extensions.firstIndex(where: { $0.identity == identity }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Extension not found")
        }
        var currentSettings = extensions[index].settings ?? []
        for settingIndex in currentSettings.indices {
            let key = currentSettings[settingIndex].name
            if let updatedValue = request.settings[key] {
                currentSettings[settingIndex].value = updatedValue
            }
        }
        extensions[index].settings = currentSettings
        extensions[index].updatedAt = GopeedDateParser.format(Date())
    }

    public func switchExtension(identity: String, enabled: Bool) async throws {
        try checkForcedError()
        guard let index = extensions.firstIndex(where: { $0.identity == identity }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Extension not found")
        }
        extensions[index].disabled = !enabled
        extensions[index].updatedAt = GopeedDateParser.format(Date())
    }

    public func checkExtensionUpdate(identity: String) async throws -> UpdateCheckExtensionResponse {
        try checkForcedError()
        guard extensions.contains(where: { $0.identity == identity }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Extension not found")
        }
        return UpdateCheckExtensionResponse(newVersion: extensionUpdateVersions[identity] ?? "")
    }

    public func updateExtension(identity: String) async throws {
        try checkForcedError()
        guard let index = extensions.firstIndex(where: { $0.identity == identity }) else {
            throw GopeedAPIError.serverError(code: 404, message: "Extension not found")
        }
        if let newVersion = extensionUpdateVersions.removeValue(forKey: identity), !newVersion.isEmpty {
            extensions[index].version = newVersion
            extensions[index].updatedAt = GopeedDateParser.format(Date())
        }
    }
}

// MARK: - Private Helpers

private extension MockGopeedAPIClient {
    func checkForcedError() throws {
        if let forcedError {
            throw forcedError
        }
    }

    func nextID() -> Int {
        nextGeneratedID += 1
        return nextGeneratedID
    }

    func insertResolvedTask(rid: String, opts: DownloadOptions?) -> String {
        let taskID = "task-\(nextID())"
        let resolved = resolvedResources.removeValue(forKey: rid)
        let req = resolved?.request ?? DownloadRequest(url: "https://example.com/resolved-\(rid).bin")
        let res = resolved?.resource
        let proto: TaskProtocol = req.url.lowercased().hasPrefix("magnet:") ? .bt : .http
        let name = opts?.name ?? res?.name.nilIfEmpty ?? res?.files.first?.name ?? "New Download"
        let now = GopeedDateParser.format(Date())

        let task = GopeedTask(
            id: taskID,
            protocolType: proto,
            name: name,
            meta: TaskMeta(req: req, res: res, opts: opts),
            status: .running,
            uploading: proto == .bt,
            progress: TaskProgress(
                used: 1_000_000_000,
                speed: 8_400_000,
                downloaded: 4_200_000,
                uploadSpeed: proto == .bt ? 650_000 : 0,
                uploaded: 0
            ),
            size: res?.size ?? opts?.size ?? 524_288_000,
            createdAt: now,
            updatedAt: now
        )
        tasks.insert(task, at: 0)
        return taskID
    }

    func insertDirectTask(req: DownloadRequest, opts: DownloadOptions?) -> String {
        let taskID = "task-\(nextID())"
        let isMagnet = req.url.lowercased().hasPrefix("magnet:")
        let proto: TaskProtocol = isMagnet ? .bt : .http
        let name = opts?.name?.nilIfEmpty ?? inferFilename(from: req.url, fallback: "download-\(taskID)")
        let size = opts?.size ?? 314_572_800
        let now = GopeedDateParser.format(Date())
        let resource = ResourceInfo(
            name: "",
            size: size,
            range: true,
            files: [FileInfo(name: name, path: "", size: size)]
        )
        let task = GopeedTask(
            id: taskID,
            protocolType: proto,
            name: name,
            meta: TaskMeta(req: req, res: resource, opts: opts),
            status: .running,
            uploading: proto == .bt,
            progress: TaskProgress(
                used: 2_000_000_000,
                speed: 9_600_000,
                downloaded: 12_582_912,
                uploadSpeed: proto == .bt ? 512_000 : 0,
                uploaded: 0
            ),
            size: size,
            createdAt: now,
            updatedAt: now
        )
        tasks.insert(task, at: 0)
        return taskID
    }

    func matches(
        _ task: GopeedTask,
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) -> Bool {
        if !ids.isEmpty, !ids.contains(task.id) { return false }
        if !statuses.isEmpty, !statuses.contains(task.status) { return false }
        if !notStatuses.isEmpty, notStatuses.contains(task.status) { return false }
        return true
    }

    func pauseTaskAtIndex(_ index: Int) {
        guard tasks[index].status != .done else { return }
        tasks[index].status = .pause
        tasks[index].progress.speed = 0
        tasks[index].progress.uploadSpeed = 0
        tasks[index].updatedAt = GopeedDateParser.format(Date())
    }

    func continueTaskAtIndex(_ index: Int) {
        guard tasks[index].status != .done else { return }
        tasks[index].status = .running
        tasks[index].progress.speed = tasks[index].protocolType == .bt ? 11_200_000 : 14_800_000
        tasks[index].progress.uploadSpeed = tasks[index].protocolType == .bt ? 1_900_000 : 0
        tasks[index].updatedAt = GopeedDateParser.format(Date())
    }

    func inferFilename(from urlString: String, fallback: String) -> String {
        if let components = URLComponents(string: urlString),
           let displayName = components.queryItems?.first(where: { $0.name == "dn" })?.value,
           !displayName.isEmpty {
            return displayName
        }
        if let url = URL(string: urlString), !url.lastPathComponent.isEmpty, url.lastPathComponent != "/" {
            return url.lastPathComponent
        }
        return fallback
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
