// swiftlint:disable file_length
import Foundation

// MARK: - Lossy Numeric Decoding Helpers

private extension KeyedDecodingContainer {
    func decodeLossyInt(forKey key: Key, default defaultValue: Int = 0) -> Int {
        decodeLossyIntIfPresent(forKey: key) ?? defaultValue
    }

    func decodeLossyIntIfPresent(forKey key: Key) -> Int? {
        if let intValue = try? decodeIfPresent(Int.self, forKey: key) {
            return intValue
        }
        if let doubleValue = try? decodeIfPresent(Double.self, forKey: key), doubleValue.isFinite {
            return Int(doubleValue)
        }
        return nil
    }

    func decodeLossyInt64(forKey key: Key, default defaultValue: Int64 = 0) -> Int64 {
        decodeLossyInt64IfPresent(forKey: key) ?? defaultValue
    }

    func decodeLossyInt64IfPresent(forKey key: Key) -> Int64? {
        if let int64Value = try? decodeIfPresent(Int64.self, forKey: key) {
            return int64Value
        }
        if let doubleValue = try? decodeIfPresent(Double.self, forKey: key), doubleValue.isFinite {
            return Int64(doubleValue)
        }
        return nil
    }

    func decodeLossyDouble(forKey key: Key, default defaultValue: Double = 0) -> Double {
        decodeLossyDoubleIfPresent(forKey: key) ?? defaultValue
    }

    func decodeLossyDoubleIfPresent(forKey key: Key) -> Double? {
        if let doubleValue = try? decodeIfPresent(Double.self, forKey: key) {
            return doubleValue
        }
        if let int64Value = try? decodeIfPresent(Int64.self, forKey: key) {
            return Double(int64Value)
        }
        return nil
    }

    func decodeLossyIntArrayIfPresent(forKey key: Key) -> [Int]? {
        if let ints = try? decodeIfPresent([Int].self, forKey: key) {
            return ints
        }
        if let doubles = try? decodeIfPresent([Double].self, forKey: key) {
            return doubles.compactMap { $0.isFinite ? Int($0) : nil }
        }
        return nil
    }
}

// MARK: - API Envelope

/// Envelope returned by every Gopeed REST API endpoint.
/// Supports both `msg` and `message` fields emitted by live Gopeed 2.0.0 servers.
public struct APIResponse<T: Decodable>: Decodable {
    public let code: Int
    public let msg: String?
    public let message: String?
    public let data: T?

    public var isSuccess: Bool {
        code == 0
    }

    public var errorMessage: String {
        if let message = message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
            return message
        }
        if let msg = msg?.trimmingCharacters(in: .whitespacesAndNewlines), !msg.isEmpty {
            return msg
        }
        return "Server returned error code \(code)."
    }

    private enum CodingKeys: String, CodingKey {
        case code, msg, message, data
    }

    public init(code: Int, msg: String? = nil, message: String? = nil, data: T? = nil) {
        self.code = code
        self.msg = msg
        self.message = message
        self.data = data
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.code = container.decodeLossyInt(forKey: .code, default: -1)
        self.msg = try container.decodeIfPresent(String.self, forKey: .msg)
        self.message = try container.decodeIfPresent(String.self, forKey: .message)
        if T.self == EmptyData.self {
            self.data = EmptyData() as? T
        } else {
            self.data = try container.decodeIfPresent(T.self, forKey: .data)
        }
    }
}

extension APIResponse: Sendable where T: Sendable {}

/// Placeholder payload for void Gopeed endpoints (`data: null` or omitted).
public struct EmptyData: Codable, Hashable, Sendable {
    public init() {}

    public init(from decoder: Decoder) throws {}

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encodeNil()
    }
}

// MARK: - Server Info

public struct ServerInfo: Codable, Hashable, Sendable {
    public let version: String
    public let runtime: String
    public let os: String
    public let arch: String
    public let inDocker: Bool?

    public init(
        version: String,
        runtime: String,
        os: String,
        arch: String,
        inDocker: Bool? = nil
    ) {
        self.version = version
        self.runtime = runtime
        self.os = os
        self.arch = arch
        self.inDocker = inDocker
    }
}

// MARK: - Task Enums

public enum TaskProtocol: Codable, Hashable, Sendable {
    case http
    // swiftlint:disable:next identifier_name
    case bt
    case other(String)

    public var rawValue: String {
        switch self {
        case .http: return "http"
        case .bt: return "bt"
        case .other(let value): return value
        }
    }

    public init(rawValue: String) {
        switch rawValue.lowercased() {
        case "http": self = .http
        case "bt": self = .bt
        default: self = .other(rawValue)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self.init(rawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var displayName: String {
        switch self {
        case .http: return "HTTP"
        case .bt: return "BitTorrent"
        case .other(let value): return value.isEmpty ? "Unknown" : value.uppercased()
        }
    }

    public var systemImage: String {
        switch self {
        case .http: return "arrow.down.circle"
        case .bt: return "antenna.radiowaves.left.and.right"
        case .other: return "doc"
        }
    }
}

public enum TaskStatus: String, Codable, Hashable, Sendable, CaseIterable {
    case ready
    case running
    case pause
    case wait
    case error
    case done

    public var isActive: Bool {
        switch self {
        case .running, .ready, .wait:
            return true
        case .pause, .error, .done:
            return false
        }
    }

    public var canPause: Bool {
        self == .running || self == .ready || self == .wait
    }

    public var canResume: Bool {
        self == .pause || self == .error || self == .ready
    }

    public var displayName: String {
        switch self {
        case .ready: return "Ready"
        case .running: return "Downloading"
        case .pause: return "Paused"
        case .wait: return "Waiting"
        case .error: return "Error"
        case .done: return "Completed"
        }
    }

    public var systemImage: String {
        switch self {
        case .ready: return "clock"
        case .running: return "arrow.down.circle.fill"
        case .pause: return "pause.circle.fill"
        case .wait: return "hourglass"
        case .error: return "exclamationmark.triangle.fill"
        case .done: return "checkmark.circle.fill"
        }
    }
}

public enum ExtractStatus: String, Codable, Hashable, Sendable, CaseIterable {
    case none = ""
    case queued
    case waitingParts
    case extracting
    case done
    case error

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self)) ?? ""
        self = ExtractStatus(rawValue: raw) ?? .none
    }

    public var displayName: String {
        switch self {
        case .none: return "Not Extracted"
        case .queued: return "Queued for Extraction"
        case .waitingParts: return "Waiting for Parts"
        case .extracting: return "Extracting"
        case .done: return "Extracted"
        case .error: return "Extraction Failed"
        }
    }
}

// MARK: - Task Progress & Request Models

public struct TaskProgress: Codable, Hashable, Sendable {
    public var used: Int64
    public var speed: Int64
    public var downloaded: Int64
    public var uploadSpeed: Int64
    public var uploaded: Int64
    public var extractStatus: ExtractStatus?
    public var extractProgress: Double?
    public var multiPartBaseName: String?
    public var multiPartNumber: Int?
    public var multiPartIsFirst: Bool?

    private enum CodingKeys: String, CodingKey {
        case used, speed, downloaded, uploadSpeed, uploaded
        case extractStatus, extractProgress
        case multiPartBaseName, multiPartNumber, multiPartIsFirst
    }

    public init(
        used: Int64 = 0,
        speed: Int64 = 0,
        downloaded: Int64 = 0,
        uploadSpeed: Int64 = 0,
        uploaded: Int64 = 0,
        extractStatus: ExtractStatus? = nil,
        extractProgress: Double? = nil,
        multiPartBaseName: String? = nil,
        multiPartNumber: Int? = nil,
        multiPartIsFirst: Bool? = nil
    ) {
        self.used = used
        self.speed = speed
        self.downloaded = downloaded
        self.uploadSpeed = uploadSpeed
        self.uploaded = uploaded
        self.extractStatus = extractStatus
        self.extractProgress = extractProgress
        self.multiPartBaseName = multiPartBaseName
        self.multiPartNumber = multiPartNumber
        self.multiPartIsFirst = multiPartIsFirst
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.used = container.decodeLossyInt64(forKey: .used)
        self.speed = container.decodeLossyInt64(forKey: .speed)
        self.downloaded = container.decodeLossyInt64(forKey: .downloaded)
        self.uploadSpeed = container.decodeLossyInt64(forKey: .uploadSpeed)
        self.uploaded = container.decodeLossyInt64(forKey: .uploaded)
        self.extractStatus = try container.decodeIfPresent(ExtractStatus.self, forKey: .extractStatus)
        self.extractProgress = container.decodeLossyDoubleIfPresent(forKey: .extractProgress)
        self.multiPartBaseName = try container.decodeIfPresent(String.self, forKey: .multiPartBaseName)
        self.multiPartNumber = container.decodeLossyIntIfPresent(forKey: .multiPartNumber)
        self.multiPartIsFirst = try container.decodeIfPresent(Bool.self, forKey: .multiPartIsFirst)
    }
}

public enum RequestProxyMode: String, Codable, Hashable, Sendable, CaseIterable {
    case follow
    case none
    case custom
}

public struct RequestProxy: Codable, Hashable, Sendable {
    public var mode: RequestProxyMode
    public var scheme: String?
    public var host: String?
    public var usr: String?
    public var pwd: String?

    public init(
        mode: RequestProxyMode,
        scheme: String? = nil,
        host: String? = nil,
        usr: String? = nil,
        pwd: String? = nil
    ) {
        self.mode = mode
        self.scheme = scheme
        self.host = host
        self.usr = usr
        self.pwd = pwd
    }
}

public enum HttpMethod: String, Codable, Hashable, Sendable, CaseIterable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case delete = "DELETE"
    case patch = "PATCH"
    case head = "HEAD"
    case options = "OPTIONS"
    case connect = "CONNECT"
    case trace = "TRACE"
}

public struct HttpReqExtra: Codable, Hashable, Sendable {
    public var method: HttpMethod?
    public var header: [String: String]?
    public var body: String?

    public init(method: HttpMethod? = nil, header: [String: String]? = nil, body: String? = nil) {
        self.method = method
        self.header = header
        self.body = body
    }
}

public struct BtReqExtra: Codable, Hashable, Sendable {
    public var trackers: [String]?

    public init(trackers: [String]? = nil) {
        self.trackers = trackers
    }
}

/// Union type representing OpenAPI `ReqExtra` (`HttpReqExtra | BtReqExtra`) with raw fallback.
public enum ReqExtra: Codable, Hashable, Sendable {
    case http(HttpReqExtra)
    // swiftlint:disable:next identifier_name
    case bt(BtReqExtra)
    case raw([String: JSONValue])

    public var http: HttpReqExtra? {
        if case .http(let value) = self { return value }
        return nil
    }

    // swiftlint:disable:next identifier_name
    public var bt: BtReqExtra? {
        if case .bt(let value) = self { return value }
        return nil
    }

    public init(from decoder: Decoder) throws {
        let single = try decoder.singleValueContainer()
        let rawDict = try single.decode([String: JSONValue].self)

        if rawDict["trackers"] != nil, let btValue = try? JSONValue.object(rawDict).decode(BtReqExtra.self) {
            self = .bt(btValue)
        } else if rawDict["method"] != nil || rawDict["header"] != nil || rawDict["body"] != nil,
                  let httpValue = try? JSONValue.object(rawDict).decode(HttpReqExtra.self) {
            self = .http(httpValue)
        } else {
            self = .raw(rawDict)
        }
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .http(let value):
            try value.encode(to: encoder)
        case .bt(let value):
            try value.encode(to: encoder)
        case .raw(let value):
            try value.encode(to: encoder)
        }
    }
}

public struct DownloadRequest: Codable, Hashable, Sendable {
    public var url: String
    public var rawUrl: String?
    public var extra: ReqExtra?
    public var labels: [String: String]?
    public var proxy: RequestProxy?
    public var skipVerifyCert: Bool?

    public init(
        url: String,
        rawUrl: String? = nil,
        extra: ReqExtra? = nil,
        labels: [String: String]? = nil,
        proxy: RequestProxy? = nil,
        skipVerifyCert: Bool? = nil
    ) {
        self.url = url
        self.rawUrl = rawUrl
        self.extra = extra
        self.labels = labels
        self.proxy = proxy
        self.skipVerifyCert = skipVerifyCert
    }
}

public struct FileInfo: Codable, Hashable, Sendable {
    public var name: String
    public var path: String
    public var size: Int64
    public var ctime: String?
    public var req: DownloadRequest?

    private enum CodingKeys: String, CodingKey {
        case name, path, size, ctime, req
    }

    public init(
        name: String,
        path: String = "",
        size: Int64 = 0,
        ctime: String? = nil,
        req: DownloadRequest? = nil
    ) {
        self.name = name
        self.path = path
        self.size = size
        self.ctime = ctime
        self.req = req
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.path = try container.decodeIfPresent(String.self, forKey: .path) ?? ""
        self.size = container.decodeLossyInt64(forKey: .size)
        self.ctime = try container.decodeIfPresent(String.self, forKey: .ctime)
        self.req = try container.decodeIfPresent(DownloadRequest.self, forKey: .req)
    }

    public var fullPath: String {
        path.isEmpty ? name : "\(path)/\(name)"
    }
}

public struct ResourceInfo: Codable, Hashable, Sendable {
    public var name: String
    public var size: Int64
    public var range: Bool
    public var files: [FileInfo]
    public var hash: String?

    private enum CodingKeys: String, CodingKey {
        case name, size, range, files, hash
    }

    public init(
        name: String = "",
        size: Int64 = 0,
        range: Bool = false,
        files: [FileInfo] = [],
        hash: String? = nil
    ) {
        self.name = name
        self.size = size
        self.range = range
        self.files = files
        self.hash = hash
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.size = container.decodeLossyInt64(forKey: .size)
        self.range = try container.decodeIfPresent(Bool.self, forKey: .range) ?? false
        self.files = try container.decodeIfPresent([FileInfo].self, forKey: .files) ?? []
        self.hash = try container.decodeIfPresent(String.self, forKey: .hash)
    }
}

public struct HttpOptsExtra: Codable, Hashable, Sendable {
    public var connections: Int?
    public var autoTorrent: Bool?
    public var deleteTorrentAfterDownload: Bool?
    public var autoExtract: Bool?
    public var archivePassword: String?
    public var deleteAfterExtract: Bool?

    private enum CodingKeys: String, CodingKey {
        case connections, autoTorrent, deleteTorrentAfterDownload
        case autoExtract, archivePassword, deleteAfterExtract
    }

    public init(
        connections: Int? = nil,
        autoTorrent: Bool? = nil,
        deleteTorrentAfterDownload: Bool? = nil,
        autoExtract: Bool? = nil,
        archivePassword: String? = nil,
        deleteAfterExtract: Bool? = nil
    ) {
        self.connections = connections
        self.autoTorrent = autoTorrent
        self.deleteTorrentAfterDownload = deleteTorrentAfterDownload
        self.autoExtract = autoExtract
        self.archivePassword = archivePassword
        self.deleteAfterExtract = deleteAfterExtract
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.connections = container.decodeLossyIntIfPresent(forKey: .connections)
        self.autoTorrent = try container.decodeIfPresent(Bool.self, forKey: .autoTorrent)
        self.deleteTorrentAfterDownload = try container.decodeIfPresent(Bool.self, forKey: .deleteTorrentAfterDownload)
        self.autoExtract = try container.decodeIfPresent(Bool.self, forKey: .autoExtract)
        self.archivePassword = try container.decodeIfPresent(String.self, forKey: .archivePassword)
        self.deleteAfterExtract = try container.decodeIfPresent(Bool.self, forKey: .deleteAfterExtract)
    }
}

public struct DownloadOptions: Codable, Hashable, Sendable {
    public var name: String?
    public var path: String?
    public var selectFiles: [Int]?
    public var extra: HttpOptsExtra?
    public var size: Int64?
    public var skipAutoCategorize: Bool?

    private enum CodingKeys: String, CodingKey {
        case name, path, selectFiles, extra, size, skipAutoCategorize
    }

    public init(
        name: String? = nil,
        path: String? = nil,
        selectFiles: [Int]? = nil,
        extra: HttpOptsExtra? = nil,
        size: Int64? = nil,
        skipAutoCategorize: Bool? = nil
    ) {
        self.name = name
        self.path = path
        self.selectFiles = selectFiles
        self.extra = extra
        self.size = size
        self.skipAutoCategorize = skipAutoCategorize
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try container.decodeIfPresent(String.self, forKey: .name)
        self.path = try container.decodeIfPresent(String.self, forKey: .path)
        self.selectFiles = container.decodeLossyIntArrayIfPresent(forKey: .selectFiles)
        self.extra = try? container.decodeIfPresent(HttpOptsExtra.self, forKey: .extra)
        self.size = container.decodeLossyInt64IfPresent(forKey: .size)
        self.skipAutoCategorize = try container.decodeIfPresent(Bool.self, forKey: .skipAutoCategorize)
    }
}

public struct TaskMeta: Codable, Hashable, Sendable {
    public var req: DownloadRequest
    public var res: ResourceInfo?
    public var opts: DownloadOptions?

    public init(req: DownloadRequest, res: ResourceInfo? = nil, opts: DownloadOptions? = nil) {
        self.req = req
        self.res = res
        self.opts = opts
    }
}

// MARK: - Gopeed Task & Stats

public struct GopeedTask: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public var protocolType: TaskProtocol
    public var name: String
    public var meta: TaskMeta
    public var status: TaskStatus
    public var uploading: Bool
    public var progress: TaskProgress
    public var size: Int64?
    public var createdAt: String
    public var updatedAt: String
    public var doneAt: String?
    public var needsPreparation: Bool?

    private enum CodingKeys: String, CodingKey {
        case id
        case protocolType = "protocol"
        case name, meta, status, uploading, progress, size
        case createdAt, updatedAt, doneAt, needsPreparation
    }

    public init(
        id: String,
        protocolType: TaskProtocol,
        name: String,
        meta: TaskMeta,
        status: TaskStatus,
        uploading: Bool = false,
        progress: TaskProgress = TaskProgress(),
        size: Int64? = nil,
        createdAt: String,
        updatedAt: String,
        doneAt: String? = nil,
        needsPreparation: Bool? = nil
    ) {
        self.id = id
        self.protocolType = protocolType
        self.name = name
        self.meta = meta
        self.status = status
        self.uploading = uploading
        self.progress = progress
        self.size = size
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.doneAt = doneAt
        self.needsPreparation = needsPreparation
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.protocolType = try container.decode(TaskProtocol.self, forKey: .protocolType)
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        self.meta = try container.decode(TaskMeta.self, forKey: .meta)
        self.status = try container.decode(TaskStatus.self, forKey: .status)
        self.uploading = try container.decodeIfPresent(Bool.self, forKey: .uploading) ?? false
        self.progress = try container.decodeIfPresent(TaskProgress.self, forKey: .progress) ?? TaskProgress()
        self.size = container.decodeLossyInt64IfPresent(forKey: .size)
        self.createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        self.updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt) ?? ""
        self.doneAt = try container.decodeIfPresent(String.self, forKey: .doneAt)
        self.needsPreparation = try container.decodeIfPresent(Bool.self, forKey: .needsPreparation)
    }

    public var displayName: String {
        let candidates: [String?] = [
            name,
            meta.opts?.name,
            meta.res?.name,
            meta.res?.files.first?.name,
            URL(string: meta.req.url)?.lastPathComponent,
            meta.req.url,
            id
        ]
        for candidate in candidates {
            if let value = candidate?.trimmingCharacters(in: .whitespacesAndNewlines),
               !value.isEmpty, value != "/" {
                return value
            }
        }
        return id
    }

    public var totalSize: Int64 {
        if let size, size > 0 { return size }
        if let resSize = meta.res?.size, resSize > 0 { return resSize }
        if let optsSize = meta.opts?.size, optsSize > 0 { return optsSize }
        return size ?? meta.res?.size ?? meta.opts?.size ?? 0
    }

    public var fractionCompleted: Double {
        if status == .done { return 1.0 }
        guard totalSize > 0 else { return 0.0 }
        return min(1.0, max(0.0, Double(progress.downloaded) / Double(totalSize)))
    }

    public var estimatedTimeRemaining: TimeInterval? {
        guard status == .running, progress.speed > 0, totalSize > progress.downloaded else {
            return nil
        }
        return Double(totalSize - progress.downloaded) / Double(progress.speed)
    }

    public var elapsedSeconds: TimeInterval {
        Double(progress.used) / 1_000_000_000.0
    }

    public var createdDate: Date? {
        GopeedDateParser.parse(createdAt)
    }

    public var updatedDate: Date? {
        GopeedDateParser.parse(updatedAt)
    }

    public var doneDate: Date? {
        doneAt.flatMap { GopeedDateParser.parse($0) }
    }
}

public struct TaskBtStats: Codable, Hashable, Sendable {
    public var totalPeers: Int?
    public var activePeers: Int?
    public var connectedSeeders: Int?
    public var seedBytes: Int64?
    public var seedRatio: Double?
    public var seedTime: Int64?

    private enum CodingKeys: String, CodingKey {
        case totalPeers, activePeers, connectedSeeders, seedBytes, seedRatio, seedTime
    }

    private enum EnvelopeKeys: String, CodingKey {
        case snapshot, runtime
    }

    public init(
        totalPeers: Int? = nil,
        activePeers: Int? = nil,
        connectedSeeders: Int? = nil,
        seedBytes: Int64? = nil,
        seedRatio: Double? = nil,
        seedTime: Int64? = nil
    ) {
        self.totalPeers = totalPeers
        self.activePeers = activePeers
        self.connectedSeeders = connectedSeeders
        self.seedBytes = seedBytes
        self.seedRatio = seedRatio
        self.seedTime = seedTime
    }

    public init(from decoder: Decoder) throws {
        let top = try decoder.container(keyedBy: CodingKeys.self)
        let envelope = try decoder.container(keyedBy: EnvelopeKeys.self)
        let runtime = try? envelope.nestedContainer(keyedBy: CodingKeys.self, forKey: .runtime)
        let snapshot = try? envelope.nestedContainer(keyedBy: CodingKeys.self, forKey: .snapshot)

        self.totalPeers = runtime?.decodeLossyIntIfPresent(forKey: .totalPeers)
            ?? snapshot?.decodeLossyIntIfPresent(forKey: .totalPeers)
            ?? top.decodeLossyIntIfPresent(forKey: .totalPeers)
        self.activePeers = runtime?.decodeLossyIntIfPresent(forKey: .activePeers)
            ?? snapshot?.decodeLossyIntIfPresent(forKey: .activePeers)
            ?? top.decodeLossyIntIfPresent(forKey: .activePeers)
        self.connectedSeeders = runtime?.decodeLossyIntIfPresent(forKey: .connectedSeeders)
            ?? snapshot?.decodeLossyIntIfPresent(forKey: .connectedSeeders)
            ?? top.decodeLossyIntIfPresent(forKey: .connectedSeeders)
        self.seedBytes = runtime?.decodeLossyInt64IfPresent(forKey: .seedBytes)
            ?? snapshot?.decodeLossyInt64IfPresent(forKey: .seedBytes)
            ?? top.decodeLossyInt64IfPresent(forKey: .seedBytes)
        self.seedRatio = runtime?.decodeLossyDoubleIfPresent(forKey: .seedRatio)
            ?? snapshot?.decodeLossyDoubleIfPresent(forKey: .seedRatio)
            ?? top.decodeLossyDoubleIfPresent(forKey: .seedRatio)
        self.seedTime = runtime?.decodeLossyInt64IfPresent(forKey: .seedTime)
            ?? snapshot?.decodeLossyInt64IfPresent(forKey: .seedTime)
            ?? top.decodeLossyInt64IfPresent(forKey: .seedTime)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(totalPeers, forKey: .totalPeers)
        try container.encodeIfPresent(activePeers, forKey: .activePeers)
        try container.encodeIfPresent(connectedSeeders, forKey: .connectedSeeders)
        try container.encodeIfPresent(seedBytes, forKey: .seedBytes)
        try container.encodeIfPresent(seedRatio, forKey: .seedRatio)
        try container.encodeIfPresent(seedTime, forKey: .seedTime)
    }
}

// MARK: - Task Mutation Requests

public struct ResolveRequest: Codable, Hashable, Sendable {
    public var req: DownloadRequest
    public var opts: DownloadOptions?

    public init(req: DownloadRequest, opts: DownloadOptions? = nil) {
        self.req = req
        self.opts = opts
    }
}

public struct ResolveResult: Codable, Hashable, Sendable {
    public let id: String
    public let res: ResourceInfo

    public init(id: String, res: ResourceInfo) {
        self.id = id
        self.res = res
    }
}

public struct CreateTaskWithResolve: Codable, Hashable, Sendable {
    public var rid: String
    public var opts: DownloadOptions?

    public init(rid: String, opts: DownloadOptions? = nil) {
        self.rid = rid
        self.opts = opts
    }
}

public struct CreateTaskWithRequest: Codable, Hashable, Sendable {
    public var req: DownloadRequest
    public var opts: DownloadOptions?

    public init(req: DownloadRequest, opts: DownloadOptions? = nil) {
        self.req = req
        self.opts = opts
    }
}

public struct CreateTaskBatchItem: Codable, Hashable, Sendable {
    public var req: DownloadRequest?
    public var rid: String?
    public var opts: DownloadOptions?

    public init(
        req: DownloadRequest? = nil,
        rid: String? = nil,
        opts: DownloadOptions? = nil
    ) {
        self.req = req
        self.rid = rid
        self.opts = opts
    }
}

public struct CreateTaskBatchRequest: Codable, Hashable, Sendable {
    public var reqs: [CreateTaskBatchItem]
    public var opts: DownloadOptions?

    public init(reqs: [CreateTaskBatchItem], opts: DownloadOptions? = nil) {
        self.reqs = reqs
        self.opts = opts
    }

    public init(reqs: [DownloadRequest], opts: DownloadOptions? = nil) {
        self.reqs = reqs.map { CreateTaskBatchItem(req: $0) }
        self.opts = opts
    }
}

public struct BatchCreateResponse: Codable, Hashable, Sendable {
    public var taskIds: [String]
    public var parentId: String?

    private enum CodingKeys: String, CodingKey {
        case taskIds
        case parentId
    }

    public init(taskIds: [String] = [], parentId: String? = nil) {
        self.taskIds = taskIds
        self.parentId = parentId
    }

    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let legacyIDs = try? single.decode([String].self) {
            self.taskIds = legacyIDs
            self.parentId = nil
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.taskIds = try container.decodeIfPresent([String].self, forKey: .taskIds) ?? []
        self.parentId = try container.decodeIfPresent(String.self, forKey: .parentId)
    }
}

public struct PatchTaskRequest: Codable, Hashable, Sendable {
    public var req: DownloadRequest?
    public var opts: DownloadOptions?

    public init(req: DownloadRequest? = nil, opts: DownloadOptions? = nil) {
        self.req = req
        self.opts = opts
    }
}

// MARK: - Extensions

public struct ExtensionRepository: Codable, Hashable, Sendable {
    public var url: String
    public var directory: String?

    public init(url: String, directory: String? = nil) {
        self.url = url
        self.directory = directory
    }
}

public struct ExtensionMatch: Codable, Hashable, Sendable {
    public var urls: [String]?
    public var labels: [String]?

    public init(urls: [String]? = nil, labels: [String]? = nil) {
        self.urls = urls
        self.labels = labels
    }
}

public struct ExtensionScript: Codable, Hashable, Sendable {
    public var event: String
    public var match: ExtensionMatch?
    public var entry: String

    public init(event: String, match: ExtensionMatch? = nil, entry: String) {
        self.event = event
        self.match = match
        self.entry = entry
    }
}

public enum SettingType: String, Codable, Hashable, Sendable, CaseIterable {
    case string
    case number
    case boolean
}

public struct ExtensionSettingOption: Codable, Hashable, Sendable {
    public var label: String
    public var value: JSONValue

    public init(label: String, value: JSONValue) {
        self.label = label
        self.value = value
    }
}

public struct ExtensionSetting: Codable, Hashable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var title: String
    public var description: String?
    public var required: Bool?
    public var type: SettingType
    public var value: JSONValue?
    public var options: [ExtensionSettingOption]?

    public init(
        name: String,
        title: String,
        description: String? = nil,
        required: Bool? = nil,
        type: SettingType,
        value: JSONValue? = nil,
        options: [ExtensionSettingOption]? = nil
    ) {
        self.name = name
        self.title = title
        self.description = description
        self.required = required
        self.type = type
        self.value = value
        self.options = options
    }
}

public struct GopeedExtension: Codable, Hashable, Identifiable, Sendable {
    public var id: String { identity }
    public var identity: String
    public var name: String
    public var author: String?
    public var title: String
    public var description: String?
    public var icon: String?
    public var version: String
    public var homepage: String?
    public var repository: ExtensionRepository?
    public var scripts: [ExtensionScript]?
    public var settings: [ExtensionSetting]?
    public var disabled: Bool?
    public var devMode: Bool?
    public var devPath: String?
    public var createdAt: String?
    public var updatedAt: String?

    public init(
        identity: String,
        name: String,
        author: String? = nil,
        title: String,
        description: String? = nil,
        icon: String? = nil,
        version: String,
        homepage: String? = nil,
        repository: ExtensionRepository? = nil,
        scripts: [ExtensionScript]? = nil,
        settings: [ExtensionSetting]? = nil,
        disabled: Bool? = nil,
        devMode: Bool? = nil,
        devPath: String? = nil,
        createdAt: String? = nil,
        updatedAt: String? = nil
    ) {
        self.identity = identity
        self.name = name
        self.author = author
        self.title = title
        self.description = description
        self.icon = icon
        self.version = version
        self.homepage = homepage
        self.repository = repository
        self.scripts = scripts
        self.settings = settings
        self.disabled = disabled
        self.devMode = devMode
        self.devPath = devPath
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var isEnabled: Bool {
        !(disabled ?? false)
    }

    public var createdDate: Date? {
        createdAt.flatMap { GopeedDateParser.parse($0) }
    }

    public var updatedDate: Date? {
        updatedAt.flatMap { GopeedDateParser.parse($0) }
    }
}

public struct InstallExtensionRequest: Codable, Hashable, Sendable {
    public var url: String
    public var devMode: Bool?

    public init(url: String, devMode: Bool? = nil) {
        self.url = url
        self.devMode = devMode
    }
}

public struct SwitchExtensionRequest: Codable, Hashable, Sendable {
    public var status: Bool

    public init(status: Bool) {
        self.status = status
    }
}

public struct UpdateExtensionSettingsRequest: Codable, Hashable, Sendable {
    public var settings: [String: JSONValue]

    public init(settings: [String: JSONValue]) {
        self.settings = settings
    }
}

public struct UpdateCheckExtensionResponse: Codable, Hashable, Sendable {
    public var newVersion: String

    public init(newVersion: String) {
        self.newVersion = newVersion
    }

    public var hasUpdate: Bool {
        !newVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

// MARK: - Downloader Configuration (Lossless)

public struct DownloaderProxyConfig: Codable, Hashable, Sendable {
    public var enable: Bool
    public var system: Bool?
    public var scheme: String?
    public var host: String?
    public var usr: String?
    public var pwd: String?

    public init(
        enable: Bool = false,
        system: Bool? = nil,
        scheme: String? = nil,
        host: String? = nil,
        usr: String? = nil,
        pwd: String? = nil
    ) {
        self.enable = enable
        self.system = system
        self.scheme = scheme
        self.host = host
        self.usr = usr
        self.pwd = pwd
    }
}

public struct WebhookConfig: Codable, Hashable, Sendable {
    public var enable: Bool
    public var urls: [String]?

    public init(enable: Bool = false, urls: [String]? = nil) {
        self.enable = enable
        self.urls = urls
    }
}

public struct ScriptConfig: Codable, Hashable, Sendable {
    public var enable: Bool
    public var paths: [String]?

    public init(enable: Bool = false, paths: [String]? = nil) {
        self.enable = enable
        self.paths = paths
    }
}

public struct AutoTorrentConfig: Codable, Hashable, Sendable {
    public var enable: Bool
    public var deleteAfterDownload: Bool?

    public init(enable: Bool = false, deleteAfterDownload: Bool? = nil) {
        self.enable = enable
        self.deleteAfterDownload = deleteAfterDownload
    }
}

public struct ArchiveConfig: Codable, Hashable, Sendable {
    public var autoExtract: Bool
    public var deleteAfterExtract: Bool?

    public init(autoExtract: Bool = false, deleteAfterExtract: Bool? = nil) {
        self.autoExtract = autoExtract
        self.deleteAfterExtract = deleteAfterExtract
    }
}

/// Lossless wrapper around Gopeed's `/api/v1/config` payload.
/// Preserves every server-owned key (`api`, `categories`, `githubMirror`, `extra`, etc.)
/// across `GET` -> edit -> `PUT` round trips.
public struct DownloaderStoreConfig: Codable, Hashable, Sendable {
    public var rawJSON: [String: JSONValue]

    public init(rawJSON: [String: JSONValue] = [:]) {
        self.rawJSON = rawJSON
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.rawJSON = try container.decode([String: JSONValue].self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawJSON)
    }

    public var downloadDir: String? {
        get { rawJSON["downloadDir"]?.stringValue }
        set { rawJSON["downloadDir"] = newValue.map(JSONValue.string) }
    }

    public var maxRunning: Int? {
        get { rawJSON["maxRunning"]?.intValue }
        set { rawJSON["maxRunning"] = newValue.map(JSONValue.int) }
    }

    public var protocolConfig: [String: JSONValue]? {
        get { rawJSON["protocolConfig"]?.objectValue }
        set { rawJSON["protocolConfig"] = newValue.map(JSONValue.object) }
    }

    public var extra: [String: JSONValue]? {
        get { rawJSON["extra"]?.objectValue }
        set { rawJSON["extra"] = newValue.map(JSONValue.object) }
    }

    public var httpConnections: Int? {
        get { rawJSON["protocolConfig"]?["http"]?["connections"]?.intValue }
        set {
            var proto = rawJSON["protocolConfig"]?.objectValue ?? [:]
            var http = proto["http"]?.objectValue ?? [:]
            if let newValue {
                http["connections"] = .int(newValue)
            } else {
                http.removeValue(forKey: "connections")
            }
            proto["http"] = .object(http)
            rawJSON["protocolConfig"] = .object(proto)
        }
    }

    public var proxy: DownloaderProxyConfig? {
        get { decodeSubConfig(DownloaderProxyConfig.self, forKey: "proxy") }
        set {
            mergeSubConfig(
                newValue,
                knownKeys: ["enable", "system", "scheme", "host", "usr", "pwd"],
                forKey: "proxy"
            )
        }
    }

    public var webhook: WebhookConfig? {
        get { decodeSubConfig(WebhookConfig.self, forKey: "webhook") }
        set {
            mergeSubConfig(
                newValue,
                knownKeys: ["enable", "urls"],
                forKey: "webhook"
            )
        }
    }

    public var script: ScriptConfig? {
        get { decodeSubConfig(ScriptConfig.self, forKey: "script") }
        set {
            mergeSubConfig(
                newValue,
                knownKeys: ["enable", "paths"],
                forKey: "script"
            )
        }
    }

    public var autoTorrent: AutoTorrentConfig? {
        get { decodeSubConfig(AutoTorrentConfig.self, forKey: "autoTorrent") }
        set {
            mergeSubConfig(
                newValue,
                knownKeys: ["enable", "deleteAfterDownload"],
                forKey: "autoTorrent"
            )
        }
    }

    public var archive: ArchiveConfig? {
        get { decodeSubConfig(ArchiveConfig.self, forKey: "archive") }
        set {
            mergeSubConfig(
                newValue,
                knownKeys: ["autoExtract", "deleteAfterExtract"],
                forKey: "archive"
            )
        }
    }

    public var autoDeleteMissingFileTasks: Bool? {
        get { rawJSON["autoDeleteMissingFileTasks"]?.boolValue }
        set { rawJSON["autoDeleteMissingFileTasks"] = newValue.map(JSONValue.bool) }
    }

    public var autoStartTasks: Bool? {
        get { rawJSON["autoStartTasks"]?.boolValue }
        set { rawJSON["autoStartTasks"] = newValue.map(JSONValue.bool) }
    }

    public var autoCategorize: Bool? {
        get { rawJSON["autoCategorize"]?.boolValue }
        set { rawJSON["autoCategorize"] = newValue.map(JSONValue.bool) }
    }

    /// Merges only keys that changed between `baseline` and `draft` onto `self`,
    /// recursively merging nested JSON objects key-by-key so untouched server fields survive.
    public func mergingModifiedTopLevelKeys(
        from draft: DownloaderStoreConfig,
        baseline: DownloaderStoreConfig
    ) -> DownloaderStoreConfig {
        let merged = Self.mergeObjectChanges(
            base: rawJSON,
            draft: draft.rawJSON,
            baseline: baseline.rawJSON
        )
        return DownloaderStoreConfig(rawJSON: merged)
    }

    private func decodeSubConfig<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let value = rawJSON[key], !value.isNull else { return nil }
        return try? value.decode(type)
    }

    private mutating func mergeSubConfig<T: Encodable>(
        _ value: T?,
        knownKeys: [String],
        forKey key: String
    ) {
        guard let value else {
            rawJSON.removeValue(forKey: key)
            return
        }
        guard let encoded = try? JSONValue.from(value),
              case .object(let encodedDict) = encoded else {
            return
        }

        var merged = rawJSON[key]?.objectValue ?? [:]
        for knownKey in knownKeys {
            if let updatedValue = encodedDict[knownKey] {
                merged[knownKey] = updatedValue
            } else if let existingValue = merged[knownKey], !existingValue.isNull {
                merged.removeValue(forKey: knownKey)
            }
        }
        for (encodedKey, encodedValue) in encodedDict where merged[encodedKey] == nil {
            merged[encodedKey] = encodedValue
        }
        rawJSON[key] = .object(merged)
    }

    private static func mergeObjectChanges(
        base: [String: JSONValue],
        draft: [String: JSONValue],
        baseline: [String: JSONValue]
    ) -> [String: JSONValue] {
        var result = base
        let allKeys = Set(draft.keys).union(baseline.keys)

        for key in allKeys {
            let draftValue = draft[key]
            let baselineValue = baseline[key]
            guard draftValue != baselineValue else { continue }

            guard let draftValue else {
                result.removeValue(forKey: key)
                continue
            }

            if case .object(let draftObject) = draftValue,
               case .object(let baseObject) = result[key] {
                let baselineObject = baselineValue?.objectValue ?? [:]
                result[key] = .object(
                    mergeObjectChanges(
                        base: baseObject,
                        draft: draftObject,
                        baseline: baselineObject
                    )
                )
            } else {
                result[key] = draftValue
            }
        }

        return result
    }
}
