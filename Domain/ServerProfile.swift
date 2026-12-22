import Foundation

/// Validation errors raised when normalizing a Gopeed server URL.
public enum HostURLValidationError: LocalizedError, Equatable, Sendable {
    case emptyURL
    case invalidURL
    case unsupportedScheme(String)
    case missingHost

    public var errorDescription: String? {
        switch self {
        case .emptyURL:
            return "Server URL cannot be empty."
        case .invalidURL:
            return "Enter a valid server URL (for example, https://gopeed.example.com:9999)."
        case .unsupportedScheme(let scheme):
            if scheme.isEmpty {
                return "Server URL must start with http:// or https://."
            }
            return "Unsupported URL scheme '\(scheme)'. Use http:// or https://."
        case .missingHost:
            return "Server URL must include a hostname or IP address."
        }
    }
}

/// Validates and normalizes user-entered Gopeed server URLs.
public enum HostURLNormalizer {
    /// Validates that `rawInput` uses `http` or `https`, contains a non-empty host,
    /// strips trailing slashes, and returns the normalized `URL`.
    public static func normalize(_ rawInput: String) throws -> URL {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw HostURLValidationError.emptyURL
        }

        guard trimmed.contains("://") else {
            throw HostURLValidationError.unsupportedScheme("")
        }

        guard var components = URLComponents(string: trimmed) else {
            throw HostURLValidationError.invalidURL
        }

        guard let rawScheme = components.scheme, !rawScheme.isEmpty else {
            throw HostURLValidationError.unsupportedScheme("")
        }

        let scheme = rawScheme.lowercased()
        guard scheme == "http" || scheme == "https" else {
            throw HostURLValidationError.unsupportedScheme(rawScheme)
        }
        components.scheme = scheme

        guard let host = components.host, !host.isEmpty else {
            throw HostURLValidationError.missingHost
        }

        // Strip trailing slashes from the path while preserving any reverse-proxy subpath.
        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path

        guard let url = components.url else {
            throw HostURLValidationError.invalidURL
        }
        return url
    }

    /// Validates and returns the normalized URL string.
    public static func normalizeString(_ rawInput: String) throws -> String {
        try normalize(rawInput).absoluteString
    }
}

/// A saved Gopeed server connection profile (API token is stored separately in Keychain).
public struct ServerProfile: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public var hostURLString: String
    public var lastKnownVersion: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        hostURLString: String,
        lastKnownVersion: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.hostURLString = hostURLString
        self.lastKnownVersion = lastKnownVersion
        self.createdAt = createdAt
    }

    public var normalizedURL: URL? {
        try? HostURLNormalizer.normalize(hostURLString)
    }

    public var displayHost: String {
        guard let url = normalizedURL, let host = url.host else {
            return hostURLString
        }
        if let port = url.port {
            return "\(host):\(port)"
        }
        return host
    }
}
