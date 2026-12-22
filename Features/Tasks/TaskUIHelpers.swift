import SwiftUI

enum TaskStatusAppearance {
    static func color(for status: TaskStatus) -> Color {
        switch status {
        case .running:
            return Color.accentColor
        case .pause:
            return .orange
        case .wait, .ready:
            return .blue
        case .done:
            return .green
        case .error:
            return .red
        }
    }
}

extension TaskProtocol {
    var shortDisplayName: String {
        switch self {
        case .http:
            return "HTTP"
        case .bt:
            return "BT"
        case .other(let value):
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "FILE" : trimmed.uppercased()
        }
    }
}

extension GopeedTask {
    var protocolPillTitle: String {
        protocolType.shortDisplayName
    }

    var isExtractingNow: Bool {
        guard let extractStatus = progress.extractStatus else { return false }
        switch extractStatus {
        case .queued, .waitingParts, .extracting:
            return true
        case .none, .done, .error:
            return false
        }
    }

    var metricsLine: String {
        var parts: [String] = []
        let downloaded = Formatters.formatBytes(progress.downloaded)
        if totalSize > 0 {
            parts.append("\(downloaded) / \(Formatters.formatBytes(totalSize))")
        } else {
            parts.append(downloaded)
        }
        parts.append(Formatters.formatPercent(fractionCompleted))

        if isExtractingNow, let extractStatus = progress.extractStatus {
            var extractText = extractStatus.displayName
            if let extractProgress = progress.extractProgress {
                let fraction = extractProgress > 1 ? extractProgress / 100 : extractProgress
                extractText += " \(Formatters.formatPercent(fraction))"
            }
            parts.append(extractText)
        } else if status == .running {
            parts.append("↓ \(Formatters.formatSpeed(progress.speed))")
            if uploading || progress.uploadSpeed > 0 {
                parts.append("↑ \(Formatters.formatSpeed(progress.uploadSpeed))")
            }
            if let eta = estimatedTimeRemaining {
                parts.append("ETA \(Formatters.formatDuration(eta))")
            }
        } else if uploading || progress.uploadSpeed > 0 {
            parts.append("↑ \(Formatters.formatSpeed(progress.uploadSpeed))")
        }

        return parts.joined(separator: "  ·  ")
    }
}

struct ProtocolPill: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.secondary.opacity(0.14), in: Capsule())
            .foregroundStyle(.secondary)
    }
}

struct StatusBadge: View {
    let status: TaskStatus

    var body: some View {
        Label(status.displayName, systemImage: status.systemImage)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(TaskStatusAppearance.color(for: status).opacity(0.14), in: Capsule())
            .foregroundStyle(TaskStatusAppearance.color(for: status))
    }
}
