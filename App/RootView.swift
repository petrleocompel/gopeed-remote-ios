import SwiftUI

/// Adaptive root view switching cleanly between session restoration, server login,
/// iPad split-view navigation, and iPhone tab navigation.
public struct RootView: View {
    fileprivate enum CompactTab: Hashable {
        case tasks
        case extensions
        case config
        case server
    }

    @Bindable private var session: AppSession

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var compactTab: CompactTab = .tasks

    public init(session: AppSession) {
        self.session = session
    }

    public var body: some View {
        Group {
            if session.isRestoringSession {
                restoringView
            } else if !session.isConnected {
                ServerConnectionView(session: session, isModal: false)
            } else {
                connectedShell
            }
        }
        .task {
            await session.restoreSessionOnLaunchIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            session.handleScenePhaseChange(newPhase)
        }
    }

    private var restoringView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .controlSize(.large)

            Text("Connecting to Gopeed...")
                .font(.headline)

            if let savedProfile = session.profileStore.activeProfile {
                Text(savedProfile.displayHost)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
    }

    private var connectedShell: some View {
        Group {
            if horizontalSizeClass == .regular {
                regularSplitShell
            } else {
                compactTabShell
            }
        }
        .sheet(isPresented: $session.isPresentingAddTask) {
            AddTaskSheet(session: session)
        }
        .sheet(isPresented: $session.isPresentingServerManager) {
            ServerConnectionView(session: session, isModal: true)
        }
        .onChange(of: session.selectedSection) { _, newSection in
            syncFromSelectedSection(newSection)
        }
        .onChange(of: session.taskFilter) { _, newFilter in
            if case .tasks = session.selectedSection,
               session.selectedSection != .tasks(newFilter) {
                session.selectedSection = .tasks(newFilter)
            }
        }
        .onChange(of: compactTab) { _, newTab in
            syncFromCompactTab(newTab)
        }
    }
}

// MARK: - iPad (Regular Width) NavigationSplitView

private extension RootView {
    var regularSplitShell: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarList
        } detail: {
            regularDetailCanvas
        }
        .navigationSplitViewStyle(.balanced)
    }

    var sidebarList: some View {
        List(selection: $session.selectedSection) {
            Section {
                sidebarServerHeader
            }

            Section("Tasks") {
                ForEach(TaskFilter.allCases) { filter in
                    Label(filter.title, systemImage: filter.systemImage)
                        .badge(session.taskCount(for: filter))
                        .tag(AppSection.tasks(filter))
                        .accessibilityIdentifier("sidebar_\(filter.rawValue)")
                }
            }

            Section("Manage") {
                Label("Extensions", systemImage: "puzzlepiece.extension")
                    .tag(AppSection.extensions)
                    .accessibilityIdentifier("sidebar_extensions")

                Label("Server Config", systemImage: "slider.horizontal.3")
                    .tag(AppSection.config)
                    .accessibilityIdentifier("sidebar_config")

                Label("Server & Connection", systemImage: "server.rack")
                    .tag(AppSection.server)
                    .accessibilityIdentifier("sidebar_server")
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Gopeed")
    }

    var sidebarServerHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle()
                    .fill(.green)
                    .frame(width: 8, height: 8)
                Text(session.activeProfile?.name ?? "Gopeed")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let version = session.serverInfo?.version ?? session.activeProfile?.lastKnownVersion {
                    Text("v\(version)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                Label(Formatters.formatSpeed(session.totalDownloadSpeed), systemImage: "arrow.down")
                    .foregroundStyle(.blue)
                Label(Formatters.formatSpeed(session.totalUploadSpeed), systemImage: "arrow.up")
                    .foregroundStyle(.teal)
            }
            .font(.caption2.monospacedDigit().weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(.tertiarySystemFill), in: Capsule())
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    var regularDetailCanvas: some View {
        switch session.selectedSection ?? .tasks(session.taskFilter) {
        case .tasks:
            GeometryReader { proxy in
                if proxy.size.width < 680 {
                    NavigationStack {
                        TasksListView(session: session, isSplitView: false)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let listPaneWidth = min(420, max(320, proxy.size.width * 0.42))
                    HStack(spacing: 0) {
                        NavigationStack {
                            TasksListView(session: session, isSplitView: true)
                        }
                        .frame(width: listPaneWidth)

                        Divider()

                        NavigationStack {
                            if let selectedTask = session.selectedTask {
                                TaskDetailView(session: session, task: selectedTask)
                                    .id("\(session.connectionGeneration)-\(selectedTask.id)")
                            } else {
                                ContentUnavailableView(
                                    "Select a Task",
                                    systemImage: "arrow.down.circle",
                                    description: Text("Choose a task from the list to inspect progress, files, and controls.")
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        case .extensions:
            NavigationStack {
                ExtensionsView(session: session)
            }
        case .config:
            NavigationStack {
                ServerConfigView(session: session)
            }
        case .server:
            NavigationStack {
                ServerInfoView(session: session)
            }
        }
    }
}

// MARK: - iPhone (Compact Width) & Navigation Sync

private extension RootView {
    var compactTabShell: some View {
        let activeCount = session.taskCount(for: .active)

        return TabView(selection: $compactTab) {
            NavigationStack {
                TasksListView(session: session, isSplitView: false)
            }
            .tabItem {
                Label("Tasks", systemImage: "arrow.down.circle.fill")
            }
            .badge(activeCount > 0 ? activeCount : 0)
            .tag(CompactTab.tasks)
            .accessibilityIdentifier("tab_tasks")

            NavigationStack {
                ExtensionsView(session: session)
            }
            .tabItem {
                Label("Extensions", systemImage: "puzzlepiece.extension.fill")
            }
            .tag(CompactTab.extensions)
            .accessibilityIdentifier("tab_extensions")

            NavigationStack {
                ServerConfigView(session: session)
            }
            .tabItem {
                Label("Config", systemImage: "slider.horizontal.3")
            }
            .tag(CompactTab.config)
            .accessibilityIdentifier("tab_config")

            NavigationStack {
                ServerInfoView(session: session)
            }
            .tabItem {
                Label("Server", systemImage: "server.rack")
            }
            .tag(CompactTab.server)
            .accessibilityIdentifier("tab_server")
        }
    }

    func syncFromSelectedSection(_ section: AppSection?) {
        guard let section else { return }
        switch section {
        case let .tasks(filter):
            if session.taskFilter != filter {
                session.taskFilter = filter
            }
            if compactTab != .tasks {
                compactTab = .tasks
            }
        case .extensions:
            if compactTab != .extensions {
                compactTab = .extensions
            }
        case .config:
            if compactTab != .config {
                compactTab = .config
            }
        case .server:
            if compactTab != .server {
                compactTab = .server
            }
        }
    }

    func syncFromCompactTab(_ tab: CompactTab) {
        switch tab {
        case .tasks:
            if case .tasks = session.selectedSection {
                return
            }
            session.selectedSection = .tasks(session.taskFilter)
        case .extensions:
            if session.selectedSection != .extensions {
                session.selectedSection = .extensions
            }
        case .config:
            if session.selectedSection != .config {
                session.selectedSection = .config
            }
        case .server:
            if session.selectedSection != .server {
                session.selectedSection = .server
            }
        }
    }
}
