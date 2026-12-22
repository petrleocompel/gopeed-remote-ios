import Foundation
import Observation

/// Describes how saving a profile should update its Keychain-stored API token.
public enum KeychainTokenUpdate: Equatable, Hashable, Sendable {
    case keepExisting
    case set(String)
    case clear
}

/// Persists saved Gopeed server profiles in `UserDefaults` and stores API tokens in Keychain.
@Observable
public final class ServerProfileStore {
    private static let profilesKey = "cz.peelco.gopeed-remote.serverProfiles"
    private static let activeProfileIDKey = "cz.peelco.gopeed-remote.activeProfileID"
    private static let isDisconnectedKey = "cz.peelco.gopeed-remote.isDisconnected"

    private let userDefaults: UserDefaults
    private let keychain: KeychainStoring
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return encoder
    }()
    private let decoder = JSONDecoder()

    public private(set) var profiles: [ServerProfile]
    public private(set) var activeProfileID: UUID?
    public private(set) var isDisconnected: Bool

    public var activeProfile: ServerProfile? {
        guard let activeProfileID else { return nil }
        return profiles.first { $0.id == activeProfileID }
    }

    public init(
        userDefaults: UserDefaults = .standard,
        keychain: KeychainStoring = KeychainStore()
    ) {
        self.userDefaults = userDefaults
        self.keychain = keychain

        if let data = userDefaults.data(forKey: Self.profilesKey),
           let decoded = try? decoder.decode([ServerProfile].self, from: data) {
            self.profiles = decoded
        } else {
            self.profiles = []
        }

        let savedDisconnected = userDefaults.bool(forKey: Self.isDisconnectedKey)
        self.isDisconnected = savedDisconnected

        if savedDisconnected {
            self.activeProfileID = nil
        } else if let idString = userDefaults.string(forKey: Self.activeProfileIDKey),
                  let uuid = UUID(uuidString: idString),
                  self.profiles.contains(where: { $0.id == uuid }) {
            self.activeProfileID = uuid
        } else {
            self.activeProfileID = self.profiles.first?.id
        }
    }

    /// Saves or updates a server profile and persists its optional API key in Keychain.
    @discardableResult
    public func saveProfile(
        _ profile: ServerProfile,
        apiKey: String?,
        makeActive: Bool = true
    ) throws -> ServerProfile {
        let trimmedKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let tokenUpdate: KeychainTokenUpdate = trimmedKey.isEmpty ? .clear : .set(trimmedKey)
        return try saveProfile(profile, tokenUpdate: tokenUpdate, makeActive: makeActive)
    }

    /// Saves or updates a server profile with explicit control over Keychain token mutation.
    @discardableResult
    public func saveProfile(
        _ profile: ServerProfile,
        tokenUpdate: KeychainTokenUpdate,
        makeActive: Bool = true
    ) throws -> ServerProfile {
        var sanitized = profile
        sanitized.hostURLString = try HostURLNormalizer.normalizeString(profile.hostURLString)
        let trimmedName = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized.name = trimmedName.isEmpty ? sanitized.displayHost : trimmedName

        switch tokenUpdate {
        case .keepExisting:
            break
        case .set(let rawToken):
            let trimmedKey = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedKey.isEmpty {
                try keychain.deleteToken(for: sanitized.id.uuidString)
            } else {
                try keychain.saveToken(trimmedKey, for: sanitized.id.uuidString)
            }
        case .clear:
            try keychain.deleteToken(for: sanitized.id.uuidString)
        }

        if let existingIndex = profiles.firstIndex(where: { $0.id == sanitized.id }) {
            profiles[existingIndex] = sanitized
        } else {
            profiles.append(sanitized)
        }

        if makeActive {
            activeProfileID = sanitized.id
            isDisconnected = false
        } else if activeProfileID == nil && !isDisconnected {
            activeProfileID = sanitized.id
        }

        persist()
        return sanitized
    }

    /// Loads the stored API key for the given server profile ID, propagating Keychain errors.
    public func loadAPIKey(for profileID: UUID) throws -> String? {
        try keychain.loadToken(for: profileID.uuidString)
    }

    /// Loads the stored API key for the given server profile ID, if any.
    public func apiKey(for profileID: UUID) -> String? {
        try? loadAPIKey(for: profileID)
    }

    /// Deletes a server profile and removes its API key from Keychain.
    public func deleteProfile(id: UUID) throws {
        try keychain.deleteToken(for: id.uuidString)
        profiles.removeAll { $0.id == id }

        if activeProfileID == id {
            activeProfileID = isDisconnected ? nil : profiles.first?.id
        }

        persist()
    }

    /// Changes the active server profile. Passing `nil` clears the active selection and persists disconnected state.
    public func setActiveProfile(id: UUID?) {
        if let id {
            guard profiles.contains(where: { $0.id == id }) else { return }
            activeProfileID = id
            isDisconnected = false
        } else {
            activeProfileID = nil
            isDisconnected = true
        }
        persist()
    }

    /// Updates the cached Gopeed server version for an existing profile.
    public func updateLastKnownVersion(_ version: String, for profileID: UUID) {
        guard let index = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        guard profiles[index].lastKnownVersion != version else { return }
        profiles[index].lastKnownVersion = version
        persist()
    }

    private func persist() {
        if let encoded = try? encoder.encode(profiles) {
            userDefaults.set(encoded, forKey: Self.profilesKey)
        }
        userDefaults.set(isDisconnected, forKey: Self.isDisconnectedKey)
        if let activeProfileID {
            userDefaults.set(activeProfileID.uuidString, forKey: Self.activeProfileIDKey)
        } else {
            userDefaults.removeObject(forKey: Self.activeProfileIDKey)
        }
    }
}
