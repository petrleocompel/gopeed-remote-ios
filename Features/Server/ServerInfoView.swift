import SwiftUI

/// Displays connected Gopeed server metadata, live task metrics, polling cadence, and saved server profiles.
public struct ServerInfoView: View {
    @Bindable private var session: AppSession

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var isRefreshingInfo = false
    @State private var switchingProfileID: UUID?
    @State private var switchError: String?
    @State private var isPresentingServerManager = false
    @State private var showDisconnectAlert = false

    public init(session: AppSession) {
        self.session = session
    }

    private var metricColumns: [GridItem] {
        let count = horizontalSizeClass == .regular ? 3 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: count)
    }

    public var body: some View {
        List {
            if let switchError {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text(switchError)
                            .font(.footnote)
                        Spacer()
                        Button {
                            self.switchError = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            connectedServerSection
            metricsSection
            liveRefreshSection
            savedServersSection
            disconnectSection
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Server")
        .refreshable {
            await refreshAll()
        }
        .sheet(isPresented: $isPresentingServerManager) {
            ServerConnectionView(session: session, isModal: true)
        }
        .alert("Disconnect from Server?", isPresented: $showDisconnectAlert) {
            Button("Disconnect", role: .destructive) {
                session.disconnect()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You will return to the connection screen. Saved server profiles remain available.")
        }
    }
}

// MARK: - Sections & Actions

private extension ServerInfoView {
    var connectedServerSection: some View {
        Section("Connected Server") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "server.rack")
                        .font(.title2)
                        .foregroundStyle(.tint)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(session.activeProfile?.name ?? "Gopeed Server")
                                .font(.headline)
                                .lineLimit(1)

                            onlineBadge
                        }

                        if let hostURL = session.activeProfile?.hostURLString {
                            Text(hostURL)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .textSelection(.enabled)
                        }
                    }

                    Spacer(minLength: 4)

                    Button {
                        Task {
                            await refreshAll()
                        }
                    } label: {
                        if isRefreshingInfo {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.body.weight(.medium))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isRefreshingInfo)
                    .accessibilityLabel("Refresh Server Info")
                    .accessibilityIdentifier("refreshServerInfoButton")
                }

                Divider()

                serverMetadataGrid
            }
            .padding(.vertical, 6)
        }
    }

    var onlineBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(.green)
                .frame(width: 7, height: 7)
            Text("Online")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.green)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.green.opacity(0.14), in: Capsule())
    }

    var serverMetadataGrid: some View {
        let info = session.serverInfo
        let versionText = info?.version ?? session.activeProfile?.lastKnownVersion ?? "--"
        let runtimeText = info?.runtime ?? "--"
        let platformText = info.map { "\($0.os) / \($0.arch)" } ?? "--"

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                MetadataPill(label: "Gopeed", value: "v\(versionText)")
                MetadataPill(label: "Runtime", value: runtimeText)
                MetadataPill(label: "Platform", value: platformText)
            }

            if info?.inDocker == true {
                Label("Running in Docker", systemImage: "shippingbox.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.12), in: Capsule())
            }
        }
    }

    var metricsSection: some View {
        Section("Live Metrics") {
            LazyVGrid(columns: metricColumns, spacing: 12) {
                MetricTile(
                    title: "Total Tasks",
                    value: "\(session.taskCount(for: .all))",
                    systemImage: "tray.full.fill",
                    tint: .primary
                )

                MetricTile(
                    title: "Active",
                    value: "\(session.taskCount(for: .active))",
                    systemImage: "arrow.down.circle.fill",
                    tint: .blue
                )

                MetricTile(
                    title: "Completed",
                    value: "\(session.taskCount(for: .completed))",
                    systemImage: "checkmark.circle.fill",
                    tint: .green
                )

                MetricTile(
                    title: "Errors",
                    value: "\(session.taskCount(for: .errors))",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: session.taskCount(for: .errors) > 0 ? .red : .secondary
                )

                MetricTile(
                    title: "Download",
                    value: Formatters.formatSpeed(session.totalDownloadSpeed),
                    systemImage: "arrow.down",
                    tint: .blue
                )

                MetricTile(
                    title: "Upload",
                    value: Formatters.formatSpeed(session.totalUploadSpeed),
                    systemImage: "arrow.up",
                    tint: .teal
                )
            }
            .padding(.vertical, 4)
            .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
            .listRowBackground(Color.clear)
        }
    }

    var liveRefreshSection: some View {
        Section {
            Picker("Refresh Cadence", selection: $session.pollingInterval) {
                ForEach(PollingInterval.allCases) { interval in
                    Text(interval.title).tag(interval)
                }
            }
            .accessibilityIdentifier("pollingIntervalPicker")
        } header: {
            Text("Live Refresh")
        } footer: {
            if let lastUpdatedAt = session.lastUpdatedAt {
                Text("Last synced \(Formatters.formatRelativeDate(lastUpdatedAt)).")
            } else {
                Text("Controls how frequently Gopeed Remote polls the server while the app is active.")
            }
        }
    }

    var savedServersSection: some View {
        Section("Saved Servers") {
            ForEach(session.profileStore.profiles) { profile in
                let isActive = profile.id == session.activeProfile?.id
                Button {
                    guard !isActive else { return }
                    Task {
                        await switchProfile(profile)
                    }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(profile.name)
                                .font(.body.weight(isActive ? .semibold : .regular))
                                .foregroundStyle(.primary)
                            Text(profile.displayHost)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        if let version = profile.lastKnownVersion, !version.isEmpty {
                            Text("v\(version)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        if switchingProfileID == profile.id {
                            ProgressView()
                                .controlSize(.small)
                        } else if isActive {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        }
                    }
                }
                .disabled(switchingProfileID != nil)
            }

            Button {
                isPresentingServerManager = true
            } label: {
                Label("Add or Manage Servers", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("manageServersButton")
        }
    }

    var disconnectSection: some View {
        Section {
            Button(role: .destructive) {
                showDisconnectAlert = true
            } label: {
                HStack {
                    Spacer()
                    Label("Disconnect", systemImage: "rectangle.portrait.and.arrow.right")
                        .fontWeight(.semibold)
                    Spacer()
                }
            }
            .accessibilityIdentifier("disconnectServerButton")
        }
    }

    func refreshAll() async {
        isRefreshingInfo = true
        defer { isRefreshingInfo = false }
        await session.refreshServerInfo()
        await session.refreshTasks(silent: true)
    }

    func switchProfile(_ profile: ServerProfile) async {
        switchingProfileID = profile.id
        switchError = nil
        defer { switchingProfileID = nil }
        do {
            try await session.connectToSavedProfile(profile)
        } catch {
            switchError = error.localizedDescription
        }
    }
}

// MARK: - Supporting Subviews

private struct MetadataPill: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.monospaced().weight(.medium))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MetricTile: View {
    let title: String
    let value: String
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}
