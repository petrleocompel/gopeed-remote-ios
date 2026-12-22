import Foundation

/// Thread-safe cached ISO-8601 date parser resilient to Go RFC3339Nano timestamps,
/// millisecond fractions, plain ISO-8601 timestamps, and explicit timezone offsets.
public enum GopeedDateParser {
    private final class LockedFormatters: @unchecked Sendable {
        let lock = NSLock()

        let fractionalFormatter: ISO8601DateFormatter = {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return formatter
        }()

        let standardFormatter: ISO8601DateFormatter = {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            return formatter
        }()

        let fallbackSpaceFormatter: DateFormatter = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ssXXXXX"
            return formatter
        }()
    }

    private static let shared = LockedFormatters()

    /// Parses an ISO-8601 timestamp string returned by Gopeed into a `Date`.
    public static func parse(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let normalized = normalizeFractionalSeconds(in: trimmed)

        shared.lock.lock()
        defer { shared.lock.unlock() }

        if normalized.hasFractionalSeconds {
            if let date = shared.fractionalFormatter.date(from: normalized.value) {
                return date
            }
        } else if let date = shared.standardFormatter.date(from: normalized.value) {
            return date
        }

        if let date = shared.fractionalFormatter.date(from: trimmed) {
            return date
        }
        if let date = shared.standardFormatter.date(from: trimmed) {
            return date
        }
        return shared.fallbackSpaceFormatter.date(from: trimmed)
    }

    /// Formats a `Date` into an ISO-8601 UTC string with fractional seconds.
    public static func format(_ date: Date) -> String {
        shared.lock.lock()
        defer { shared.lock.unlock() }
        return shared.fractionalFormatter.string(from: date)
    }

    /// Truncates or pads variable-length fractional seconds (e.g. 9-digit nanoseconds)
    /// to 3-digit milliseconds so Foundation's `ISO8601DateFormatter` parses consistently.
    private static func normalizeFractionalSeconds(in input: String) -> (value: String, hasFractionalSeconds: Bool) {
        guard let timeSeparatorIndex = input.firstIndex(where: { $0 == "T" || $0 == "t" || $0 == " " }) else {
            return (input, false)
        }

        var working = input
        if working[timeSeparatorIndex] == " " || working[timeSeparatorIndex] == "t" {
            working.replaceSubrange(timeSeparatorIndex...timeSeparatorIndex, with: "T")
        }

        guard let dotIndex = working[timeSeparatorIndex...].firstIndex(of: ".") else {
            return (working, false)
        }

        let fractionStart = working.index(after: dotIndex)
        var fractionEnd = fractionStart
        while fractionEnd < working.endIndex, working[fractionEnd].isNumber {
            fractionEnd = working.index(after: fractionEnd)
        }

        guard fractionEnd > fractionStart else {
            return (working, false)
        }

        let fractionSlice = working[fractionStart..<fractionEnd]
        let milliseconds: String
        if fractionSlice.count >= 3 {
            milliseconds = String(fractionSlice.prefix(3))
        } else {
            milliseconds = String(fractionSlice) + String(repeating: "0", count: 3 - fractionSlice.count)
        }

        let prefix = working[..<fractionStart]
        let suffix = working[fractionEnd...]
        return ("\(prefix)\(milliseconds)\(suffix)", true)
    }
}
