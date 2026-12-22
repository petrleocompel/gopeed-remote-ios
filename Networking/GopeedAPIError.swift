import Foundation

/// Errors produced by `GopeedAPIClientProtocol` implementations.
public enum GopeedAPIError: LocalizedError, Equatable, Sendable {
    case invalidBaseURL(String)
    case invalidURL
    case unauthorized
    case serverError(code: Int, message: String)
    case httpError(statusCode: Int, message: String?)
    case decodingError(String)
    case encodingError(String)
    case networkError(String)
    case missingData
    case cancelled

    public var isAuthError: Bool {
        self == .unauthorized
    }

    public var isConnectivityError: Bool {
        if case .networkError = self { return true }
        return false
    }

    public var errorDescription: String? {
        switch self {
        case .invalidBaseURL(let urlString):
            return "Invalid server URL: \(urlString)"
        case .invalidURL:
            return "Could not construct a valid API request URL."
        case .unauthorized:
            return "Authentication failed. Check your server API token."
        case .serverError(let code, let message):
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "Server error (code \(code))."
            }
            return trimmed
        case .httpError(let statusCode, let message):
            if let message = message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty {
                return "HTTP \(statusCode): \(message)"
            }
            return "Server returned HTTP status \(statusCode)."
        case .decodingError(let details):
            return "Failed to decode server response: \(details)"
        case .encodingError(let details):
            return "Failed to encode request payload: \(details)"
        case .networkError(let details):
            return "Network error: \(details)"
        case .missingData:
            return "Server returned an empty response payload."
        case .cancelled:
            return "Request was cancelled."
        }
    }
}
