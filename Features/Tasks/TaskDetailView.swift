import SwiftUI

/// Inspector/detail view for a single Gopeed task on iPhone push and iPad split columns.
public struct TaskDetailView: View {
    @Bindable public var session: AppSession
    public var task: GopeedTask

    @State private var capturedGeneration: UInt64?
    @State private var btStats: TaskBtStats?
    @State private var btStatsError: String?
    @State private var isPresentingEditor = false
    @State private var showDeleteDialog = false
    @State private var copiedBanner: String?

    public init(session: AppSession, task: GopeedTask) {
        self.session = session
        self.task = task
    }

    private var liveTask: GopeedTask? {
        let generation = capturedGeneration ?? session.connectionGeneration
        guard generation == session.connectionGeneration else { return nil }
        return session.tasks.first(where: { $0.id == task.id })
    }

    private var btStatsRefreshID: String {
        let status = liveTask?.status.rawValue ?? "unavailable"
        let uploading = liveTask?.uploading == true ? "1" : "0"
        let generation = capturedGeneration ?? session.connectionGeneration
        return "\(task.id)-\(generation)-\(session.pollingInterval.rawValue)-\(status)-\(uploading)"
    }

    public var body: some View {
        Group {
            if let liveTask {
                taskDetailContent(liveTask)
            } else {
                ContentUnavailableView(
                    "Task Unavailable",
                    systemImage: "tray",
                    description: Text("This task was removed or belongs to a previous server session.")
                )
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(liveTask?.displayName ?? "Task Unavailable")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isPresentingEditor) {
            if let liveTask {
                PatchTaskSheet(session: session, task: liveTask)
            }
        }
        .confirmationDialog("Delete Task", isPresented: $showDeleteDialog, titleVisibility: .visible) {
            Button("Remove Task Only", role: .destructive) {
                if let liveTask {
                    Task { await session.deleteTask(liveTask, force: false) }
                }
            }
            Button("Delete Task & Files", role: .destructive) {
                if let liveTask {
                    Task { await session.deleteTask(liveTask, force: true) }
                }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Remove the task from Gopeed, or also delete the downloaded files on the server.")
        }
        .onAppear {
            if capturedGeneration == nil {
                capturedGeneration = session.connectionGeneration
            }
        }
        .task(id: btStatsRefreshID) {
            await refreshBtStatsWhileVisible()
        }
        .onChange(of: liveTask?.id) { _, newID in
            if newID == nil {
                isPresentingEditor = false
                showDeleteDialog = false
            }
        }
        .overlay(alignment: .bottom) {
            if let copiedBanner {
                Text(copiedBanner)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 16)
            }
        }
    }

    private func taskDetailContent(_ liveTask: GopeedTask) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TaskDetailHeroCard(task: liveTask)
                actionControls(for: liveTask)
                if liveTask.protocolType == .bt {
                    TaskDetailBtStatsSection(stats: btStats, errorMessage: btStatsError)
                }
                TaskDetailFilesSection(task: liveTask)
                TaskDetailMetadataSection(task: liveTask) { title, _ in
                    copiedBanner = "Copied \(title)"
                    Task {
                        try? await Task.sleep(nanoseconds: 1_400_000_000)
                        copiedBanner = nil
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
    }

    private func actionControls(for liveTask: GopeedTask) -> some View {
        HStack(spacing: 10) {
            if liveTask.status.canPause {
                Button {
                    Task { await session.pauseTask(liveTask) }
                } label: {
                    Label("Pause", systemImage: "pause.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("taskDetailToggleStatusButton")
            } else if liveTask.status.canResume {
                Button {
                    Task { await session.continueTask(liveTask) }
                } label: {
                    Label(liveTask.status == .error ? "Retry" : "Resume", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("taskDetailToggleStatusButton")
            }

            Button {
                isPresentingEditor = true
            } label: {
                Label("Edit", systemImage: "pencil")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("taskDetailEditButton")

            Button(role: .destructive) {
                showDeleteDialog = true
            } label: {
                Label("Delete", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("taskDetailDeleteButton")
        }
    }

    @MainActor
    private func refreshBtStatsWhileVisible() async {
        guard let liveTask, liveTask.protocolType == .bt else {
            btStats = nil
            btStatsError = nil
            return
        }

        let generation = session.connectionGeneration
        await loadBtStats(taskID: liveTask.id, generation: generation)

        let shouldPoll = liveTask.status == .running || liveTask.uploading
        guard shouldPoll, let intervalNs = session.pollingInterval.nanoseconds else { return }

        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: intervalNs)
            } catch {
                break
            }
            guard !Task.isCancelled, generation == session.connectionGeneration else { break }
            guard let current = self.liveTask,
                  current.protocolType == .bt,
                  current.status == .running || current.uploading else {
                break
            }
            await loadBtStats(taskID: current.id, generation: generation)
        }
    }

    @MainActor
    private func loadBtStats(taskID: String, generation: UInt64) async {
        guard generation == session.connectionGeneration, !Task.isCancelled else { return }
        do {
            let stats = try await session.fetchTaskStats(id: taskID)
            guard generation == session.connectionGeneration, !Task.isCancelled else { return }
            btStats = stats
            btStatsError = nil
        } catch {
            guard generation == session.connectionGeneration, !Task.isCancelled else { return }
            if btStats == nil {
                btStatsError = error.localizedDescription
            }
        }
    }
}
