import Foundation

/// Runtime environment flags derived from launch arguments and process environment.
public struct AppEnvironment: Sendable {
    public let isSnapshotMode: Bool
    public let showConnectScreenOnLaunch: Bool
    public let launchHostURL: String?
    public let launchAPIKey: String?

    public init(
        arguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.isSnapshotMode = Self.flagEnabled(
            names: ["-snapshotMode", "--snapshotMode"],
            envKey: "SNAPSHOT_MODE",
            arguments: arguments,
            environment: environment
        )
        self.showConnectScreenOnLaunch = Self.flagEnabled(
            names: ["-showConnectScreen", "--showConnectScreen"],
            envKey: "SHOW_CONNECT_SCREEN",
            arguments: arguments,
            environment: environment
        )
        self.launchHostURL = Self.stringValue(
            for: "-gopeedHost",
            envKey: "GOPEED_LAUNCH_HOST",
            arguments: arguments,
            environment: environment
        )
        self.launchAPIKey = Self.stringValue(
            for: "-gopeedApiKey",
            envKey: "GOPEED_LAUNCH_API_KEY",
            arguments: arguments,
            environment: environment
        )
    }

    private static func flagEnabled(
        names: [String],
        envKey: String,
        arguments: [String],
        environment: [String: String]
    ) -> Bool {
        if let envValue = environment[envKey]?.lowercased(),
           envValue == "1" || envValue == "true" || envValue == "yes" {
            return true
        }
        for name in names {
            if let idx = arguments.firstIndex(of: name) {
                let nextIndex = arguments.index(after: idx)
                if nextIndex < arguments.endIndex {
                    let value = arguments[nextIndex].lowercased()
                    if value == "0" || value == "false" || value == "no" {
                        return false
                    }
                    return true
                }
                return true
            }
        }
        return false
    }

    private static func stringValue(
        for argName: String,
        envKey: String,
        arguments: [String],
        environment: [String: String]
    ) -> String? {
        if let idx = arguments.firstIndex(of: argName) {
            let nextIndex = arguments.index(after: idx)
            if nextIndex < arguments.endIndex {
                let value = arguments[nextIndex].trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty {
                    return value
                }
            }
        }
        if let envValue = environment[envKey]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envValue.isEmpty {
            return envValue
        }
        return nil
    }
}
