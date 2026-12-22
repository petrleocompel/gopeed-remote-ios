import SwiftUI

/// Adaptive task list with live speeds, filters, search, sort, and bulk actions.
public struct TasksListView: View {
    @Bindable public var session: AppSession
    public var isSplitView: Bool

    @State private var isSelecting = false
    @State private var selectedTaskIDs: Set<String> = []
    @State private var pendingDelete: PendingDelete?
    @State private var dismissedError: String?
    @State private var showClearCompletedDialog = false

    public init(session: AppSession, isSplitView: Bool = false) {
        self.session = session
        self.isSplitView = isSplitView
    }

    public var body: some View {
        VStack(spacing: 0) {
            TaskLiveStatusStrip(
                downloadSpeed: session.totalDownloadSpeed,
                uploadSpeed: session.totalUploadSpeed,
                activeCount: session.taskCount(for: .active),
                totalCount: session.tasks.count,
                onPauseAll: { Task { await session.pauseAllActive() } },
                onResumeAll: { Task { await session.continueAllPaused() } },
                onClearCompleted: { showClearCompletedDialog = true }
            )
            if !isSplitView {
                TaskFilterChipBar(
                    selectedFilter: session.taskFilter,
                    countForFilter: { session.taskCount(for: $0) },
                    onSelect: { filter in
                        session.taskFilter = filter
                        session.selectedSection = .tasks(filter)
                    }
                )
            }
            if let error = visibleError {
                TaskListErrorBanner(
                    message: error,
                    onRetry: {
                        dismissedError = nil
                        Task { await session.refreshTasks() }
                    },
                    onDismiss: { dismissedError = error }
                )
            }
            taskList
        }
        .navigationTitle(isSplitView ? session.taskFilter.title : "Tasks")
        .navigationBarTitleDisplayMode(isSplitView ? .inline : .large)
        .searchable(text: $session.searchQuery, prompt: "Search tasks or URLs")
        .toolbar { toolbarContent }
        .safeAreaInset(edge: .bottom) {
            if isSelecting {
                TaskBulkActionBar(
                    selectedCount: selectedTaskIDs.count,
                    isDisabled: selectedTaskIDs.isEmpty,
                    onPause: { Task { await session.pauseTasks(ids: Array(selectedTaskIDs)) } },
                    onResume: { Task { await session.continueTasks(ids: Array(selectedTaskIDs)) } },
                    onDelete: { pendingDelete = .bulk(Array(selectedTaskIDs)) }
                )
            }
        }
        .refreshable {
            await session.refreshTasks()
        }
        .confirmationDialog(
            deleteDialogTitle,
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Task Only", role: .destructive) {
                Task { await performDelete(force: false) }
            }
            Button("Delete Task & Files", role: .destructive) {
                Task { await performDelete(force: true) }
            }
            Button("Cancel", role: .cancel) {
                pendingDelete = nil
            }
        } message: {
            Text(deleteDialogMessage)
        }
        .confirmationDialog(
            "Clear Completed Tasks",
            isPresented: $showClearCompletedDialog,
            titleVisibility: .visible
        ) {
            Button("Remove Task Only", role: .destructive) {
                Task { await session.clearCompleted(force: false) }
            }
            Button("Delete Task & Files", role: .destructive) {
                Task { await session.clearCompleted(force: true) }
            }
            Button("Cancel", role: .cancel) { }
        }
        .onChange(of: session.taskFilter) { _, _ in
            selectedTaskIDs.removeAll()
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(isSelecting ? "Done" : "Select") {
                isSelecting.toggle()
                if !isSelecting {
                    selectedTaskIDs.removeAll()
                }
            }
            .disabled(session.filteredTasks.isEmpty && !isSelecting)
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                Picker("Sort", selection: $session.taskSort) {
                    ForEach(TaskSortOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .accessibilityIdentifier("taskSortMenu")
            .accessibilityLabel("Sort tasks")

            Button {
                session.isPresentingAddTask = true
            } label: {
                Image(systemName: "plus")
            }
            .accessibilityIdentifier("addTaskButton")
            .accessibilityLabel("Add Task")
        }
    }

    @ViewBuilder
    private var taskList: some View {
        if session.filteredTasks.isEmpty {
            TaskListEmptyState(
                searchQuery: session.searchQuery,
                filter: session.taskFilter,
                onAddTask: { session.isPresentingAddTask = true }
            )
        } else if isSelecting {
            List(selection: $selectedTaskIDs) {
                taskRows
            }
            .environment(\.editMode, .constant(.active))
            .listStyle(.plain)
            .accessibilityIdentifier("tasksList")
        } else if isSplitView {
            List(selection: $session.selectedTaskID) {
                taskRows
            }
            .listStyle(.plain)
            .accessibilityIdentifier("tasksList")
        } else {
            List {
                taskRows
            }
            .listStyle(.plain)
            .accessibilityIdentifier("tasksList")
        }
    }

    private var taskRows: some View {
        TaskListRows(
            session: session,
            tasks: session.filteredTasks,
            isSelecting: isSelecting,
            isSplitView: isSplitView,
            onDelete: { pendingDelete = .single($0) }
        )
    }

    private var visibleError: String? {
        guard let error = session.tasksError, !error.isEmpty else { return nil }
        if dismissedError == error { return nil }
        return error
    }

    private var deleteDialogTitle: String {
        switch pendingDelete {
        case .bulk(let ids):
            return ids.count == 1 ? "Delete Task" : "Delete \(ids.count) Tasks"
        case .single, .none:
            return "Delete Task"
        }
    }

    private var deleteDialogMessage: String {
        "Remove the task from Gopeed, or also delete the downloaded files on the server."
    }

    @MainActor
    private func performDelete(force: Bool) async {
        guard let pendingDelete else { return }
        switch pendingDelete {
        case .single(let task):
            await session.deleteTask(task, force: force)
        case .bulk(let ids):
            await session.deleteTasks(ids: ids, force: force)
            selectedTaskIDs.subtract(ids)
            if selectedTaskIDs.isEmpty {
                isSelecting = false
            }
        }
        self.pendingDelete = nil
    }
}

private enum PendingDelete {
    case single(GopeedTask)
    case bulk([String])
}
