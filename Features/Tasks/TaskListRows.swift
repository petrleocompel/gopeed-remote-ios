import SwiftUI
import UIKit

struct TaskListRows: View {
    let session: AppSession
    let tasks: [GopeedTask]
    let isSelecting: Bool
    let isSplitView: Bool
    let onDelete: (GopeedTask) -> Void

    var body: some View {
        ForEach(tasks) { task in
            row(for: task)
                .tag(task.id)
                .accessibilityIdentifier("taskRow_\(task.id)")
                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                    leadingSwipe(for: task)
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        onDelete(task)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .contextMenu {
                    contextMenu(for: task)
                }
        }
    }

    @ViewBuilder
    private func row(for task: GopeedTask) -> some View {
        if isSelecting {
            TaskRowView(session: session, task: task, showsQuickAction: false)
        } else if isSplitView {
            TaskRowView(session: session, task: task)
        } else {
            HStack(spacing: 4) {
                NavigationLink {
                    TaskDetailView(session: session, task: task)
                } label: {
                    TaskRowView(session: session, task: task, showsQuickAction: false)
                }
                TaskQuickActionButton(session: session, task: task)
            }
        }
    }

    @ViewBuilder
    private func leadingSwipe(for task: GopeedTask) -> some View {
        if task.status.canPause {
            Button {
                Task { await session.pauseTask(task) }
            } label: {
                Label("Pause", systemImage: "pause.fill")
            }
            .tint(.orange)
        } else if task.status.canResume {
            Button {
                Task { await session.continueTask(task) }
            } label: {
                Label(task.status == .error ? "Retry" : "Resume", systemImage: "play.fill")
            }
            .tint(.green)
        }
    }

    @ViewBuilder
    private func contextMenu(for task: GopeedTask) -> some View {
        if task.status.canPause {
            Button {
                Task { await session.pauseTask(task) }
            } label: {
                Label("Pause", systemImage: "pause.fill")
            }
        } else if task.status.canResume {
            Button {
                Task { await session.continueTask(task) }
            } label: {
                Label(task.status == .error ? "Retry" : "Resume", systemImage: "play.fill")
            }
        }
        Button {
            UIPasteboard.general.string = task.meta.req.url
        } label: {
            Label("Copy URL", systemImage: "doc.on.doc")
        }
        Button(role: .destructive) {
            onDelete(task)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

struct TaskListEmptyState: View {
    let searchQuery: String
    let filter: TaskFilter
    let onAddTask: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(emptyTitle, systemImage: searchQuery.isEmpty ? "tray" : "magnifyingglass")
        } description: {
            Text(emptyDescription)
        } actions: {
            if searchQuery.isEmpty {
                Button("Add Task", action: onAddTask)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("tasksList")
    }

    private var emptyTitle: String {
        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "No Matching Tasks"
        }
        switch filter {
        case .active: return "No Active Tasks"
        case .all: return "No Tasks"
        case .paused: return "No Paused Tasks"
        case .completed: return "No Completed Tasks"
        case .errors: return "No Failed Tasks"
        }
    }

    private var emptyDescription: String {
        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Try a different name or URL."
        }
        return "Add a download URL or magnet link to get started."
    }
}
