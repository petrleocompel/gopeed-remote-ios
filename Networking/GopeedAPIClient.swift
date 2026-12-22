// swiftlint:disable file_length
import Foundation

/// Complete async client contract covering all 16 Gopeed REST API v1 endpoints (24 operations).
public protocol GopeedAPIClientProtocol: Sendable {
    // MARK: Info
    func getServerInfo() async throws -> ServerInfo

    // MARK: Tasks
    func resolve(_ request: ResolveRequest) async throws -> ResolveResult
    func createTask(_ request: CreateTaskWithResolve) async throws -> String
    func createTask(_ request: CreateTaskWithRequest) async throws -> String
    func createTaskBatch(_ request: CreateTaskBatchRequest) async throws -> BatchCreateResponse
    func getTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus]) async throws -> [GopeedTask]
    func getTask(id: String) async throws -> GopeedTask
    func patchTask(id: String, request: PatchTaskRequest) async throws
    func deleteTask(id: String, force: Bool) async throws
    func deleteTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus], force: Bool) async throws
    func pauseTask(id: String) async throws
    func pauseTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus]) async throws
    func continueTask(id: String) async throws
    func continueTasks(ids: [String], statuses: [TaskStatus], notStatuses: [TaskStatus]) async throws
    func getTaskStats(id: String) async throws -> TaskBtStats

    // MARK: Config
    func getConfig() async throws -> DownloaderStoreConfig
    func putConfig(_ config: DownloaderStoreConfig) async throws

    // MARK: Extensions
    func getExtensions() async throws -> [GopeedExtension]
    func getExtension(identity: String) async throws -> GopeedExtension
    func installExtension(_ request: InstallExtensionRequest) async throws -> String
    func deleteExtension(identity: String) async throws
    func updateExtensionSettings(identity: String, request: UpdateExtensionSettingsRequest) async throws
    func switchExtension(identity: String, enabled: Bool) async throws
    func checkExtensionUpdate(identity: String) async throws -> UpdateCheckExtensionResponse
    func updateExtension(identity: String) async throws
}

public extension GopeedAPIClientProtocol {
    func getTasks(
        ids: [String] = [],
        statuses: [TaskStatus] = [],
        notStatuses: [TaskStatus] = []
    ) async throws -> [GopeedTask] {
        try await getTasks(ids: ids, statuses: statuses, notStatuses: notStatuses)
    }

    func deleteTask(id: String, force: Bool = false) async throws {
        try await deleteTask(id: id, force: force)
    }

    func deleteTasks(
        ids: [String] = [],
        statuses: [TaskStatus] = [],
        notStatuses: [TaskStatus] = [],
        force: Bool = false
    ) async throws {
        try await deleteTasks(ids: ids, statuses: statuses, notStatuses: notStatuses, force: force)
    }

    func pauseTasks(
        ids: [String] = [],
        statuses: [TaskStatus] = [],
        notStatuses: [TaskStatus] = []
    ) async throws {
        try await pauseTasks(ids: ids, statuses: statuses, notStatuses: notStatuses)
    }

    func continueTasks(
        ids: [String] = [],
        statuses: [TaskStatus] = [],
        notStatuses: [TaskStatus] = []
    ) async throws {
        try await continueTasks(ids: ids, statuses: statuses, notStatuses: notStatuses)
    }
}

/// Production `URLSession`-backed Gopeed API client.
public actor URLSessionGopeedAPIClient: GopeedAPIClientProtocol {
    private static let pathSegmentAllowedCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
    private static let unauthorizedServerCode = 1001

    private let baseURL: URL
    private let apiToken: String?
    private let session: URLSession
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        baseURL: URL,
        apiToken: String? = nil,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        let trimmedToken = apiToken?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.apiToken = (trimmedToken?.isEmpty == false) ? trimmedToken : nil
        self.session = session
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    // MARK: - Info

    public func getServerInfo() async throws -> ServerInfo {
        try await send(method: "GET", encodedPath: "/api/v1/info", responseType: ServerInfo.self)
    }

    // MARK: - Tasks

    public func resolve(_ request: ResolveRequest) async throws -> ResolveResult {
        try await send(method: "POST", encodedPath: "/api/v1/resolve", body: request, responseType: ResolveResult.self)
    }

    public func createTask(_ request: CreateTaskWithResolve) async throws -> String {
        try await send(method: "POST", encodedPath: "/api/v1/tasks", body: request, responseType: String.self)
    }

    public func createTask(_ request: CreateTaskWithRequest) async throws -> String {
        try await send(method: "POST", encodedPath: "/api/v1/tasks", body: request, responseType: String.self)
    }

    public func createTaskBatch(_ request: CreateTaskBatchRequest) async throws -> BatchCreateResponse {
        let bodyData = try encodeBody(request)
        let urlRequest = try buildRequest(
            method: "POST",
            encodedPath: "/api/v1/tasks/batch",
            bodyData: bodyData
        )
        let data = try await execute(urlRequest)
        let envelope = try decodeEnvelope(BatchCreateResponse.self, from: data)
        return envelope.data ?? BatchCreateResponse()
    }

    public func getTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) async throws -> [GopeedTask] {
        let queryItems = buildTaskFilterQuery(ids: ids, statuses: statuses, notStatuses: notStatuses)
        return try await sendArray(
            method: "GET",
            encodedPath: "/api/v1/tasks",
            queryItems: queryItems,
            elementType: GopeedTask.self
        )
    }

    public func getTask(id: String) async throws -> GopeedTask {
        let encodedID = try encodePathSegment(id)
        return try await send(method: "GET", encodedPath: "/api/v1/tasks/\(encodedID)", responseType: GopeedTask.self)
    }

    public func patchTask(id: String, request: PatchTaskRequest) async throws {
        let encodedID = try encodePathSegment(id)
        try await sendVoid(method: "PATCH", encodedPath: "/api/v1/tasks/\(encodedID)", body: request)
    }

    public func deleteTask(id: String, force: Bool) async throws {
        let encodedID = try encodePathSegment(id)
        let queryItems = force ? [URLQueryItem(name: "force", value: "true")] : []
        try await sendVoid(method: "DELETE", encodedPath: "/api/v1/tasks/\(encodedID)", queryItems: queryItems)
    }

    public func deleteTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus],
        force: Bool
    ) async throws {
        var queryItems = buildTaskFilterQuery(ids: ids, statuses: statuses, notStatuses: notStatuses)
        if force {
            queryItems.append(URLQueryItem(name: "force", value: "true"))
        }
        try await sendVoid(method: "DELETE", encodedPath: "/api/v1/tasks", queryItems: queryItems)
    }

    public func pauseTask(id: String) async throws {
        let encodedID = try encodePathSegment(id)
        try await sendVoid(method: "PUT", encodedPath: "/api/v1/tasks/\(encodedID)/pause")
    }

    public func pauseTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) async throws {
        let queryItems = buildTaskFilterQuery(ids: ids, statuses: statuses, notStatuses: notStatuses)
        try await sendVoid(method: "PUT", encodedPath: "/api/v1/tasks/pause", queryItems: queryItems)
    }

    public func continueTask(id: String) async throws {
        let encodedID = try encodePathSegment(id)
        try await sendVoid(method: "PUT", encodedPath: "/api/v1/tasks/\(encodedID)/continue")
    }

    public func continueTasks(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) async throws {
        let queryItems = buildTaskFilterQuery(ids: ids, statuses: statuses, notStatuses: notStatuses)
        try await sendVoid(method: "PUT", encodedPath: "/api/v1/tasks/continue", queryItems: queryItems)
    }

    public func getTaskStats(id: String) async throws -> TaskBtStats {
        let encodedID = try encodePathSegment(id)
        return try await send(
            method: "GET",
            encodedPath: "/api/v1/tasks/\(encodedID)/stats",
            responseType: TaskBtStats.self
        )
    }

    // MARK: - Config

    public func getConfig() async throws -> DownloaderStoreConfig {
        try await send(method: "GET", encodedPath: "/api/v1/config", responseType: DownloaderStoreConfig.self)
    }

    public func putConfig(_ config: DownloaderStoreConfig) async throws {
        try await sendVoid(method: "PUT", encodedPath: "/api/v1/config", body: config)
    }

    // MARK: - Extensions

    public func getExtensions() async throws -> [GopeedExtension] {
        try await sendArray(method: "GET", encodedPath: "/api/v1/extensions", elementType: GopeedExtension.self)
    }

    public func getExtension(identity: String) async throws -> GopeedExtension {
        let encodedIdentity = try encodePathSegment(identity)
        return try await send(
            method: "GET",
            encodedPath: "/api/v1/extensions/\(encodedIdentity)",
            responseType: GopeedExtension.self
        )
    }

    public func installExtension(_ request: InstallExtensionRequest) async throws -> String {
        try await send(method: "POST", encodedPath: "/api/v1/extensions", body: request, responseType: String.self)
    }

    public func deleteExtension(identity: String) async throws {
        let encodedIdentity = try encodePathSegment(identity)
        try await sendVoid(method: "DELETE", encodedPath: "/api/v1/extensions/\(encodedIdentity)")
    }

    public func updateExtensionSettings(identity: String, request: UpdateExtensionSettingsRequest) async throws {
        let encodedIdentity = try encodePathSegment(identity)
        try await sendVoid(
            method: "PUT",
            encodedPath: "/api/v1/extensions/\(encodedIdentity)/settings",
            body: request
        )
    }

    public func switchExtension(identity: String, enabled: Bool) async throws {
        let encodedIdentity = try encodePathSegment(identity)
        try await sendVoid(
            method: "PUT",
            encodedPath: "/api/v1/extensions/\(encodedIdentity)/switch",
            body: SwitchExtensionRequest(status: enabled)
        )
    }

    public func checkExtensionUpdate(identity: String) async throws -> UpdateCheckExtensionResponse {
        let encodedIdentity = try encodePathSegment(identity)
        return try await send(
            method: "GET",
            encodedPath: "/api/v1/extensions/\(encodedIdentity)/update",
            responseType: UpdateCheckExtensionResponse.self
        )
    }

    public func updateExtension(identity: String) async throws {
        let encodedIdentity = try encodePathSegment(identity)
        try await sendVoid(method: "POST", encodedPath: "/api/v1/extensions/\(encodedIdentity)/update")
    }
}

// MARK: - Transport Helpers

private extension URLSessionGopeedAPIClient {
    func buildTaskFilterQuery(
        ids: [String],
        statuses: [TaskStatus],
        notStatuses: [TaskStatus]
    ) -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        items.reserveCapacity(ids.count + statuses.count + notStatuses.count)
        for id in ids {
            items.append(URLQueryItem(name: "id", value: id))
        }
        for status in statuses {
            items.append(URLQueryItem(name: "status", value: status.rawValue))
        }
        for status in notStatuses {
            items.append(URLQueryItem(name: "notStatus", value: status.rawValue))
        }
        return items
    }

    func encodePathSegment(_ segment: String) throws -> String {
        guard !segment.isEmpty,
              let encoded = segment.addingPercentEncoding(withAllowedCharacters: Self.pathSegmentAllowedCharacters) else {
            throw GopeedAPIError.invalidURL
        }
        return encoded
    }

    func buildRequest(
        method: String,
        encodedPath: String,
        queryItems: [URLQueryItem] = [],
        bodyData: Data? = nil
    ) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: true) else {
            throw GopeedAPIError.invalidBaseURL(baseURL.absoluteString)
        }

        var basePath = components.percentEncodedPath
        while basePath.hasSuffix("/") {
            basePath.removeLast()
        }
        components.percentEncodedPath = basePath + encodedPath

        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }

        guard let url = components.url else {
            throw GopeedAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let apiToken {
            request.setValue(apiToken, forHTTPHeaderField: "X-Api-Token")
        }
        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    func encodeBody<Body: Encodable>(_ body: Body) throws -> Data {
        do {
            return try encoder.encode(body)
        } catch {
            throw GopeedAPIError.encodingError(error.localizedDescription)
        }
    }

    func send<Response: Decodable>(
        method: String,
        encodedPath: String,
        queryItems: [URLQueryItem] = [],
        responseType: Response.Type
    ) async throws -> Response {
        let request = try buildRequest(method: method, encodedPath: encodedPath, queryItems: queryItems)
        let data = try await execute(request)
        let envelope = try decodeEnvelope(Response.self, from: data)
        guard let payload = envelope.data else {
            throw GopeedAPIError.missingData
        }
        return payload
    }

    func send<Body: Encodable, Response: Decodable>(
        method: String,
        encodedPath: String,
        queryItems: [URLQueryItem] = [],
        body: Body,
        responseType: Response.Type
    ) async throws -> Response {
        let bodyData = try encodeBody(body)
        let request = try buildRequest(
            method: method,
            encodedPath: encodedPath,
            queryItems: queryItems,
            bodyData: bodyData
        )
        let data = try await execute(request)
        let envelope = try decodeEnvelope(Response.self, from: data)
        guard let payload = envelope.data else {
            throw GopeedAPIError.missingData
        }
        return payload
    }

    /// Decodes array payloads safely: Go `nil` slices serialize as `"data": null`, which maps to `[]`.
    func sendArray<Element: Decodable>(
        method: String,
        encodedPath: String,
        queryItems: [URLQueryItem] = [],
        elementType: Element.Type
    ) async throws -> [Element] {
        let request = try buildRequest(method: method, encodedPath: encodedPath, queryItems: queryItems)
        let data = try await execute(request)
        let envelope = try decodeEnvelope([Element].self, from: data)
        return envelope.data ?? []
    }

    func sendVoid(
        method: String,
        encodedPath: String,
        queryItems: [URLQueryItem] = []
    ) async throws {
        let request = try buildRequest(method: method, encodedPath: encodedPath, queryItems: queryItems)
        let data = try await execute(request)
        _ = try decodeEnvelope(EmptyData.self, from: data)
    }

    func sendVoid<Body: Encodable>(
        method: String,
        encodedPath: String,
        queryItems: [URLQueryItem] = [],
        body: Body
    ) async throws {
        let bodyData = try encodeBody(body)
        let request = try buildRequest(
            method: method,
            encodedPath: encodedPath,
            queryItems: queryItems,
            bodyData: bodyData
        )
        let data = try await execute(request)
        _ = try decodeEnvelope(EmptyData.self, from: data)
    }

    func execute(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw GopeedAPIError.cancelled
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw GopeedAPIError.cancelled
        } catch {
            throw GopeedAPIError.networkError(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GopeedAPIError.networkError("Received non-HTTP response from server.")
        }

        if httpResponse.statusCode == 401 {
            throw GopeedAPIError.unauthorized
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorEnvelope = try? decoder.decode(APIResponse<EmptyData>.self, from: data) {
                if errorEnvelope.code == Self.unauthorizedServerCode {
                    throw GopeedAPIError.unauthorized
                }
                throw GopeedAPIError.httpError(
                    statusCode: httpResponse.statusCode,
                    message: errorEnvelope.errorMessage
                )
            }
            let bodySnippet = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw GopeedAPIError.httpError(
                statusCode: httpResponse.statusCode,
                message: (bodySnippet?.isEmpty == false) ? bodySnippet : nil
            )
        }

        return data
    }

    func decodeEnvelope<T: Decodable>(_ type: T.Type, from data: Data) throws -> APIResponse<T> {
        let envelope: APIResponse<T>
        do {
            envelope = try decoder.decode(APIResponse<T>.self, from: data)
        } catch {
            throw GopeedAPIError.decodingError(error.localizedDescription)
        }

        if envelope.code == Self.unauthorizedServerCode {
            throw GopeedAPIError.unauthorized
        }

        guard envelope.isSuccess else {
            throw GopeedAPIError.serverError(code: envelope.code, message: envelope.errorMessage)
        }

        return envelope
    }
}
