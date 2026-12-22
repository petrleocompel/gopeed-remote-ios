import Foundation

/// Cached, thread-safe formatters for download metrics, durations, percentages, and timestamps.
public enum Formatters {
    private final class LockedFormatters: @unchecked Sendable {
        let lock = NSLock()

        let byteFormatter: ByteCountFormatter = {
            let formatter = ByteCountFormatter()
            formatter.allowedUnits = [.useAll]
            formatter.countStyle = .file
            formatter.includesUnit = true
            formatter.isAdaptive = true
            return formatter
        }()

        let durationFormatter: DateComponentsFormatter = {
            let formatter = DateComponentsFormatter()
            formatter.allowedUnits = [.day, .hour, .minute, .second]
            formatter.unitsStyle = .abbreviated
            formatter.maximumUnitCount = 2
            formatter.zeroFormattingBehavior = .dropLeading
            return formatter
        }()

        let percentFormatter: NumberFormatter = {
            let formatter = NumberFormatter()
            formatter.numberStyle = .percent
            formatter.minimumFractionDigits = 0
            formatter.maximumFractionDigits = 1
            return formatter
        }()

        let shortDateFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            return formatter
        }()

        let relativeDateFormatter: RelativeDateTimeFormatter = {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .abbreviated
            return formatter
        }()
    }

    private static let shared = LockedFormatters()

    /// Formats a byte count (e.g. `"1.25 GB"`).
    public static func formatBytes(_ bytes: Int64) -> String {
        let clamped = max(0, bytes)
        shared.lock.lock()
        defer { shared.lock.unlock() }
        return shared.byteFormatter.string(fromByteCount: clamped)
    }

    /// Formats a transfer speed in bytes per second (e.g. `"12.4 MB/s"`).
    public static func formatSpeed(_ bytesPerSecond: Int64) -> String {
        let clamped = max(0, bytesPerSecond)
        if clamped == 0 {
            return "0 B/s"
        }
        return "\(formatBytes(clamped))/s"
    }

    /// Formats a duration in seconds (e.g. `"2m 15s"`, `"1h 4m"`).
    public static func formatDuration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else {
            return "--"
        }
        if seconds < 1 {
            return "0s"
        }
        shared.lock.lock()
        defer { shared.lock.unlock() }
        return shared.durationFormatter.string(from: seconds) ?? "--"
    }

    /// Convenience overload for optional ETA/duration values.
    public static func formatDuration(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "--" }
        return formatDuration(seconds)
    }

    /// Formats a fraction in `0...1` as a percentage (e.g. `"62.5%"`).
    public static func formatPercent(_ fraction: Double) -> String {
        let clamped = fraction.isFinite ? min(1.0, max(0.0, fraction)) : 0.0
        shared.lock.lock()
        defer { shared.lock.unlock() }
        return shared.percentFormatter.string(from: NSNumber(value: clamped)) ?? "0%"
    }

    /// Formats a `Date` using short date and short time style.
    public static func formatDate(_ date: Date) -> String {
        shared.lock.lock()
        defer { shared.lock.unlock() }
        return shared.shortDateFormatter.string(from: date)
    }

    /// Formats a `Date` relative to `referenceDate` (e.g. `"5 min ago"`).
    public static func formatRelativeDate(_ date: Date, relativeTo referenceDate: Date = Date()) -> String {
        shared.lock.lock()
        defer { shared.lock.unlock() }
        return shared.relativeDateFormatter.localizedString(for: date, relativeTo: referenceDate)
    }
}
