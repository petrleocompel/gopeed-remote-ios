import SwiftUI

/// Compact, information-dense task row used by both iPhone and iPad task lists.
struct TaskRowView: View {
    let session: AppSession
    let task: GopeedTask
    var showsQuickAction: Bool = true

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: task.status.systemImage)
                .font(.title3)
                .foregroundStyle(TaskStatusAppearance.color(for: task.status))
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(task.displayName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .foregroundStyle(.primary)
                    ProtocolPill(title: task.protocolPillTitle)
                    Spacer(minLength: 0)
                }

                ProgressView(value: task.fractionCompleted)
                    .tint(TaskStatusAppearance.color(for: task.status))

                Text(task.metricsLine)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if showsQuickAction {
                TaskQuickActionButton(session: session, task: task)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: showsQuickAction ? .contain : .combine)
        .accessibilityLabel("\(task.displayName), \(task.status.displayName), \(task.metricsLine)")
    }
}

struct TaskQuickActionButton: View {
    let session: AppSession
    let task: GopeedTask

    var body: some View {
        if task.status.canPause {
            Button {
                Task { await session.pauseTask(task) }
            } label: {
                Image(systemName: "pause.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Pause \(task.displayName)")
        } else if task.status.canResume {
            Button {
                Task { await session.continueTask(task) }
            } label: {
                Image(systemName: task.status == .error ? "arrow.clockwise.circle.fill" : "play.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(task.status == .error ? "Retry \(task.displayName)" : "Resume \(task.displayName)")
        }
    }
}
