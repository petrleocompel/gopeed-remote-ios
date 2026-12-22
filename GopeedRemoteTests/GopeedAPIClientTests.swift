import Foundation
@testable import GopeedRemote
import XCTest

private struct CapturedRequest: Sendable {
    let method: String?
    let url: URL?
    let headers: [String: String]
    let bodyData: Data?
}

private final class MockURLProtocol: URLProtocol {
    typealias RequestHandler = (CapturedRequest) throws -> (HTTPURLResponse, Data)

    private static let lock = NSLock()
    private static var handler: RequestHandler?
    private static var storedRequests: [CapturedRequest] = []

    static func reset(handler: RequestHandler? = nil) {
        lock.lock()
        self.handler = handler
        self.storedRequests = []
        lock.unlock()
    }

    static var capturedRequests: [CapturedRequest] {
        lock.lock()
        defer { lock.unlock() }
        return storedRequests
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let captured = CapturedRequest(
            method: request.httpMethod,
            url: request.url,
            headers: request.allHTTPHeaderFields ?? [:],
            bodyData: request.httpBody ?? Self.readStream(request.httpBodyStream)
        )
        Self.lock.lock()
        Self.storedRequests.append(captured)
        let activeHandler = Self.handler
        Self.lock.unlock()

        guard let activeHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try activeHandler(captured)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    private static func readStream(_ stream: InputStream?) -> Data? {
        guard let stream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data.isEmpty ? nil : data
    }
}

final class GopeedAPIClientTests: XCTestCase {
    override func setUp() {
        super.setUp()
        MockURLProtocol.reset()
    }

    override func tearDown() {
        MockURLProtocol.reset()
        super.tearDown()
    }

    func testAPITokenHeaderAttachedWhenProvidedAndOmittedWhenEmptyOrNil() async throws {
        let payload = Data(#"{"code":0,"msg":"","data":{"version":"2.0.0","runtime":"go1.23","os":"linux","arch":"arm64"}}"#.utf8)
        MockURLProtocol.reset { request in
            (try self.makeResponse(url: try XCTUnwrap(request.url)), payload)
        }

        _ = try await makeClient(apiToken: "test-token-123").getServerInfo()
        _ = try await makeClient(apiToken: nil).getServerInfo()
        _ = try await makeClient(apiToken: "   ").getServerInfo()

        let requests = MockURLProtocol.capturedRequests
        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests[0].headers["X-Api-Token"], "test-token-123")
        XCTAssertEqual(requests[0].headers["Accept"], "application/json")
        XCTAssertNil(requests[1].headers["X-Api-Token"])
        XCTAssertNil(requests[2].headers["X-Api-Token"])
    }

    func testHTTP401AndAPICode1001ThrowUnauthorized() async throws {
        MockURLProtocol.reset { request in
            (try self.makeResponse(url: try XCTUnwrap(request.url), statusCode: 401), Data(#"{"code":1001,"msg":"unauthorized"}"#.utf8))
        }
        let client = try makeClient()
        do {
            _ = try await client.getServerInfo()
            XCTFail("Expected unauthorized error for HTTP 401")
        } catch let error as GopeedAPIError {
            XCTAssertEqual(error, .unauthorized)
        }

        MockURLProtocol.reset { request in
            (try self.makeResponse(url: try XCTUnwrap(request.url), statusCode: 200), Data(#"{"code":1001,"msg":"bad token","data":null}"#.utf8))
        }
        do {
            _ = try await client.getServerInfo()
            XCTFail("Expected unauthorized error for API code 1001")
        } catch let error as GopeedAPIError {
            XCTAssertEqual(error, .unauthorized)
        }
    }

    func testNonZeroAPICodeThrowsServerError() async throws {
        MockURLProtocol.reset { request in
            (try self.makeResponse(url: try XCTUnwrap(request.url)), Data(#"{"code":1000,"msg":"invalid task id","data":null}"#.utf8))
        }
        do {
            _ = try await makeClient().getTask(id: "missing")
            XCTFail("Expected serverError for non-zero code")
        } catch let error as GopeedAPIError {
            XCTAssertEqual(error, .serverError(code: 1000, message: "invalid task id"))
        }
    }

    func testGetTasksBuildsRepeatedQueryItemsAndHandlesNullData() async throws {
        MockURLProtocol.reset { request in
            (try self.makeResponse(url: try XCTUnwrap(request.url)), Data(#"{"code":0,"message":null,"data":null}"#.utf8))
        }

        let tasks = try await makeClient().getTasks(
            ids: ["t1", "t2"],
            statuses: [.running, .wait],
            notStatuses: [.done, .error]
        )
        XCTAssertTrue(tasks.isEmpty)

        let captured = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(captured.method, "GET")
        let components = try XCTUnwrap(URLComponents(url: try XCTUnwrap(captured.url), resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, "/api/v1/tasks")
        XCTAssertEqual(
            components.queryItems,
            [
                URLQueryItem(name: "id", value: "t1"),
                URLQueryItem(name: "id", value: "t2"),
                URLQueryItem(name: "status", value: "running"),
                URLQueryItem(name: "status", value: "wait"),
                URLQueryItem(name: "notStatus", value: "done"),
                URLQueryItem(name: "notStatus", value: "error")
            ]
        )
    }

    func testDeleteTaskForceQueryParameter() async throws {
        MockURLProtocol.reset { request in
            (try self.makeResponse(url: try XCTUnwrap(request.url)), Data(#"{"code":0,"msg":"","data":null}"#.utf8))
        }

        let client = try makeClient()
        try await client.deleteTask(id: "task-42", force: true)
        try await client.deleteTask(id: "task-42", force: false)

        let requests = MockURLProtocol.capturedRequests
        XCTAssertEqual(requests.count, 2)

        let forced = try XCTUnwrap(URLComponents(url: try XCTUnwrap(requests[0].url), resolvingAgainstBaseURL: false))
        XCTAssertEqual(requests[0].method, "DELETE")
        XCTAssertEqual(forced.path, "/api/v1/tasks/task-42")
        XCTAssertEqual(forced.queryItems, [URLQueryItem(name: "force", value: "true")])

        let soft = try XCTUnwrap(URLComponents(url: try XCTUnwrap(requests[1].url), resolvingAgainstBaseURL: false))
        XCTAssertEqual(requests[1].method, "DELETE")
        XCTAssertEqual(soft.path, "/api/v1/tasks/task-42")
        XCTAssertNil(soft.queryItems)
    }

    func testExtensionIdentityPercentEncodingWithAtSign() async throws {
        let identity = "monkeyWie@youtube"
        MockURLProtocol.reset { request in
            let url = try XCTUnwrap(request.url)
            let body = url.absoluteString.hasSuffix("/update")
                ? #"{"code":0,"msg":"","data":{"newVersion":"1.9.0"}}"#
                : #"{"code":0,"msg":"","data":null}"#
            return (try self.makeResponse(url: url), Data(body.utf8))
        }

        let client = try makeClient()
        try await client.switchExtension(identity: identity, enabled: false)
        try await client.updateExtensionSettings(
            identity: identity,
            request: UpdateExtensionSettingsRequest(settings: ["quality": .string("1080p")])
        )
        let updateCheck = try await client.checkExtensionUpdate(identity: identity)
        try await client.deleteExtension(identity: identity)

        XCTAssertEqual(updateCheck.newVersion, "1.9.0")
        XCTAssertTrue(updateCheck.hasUpdate)

        let requests = MockURLProtocol.capturedRequests
        XCTAssertEqual(requests.count, 4)
        XCTAssertEqual(requests[0].method, "PUT")
        XCTAssertEqual(try percentEncodedPath(of: requests[0]), "/api/v1/extensions/monkeyWie%40youtube/switch")
        XCTAssertEqual(try decodeJSONObject(from: requests[0].bodyData)["status"], .bool(false))

        XCTAssertEqual(requests[1].method, "PUT")
        XCTAssertEqual(try percentEncodedPath(of: requests[1]), "/api/v1/extensions/monkeyWie%40youtube/settings")
        XCTAssertEqual(try decodeJSONObject(from: requests[1].bodyData)["settings"], .object(["quality": .string("1080p")]))

        XCTAssertEqual(requests[2].method, "GET")
        XCTAssertEqual(try percentEncodedPath(of: requests[2]), "/api/v1/extensions/monkeyWie%40youtube/update")

        XCTAssertEqual(requests[3].method, "DELETE")
        XCTAssertEqual(try percentEncodedPath(of: requests[3]), "/api/v1/extensions/monkeyWie%40youtube")
    }
}

extension GopeedAPIClientTests {
    func testResolveAndCreateTaskEndpoints() async throws {
        MockURLProtocol.reset { request in
            let url = try XCTUnwrap(request.url)
            let body = url.path == "/api/v1/resolve"
                ? #"{"code":0,"msg":"","data":{"id":"rid-1","res":{"name":"iso","size":2048,"range":true,"files":[]}}}"#
                : #"{"code":0,"msg":"","data":"task-new-1"}"#
            return (try self.makeResponse(url: url), Data(body.utf8))
        }

        let client = try makeClient()
        let resolved = try await client.resolve(ResolveRequest(req: DownloadRequest(url: "https://gopeed.test/file.iso")))
        XCTAssertEqual(resolved.id, "rid-1")
        XCTAssertEqual(resolved.res.size, 2048)

        let idFromResolve = try await client.createTask(
            CreateTaskWithResolve(rid: "rid-1", opts: DownloadOptions(path: "/downloads"))
        )
        let idFromRequest = try await client.createTask(
            CreateTaskWithRequest(req: DownloadRequest(url: "https://gopeed.test/direct.zip"), opts: DownloadOptions(name: "direct.zip"))
        )
        XCTAssertEqual(idFromResolve, "task-new-1")
        XCTAssertEqual(idFromRequest, "task-new-1")

        let requests = MockURLProtocol.capturedRequests
        XCTAssertEqual(requests.map(\.method), ["POST", "POST", "POST"])
        XCTAssertEqual(requests.map { $0.url?.path }, ["/api/v1/resolve", "/api/v1/tasks", "/api/v1/tasks"])
        XCTAssertEqual(try decodeJSONObject(from: requests[0].bodyData)["req"]?["url"], .string("https://gopeed.test/file.iso"))
        XCTAssertEqual(try decodeJSONObject(from: requests[1].bodyData)["rid"], .string("rid-1"))
        XCTAssertEqual(try decodeJSONObject(from: requests[2].bodyData)["req"]?["url"], .string("https://gopeed.test/direct.zip"))
    }

    func testCreateTaskBatchEndpoint() async throws {
        MockURLProtocol.reset { request in
            let body = #"{"code":0,"msg":"","data":{"taskIds":["batch-1","batch-2"],"parentId":"parent-9"}}"#
            return (try self.makeResponse(url: try XCTUnwrap(request.url)), Data(body.utf8))
        }

        let response = try await makeClient().createTaskBatch(
            CreateTaskBatchRequest(
                reqs: [DownloadRequest(url: "https://gopeed.test/a.bin"), DownloadRequest(url: "https://gopeed.test/b.bin")],
                opts: DownloadOptions(path: "/downloads/batch")
            )
        )
        XCTAssertEqual(response.taskIds, ["batch-1", "batch-2"])
        XCTAssertEqual(response.parentId, "parent-9")

        let request = try XCTUnwrap(MockURLProtocol.capturedRequests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.url?.path, "/api/v1/tasks/batch")
        let reqItems = try XCTUnwrap(try decodeJSONObject(from: request.bodyData)["reqs"]?.arrayValue)
        XCTAssertEqual(reqItems.count, 2)
        XCTAssertEqual(reqItems[0]["req"]?["url"], .string("https://gopeed.test/a.bin"))

        MockURLProtocol.reset { req in
            (try self.makeResponse(url: try XCTUnwrap(req.url)), Data(#"{"code":0,"msg":"","data":["legacy-1","legacy-2"]}"#.utf8))
        }
        let legacyResponse = try await makeClient().createTaskBatch(
            CreateTaskBatchRequest(reqs: [DownloadRequest(url: "https://gopeed.test/c.bin")])
        )
        XCTAssertEqual(legacyResponse.taskIds, ["legacy-1", "legacy-2"])
        XCTAssertNil(legacyResponse.parentId)
    }

    func testPatchTaskAndPutConfigEndpoints() async throws {
        MockURLProtocol.reset { request in
            (try self.makeResponse(url: try XCTUnwrap(request.url)), Data(#"{"code":0,"msg":"","data":null}"#.utf8))
        }

        let client = try makeClient()
        try await client.patchTask(id: "task-9", request: PatchTaskRequest(opts: DownloadOptions(name: "renamed.bin")))

        let config = DownloaderStoreConfig(rawJSON: [
            "downloadDir": .string("/downloads/new"),
            "maxRunning": .int(8),
            "api": .object(["token": .string("keep-secret")])
        ])
        try await client.putConfig(config)

        let requests = MockURLProtocol.capturedRequests
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests[0].method, "PATCH")
        XCTAssertEqual(requests[0].url?.path, "/api/v1/tasks/task-9")
        XCTAssertEqual(try decodeJSONObject(from: requests[0].bodyData)["opts"]?["name"], .string("renamed.bin"))

        XCTAssertEqual(requests[1].method, "PUT")
        XCTAssertEqual(requests[1].url?.path, "/api/v1/config")
        let configBody = try decodeJSONObject(from: requests[1].bodyData)
        XCTAssertEqual(configBody["downloadDir"], .string("/downloads/new"))
        XCTAssertEqual(configBody["maxRunning"], .int(8))
        XCTAssertEqual(configBody["api"], .object(["token": .string("keep-secret")]))
    }

    func testGetTaskStatsAndInstallExtensionEndpoints() async throws {
        MockURLProtocol.reset { request in
            let url = try XCTUnwrap(request.url)
            let body = url.path == "/api/v1/tasks/task-9/stats"
                ? #"{"code":0,"msg":"","data":{"totalPeers":40,"activePeers":12,"connectedSeeders":7,"seedBytes":4096,"seedRatio":1.25,"seedTime":600}}"#
                : #"{"code":0,"msg":"","data":"community@sample-ext"}"#
            return (try self.makeResponse(url: url), Data(body.utf8))
        }

        let client = try makeClient()
        let stats = try await client.getTaskStats(id: "task-9")
        XCTAssertEqual(stats.totalPeers, 40)
        XCTAssertEqual(stats.activePeers, 12)
        XCTAssertEqual(stats.connectedSeeders, 7)
        XCTAssertEqual(try XCTUnwrap(stats.seedRatio), 1.25, accuracy: 0.0001)

        let installedID = try await client.installExtension(
            InstallExtensionRequest(url: "https://github.com/example/sample-ext.git", devMode: true)
        )
        XCTAssertEqual(installedID, "community@sample-ext")

        let requests = MockURLProtocol.capturedRequests
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(requests[0].method, "GET")
        XCTAssertEqual(requests[0].url?.path, "/api/v1/tasks/task-9/stats")
        XCTAssertEqual(requests[1].method, "POST")
        XCTAssertEqual(requests[1].url?.path, "/api/v1/extensions")
        let installBody = try decodeJSONObject(from: requests[1].bodyData)
        XCTAssertEqual(installBody["url"], .string("https://github.com/example/sample-ext.git"))
        XCTAssertEqual(installBody["devMode"], .bool(true))
    }

    // MARK: - Helpers

    private func makeClient(apiToken: String? = "test-token-123") throws -> URLSessionGopeedAPIClient {
        let baseURL = try XCTUnwrap(URL(string: "http://gopeed.test:9999"))
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSessionGopeedAPIClient(baseURL: baseURL, apiToken: apiToken, session: URLSession(configuration: config))
    }

    private func makeResponse(url: URL, statusCode: Int = 200) throws -> HTTPURLResponse {
        try XCTUnwrap(
            HTTPURLResponse(
                url: url,
                statusCode: statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"]
            )
        )
    }

    private func percentEncodedPath(of request: CapturedRequest) throws -> String {
        let url = try XCTUnwrap(request.url)
        return try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)).percentEncodedPath
    }

    private func decodeJSONObject(from data: Data?) throws -> [String: JSONValue] {
        try JSONDecoder().decode([String: JSONValue].self, from: try XCTUnwrap(data))
    }
}
