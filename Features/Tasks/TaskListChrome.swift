import SwiftUI

struct TaskLiveStatusStrip: View {
    let downloadSpeed: Int64
    let uploadSpeed: Int64
    let activeCount: Int
    let totalCount: Int
    let onPauseAll: () -> Void
    let onResumeAll: () -> Void
    let onClearCompleted: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Label(Formatters.formatSpeed(downloadSpeed), systemImage: "arrow.down")
                .foregroundStyle(.green)
            Label(Formatters.formatSpeed(uploadSpeed), systemImage: "arrow.up")
                .foregroundStyle(.blue)
            Spacer(minLength: 8)
            Text("\(activeCount) active · \(totalCount) total")
                .foregroundStyle(.secondary)
            Menu {
                Button("Pause All", action: onPauseAll)
                Button("Resume All", action: onResumeAll)
                Button("Clear Completed", role: .destructive, action: onClearCompleted)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body.weight(.semibold))
            }
            .accessibilityLabel("Task actions")
        }
        .font(.caption.monospacedDigit().weight(.semibold))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

struct TaskFilterChipBar: View {
    let selectedFilter: TaskFilter
    let countForFilter: (TaskFilter) -> Int
    let onSelect: (TaskFilter) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TaskFilter.allCases) { filter in
                    filterChip(filter)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(Color(.systemBackground))
    }

    private func filterChip(_ filter: TaskFilter) -> some View {
        let isSelected = selectedFilter == filter
        return Button {
            onSelect(filter)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: filter.systemImage)
                Text(filter.title)
                Text("\(countForFilter(filter))")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isSelected ? Color.white.opacity(0.22) : Color.secondary.opacity(0.16), in: Capsule())
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(isSelected ? Color.accentColor : Color(.secondarySystemFill), in: Capsule())
            .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("filterChip_\(filter.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct TaskListErrorBanner: View {
    let message: String
    let onRetry: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Retry", action: onRetry)
                .font(.subheadline.weight(.semibold))
            Button(action: onDismiss) {
                Image(systemName: "xmark")
            }
            .accessibilityLabel("Dismiss error")
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
    }
}

struct TaskBulkActionBar: View {
    let selectedCount: Int
    let isDisabled: Bool
    let onPause: () -> Void
    let onResume: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(selectedCount) selected")
                .font(.subheadline.weight(.semibold))
            HStack(spacing: 8) {
                Button("Pause Selected", action: onPause)
                    .disabled(isDisabled)
                Button("Resume Selected", action: onResume)
                    .disabled(isDisabled)
                Spacer(minLength: 0)
                Button("Delete Selected", role: .destructive, action: onDelete)
                    .disabled(isDisabled)
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }
}
