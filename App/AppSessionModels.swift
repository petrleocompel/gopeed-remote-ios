import Foundation

/// Primary filter buckets for Gopeed download tasks.
public enum TaskFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case active
    case all
    case paused
    case completed
    case errors

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .active: return "Active"
        case .all: return "All"
        case .paused: return "Paused"
        case .completed: return "Completed"
        case .errors: return "Errors"
        }
    }

    public var systemImage: String {
        switch self {
        case .active: return "arrow.down.circle.fill"
        case .all: return "tray.full.fill"
        case .paused: return "pause.circle.fill"
        case .completed: return "checkmark.circle.fill"
        case .errors: return "exclamationmark.triangle.fill"
        }
    }

    public func matches(_ task: GopeedTask) -> Bool {
        switch self {
        case .active:
            return task.status.isActive
        case .all:
            return true
        case .paused:
            return task.status == .pause
        case .completed:
            return task.status == .done
        case .errors:
            return task.status == .error
        }
    }
}

/// Sort orders for the task list.
public enum TaskSortOption: String, CaseIterable, Identifiable, Hashable, Sendable {
    case newestFirst
    case oldestFirst
    case nameAscending
    case sizeDescending
    case speedDescending
    case progressDescending

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .newestFirst: return "Newest First"
        case .oldestFirst: return "Oldest First"
        case .nameAscending: return "Name (A–Z)"
        case .sizeDescending: return "Largest First"
        case .speedDescending: return "Fastest First"
        case .progressDescending: return "Progress"
        }
    }
}

/// Top-level sections for adaptive iPad sidebar and iPhone tab navigation.
public enum AppSection: Hashable, Identifiable, Sendable {
    case tasks(TaskFilter)
    case extensions
    case config
    case server

    public var id: String {
        switch self {
        case let .tasks(filter): return "tasks.\(filter.rawValue)"
        case .extensions: return "extensions"
        case .config: return "config"
        case .server: return "server"
        }
    }
}

/// Automatic polling cadence for task refreshes.
public enum PollingInterval: Int, CaseIterable, Identifiable, Sendable {
    case fast = 1
    case balanced = 2
    case relaxed = 5
    case slow = 10
    case manual = 0

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .fast: return "1 second"
        case .balanced: return "2 seconds"
        case .relaxed: return "5 seconds"
        case .slow: return "10 seconds"
        case .manual: return "Manual only"
        }
    }

    public var nanoseconds: UInt64? {
        guard rawValue > 0 else { return nil }
        return UInt64(rawValue) * 1_000_000_000
    }
}

/// Factory for creating Gopeed API clients (injectable for tests and snapshot mode).
public typealias GopeedClientFactory = @Sendable (URL, String?) -> any GopeedAPIClientProtocol
