import SwiftUI
import UIKit

struct TaskDetailHeroCard: View {
    let task: GopeedTask

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(task.displayName)
                .font(.title2.weight(.bold))
                .textSelection(.enabled)

            HStack(spacing: 8) {
                StatusBadge(status: task.status)
                ProtocolPill(title: task.protocolType.displayName)
                Spacer()
                Text(Formatters.formatPercent(task.fractionCompleted))
                    .font(.headline.monospacedDigit())
            }

            ProgressView(value: task.fractionCompleted)
                .tint(TaskStatusAppearance.color(for: task.status))

            metricGrid

            if let extractStatus = task.progress.extractStatus, extractStatus != ExtractStatus.none {
                extractRow
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var metricGrid: some View {
        let columns = [GridItem(.flexible()), GridItem(.flexible())]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
            metricCell(title: "Downloaded", value: downloadedTotalText)
            metricCell(title: "Download Speed", value: Formatters.formatSpeed(task.progress.speed))
            metricCell(title: "Upload Speed", value: Formatters.formatSpeed(task.progress.uploadSpeed))
            metricCell(title: "ETA", value: Formatters.formatDuration(task.estimatedTimeRemaining))
            metricCell(title: "Elapsed", value: Formatters.formatDuration(task.elapsedSeconds))
            metricCell(title: "Uploaded", value: Formatters.formatBytes(task.progress.uploaded))
        }
    }

    private var downloadedTotalText: String {
        let downloaded = Formatters.formatBytes(task.progress.downloaded)
        if task.totalSize > 0 {
            return "\(downloaded) / \(Formatters.formatBytes(task.totalSize))"
        }
        return downloaded
    }

    private var extractRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            let status = task.progress.extractStatus ?? .none
            Text(status.displayName)
                .font(.subheadline.weight(.semibold))
            if let extractProgress = task.progress.extractProgress {
                let fraction = extractProgress > 1 ? min(1, extractProgress / 100) : min(1, max(0, extractProgress))
                ProgressView(value: fraction)
                Text(Formatters.formatPercent(fraction))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func metricCell(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TaskDetailFilesSection: View {
    let task: GopeedTask

    var body: some View {
        if let files = task.meta.res?.files, !files.isEmpty {
            TaskDetailCard(title: "Files") {
                ForEach(Array(files.enumerated()), id: \.offset) { index, file in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: isFileSelected(index) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isFileSelected(index) ? Color.accentColor : Color.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.fullPath)
                                .font(.subheadline)
                            Text(Formatters.formatBytes(file.size))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    if index < files.count - 1 {
                        Divider()
                    }
                }
            }
        }
    }

    private func isFileSelected(_ index: Int) -> Bool {
        guard let selected = task.meta.opts?.selectFiles else { return true }
        return selected.contains(index)
    }
}

struct TaskDetailMetadataSection: View {
    let task: GopeedTask
    let onCopy: (String, String) -> Void

    var body: some View {
        TaskDetailCard(title: "Metadata & Request") {
            copyableValue("URL", task.meta.req.url)
            if let rawUrl = task.meta.req.rawUrl, !rawUrl.isEmpty, rawUrl != task.meta.req.url {
                copyableValue("Raw URL", rawUrl)
            }
            labeledValue("Destination", task.meta.opts?.path?.nilIfEmpty ?? "Server default")
            if let connections = task.meta.opts?.extra?.connections {
                labeledValue("Connections", connections == 0 ? "Server default" : "\(connections)")
            } else {
                labeledValue("Connections", "Server default")
            }
            labeledValue("Created", formattedDate(task.createdDate, fallback: task.createdAt))
            labeledValue("Updated", formattedDate(task.updatedDate, fallback: task.updatedAt))
            if let doneAt = task.doneAt, !doneAt.isEmpty {
                labeledValue("Done", formattedDate(task.doneDate, fallback: doneAt))
            }
            if let labels = task.meta.req.labels, !labels.isEmpty {
                labeledValue("Labels", labels.keys.sorted().map { "\($0)=\(labels[$0] ?? "")" }.joined(separator: ", "))
            }
        }
    }

    private func labeledValue(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline)
                .textSelection(.enabled)
        }
    }

    private func copyableValue(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .top) {
                Text(value)
                    .font(.subheadline)
                    .textSelection(.enabled)
                Spacer(minLength: 8)
                Button("Copy") {
                    UIPasteboard.general.string = value
                    onCopy(title, value)
                }
                .font(.caption.weight(.semibold))
            }
        }
    }

    private func formattedDate(_ date: Date?, fallback: String) -> String {
        if let date {
            return Formatters.formatDate(date)
        }
        return fallback.isEmpty ? "—" : fallback
    }
}

struct TaskDetailBtStatsSection: View {
    let stats: TaskBtStats?
    let errorMessage: String?

    var body: some View {
        TaskDetailCard(title: "BitTorrent Stats") {
            if let stats {
                labeledValue(
                    "Active / Total Peers",
                    "\(displayInt(stats.activePeers)) / \(displayInt(stats.totalPeers))"
                )
                labeledValue("Connected Seeders", displayInt(stats.connectedSeeders))
                labeledValue("Seed Bytes", displayBytes(stats.seedBytes))
                labeledValue("Seed Ratio", displayRatio(stats.seedRatio))
                labeledValue("Seed Time", displaySeedTime(stats.seedTime))
            } else if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .font(.subheadline)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func labeledValue(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline)
                .textSelection(.enabled)
        }
    }

    private func displayInt(_ value: Int?) -> String {
        guard let value else { return "—" }
        return "\(value)"
    }

    private func displayBytes(_ value: Int64?) -> String {
        guard let value else { return "—" }
        return Formatters.formatBytes(value)
    }

    private func displayRatio(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.2f", value)
    }

    private func displaySeedTime(_ value: Int64?) -> String {
        guard let value else { return "—" }
        return Formatters.formatDuration(TimeInterval(value))
    }
}

struct TaskDetailCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
