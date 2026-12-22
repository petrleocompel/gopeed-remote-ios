import SwiftUI

/// Lossless editor for Gopeed's `/api/v1/config` settings.
/// Starts every edit from the fetched `DownloaderStoreConfig` so untouched keys
/// (such as `api`, `categories`, and `extra`) are preserved across saves.
public struct ServerConfigView: View {
    enum BannerStyle {
        case success
        case error
    }

    struct FeedbackBanner: Equatable {
        let style: BannerStyle
        let message: String
    }

    @Bindable private var session: AppSession

    @State private var baseline: DownloaderStoreConfig?
    @State private var draft: DownloaderStoreConfig?
    @State private var loadedGeneration: UInt64?
    @State private var isSaving = false
    @State private var feedback: FeedbackBanner?

    public init(session: AppSession) {
        self.session = session
    }

    private var hasValidLoadedConfig: Bool {
        loadedGeneration == session.connectionGeneration && baseline != nil && draft != nil
    }

    private var hasUnsavedChanges: Bool {
        guard hasValidLoadedConfig, let draft, let baseline else { return false }
        return draft != baseline
    }

    public var body: some View {
        Group {
            if hasValidLoadedConfig {
                configForm
            } else if session.isLoadingConfig {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading server configuration...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label("Configuration Unavailable", systemImage: "slider.horizontal.3")
                } description: {
                    Text(session.configError ?? "Unable to load configuration from the Gopeed server.")
                } actions: {
                    Button("Retry") {
                        Task {
                            await reloadConfig()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle("Server Config")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Revert") {
                    draft = baseline
                    feedback = nil
                }
                .disabled(!hasUnsavedChanges || isSaving)
                .accessibilityIdentifier("revertConfigButton")
            }

            ToolbarItem(placement: .topBarTrailing) {
                if isSaving {
                    ProgressView()
                } else {
                    Button("Save") {
                        Task {
                            await saveConfig()
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(!hasUnsavedChanges || isSaving)
                    .accessibilityIdentifier("saveConfigButton")
                }
            }
        }
        .task(id: session.connectionGeneration) {
            await loadForCurrentGeneration(forceRefresh: true)
        }
    }

    private var configForm: some View {
        Form {
            if let feedback {
                Section {
                    feedbackBannerView(feedback)
                }
            } else if let configError = session.configError {
                Section {
                    feedbackBannerView(FeedbackBanner(style: .error, message: configError))
                }
            }

            ServerConfigDownloadsSection(draft: draftBinding)
            ServerConfigArchiveSection(draft: draftBinding)
            ServerConfigAutoTorrentSection(draft: draftBinding)
            ServerConfigProxySection(draft: draftBinding)
            ServerConfigAutomationSection(draft: draftBinding)
        }
        .accessibilityIdentifier("serverConfigForm")
        .refreshable {
            await reloadConfig()
        }
    }

    private var draftBinding: Binding<DownloaderStoreConfig> {
        Binding(
            get: { draft ?? baseline ?? DownloaderStoreConfig() },
            set: { newValue in
                draft = newValue
                if feedback?.style == .success {
                    feedback = nil
                }
            }
        )
    }

    private func feedbackBannerView(_ banner: FeedbackBanner) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: banner.style == .success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(banner.style == .success ? .green : .red)
            Text(banner.message)
                .font(.footnote)
            Spacer(minLength: 4)
            Button {
                feedback = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Message")
        }
    }

    private func reloadConfig() async {
        await loadForCurrentGeneration(forceRefresh: true)
    }

    private func loadForCurrentGeneration(forceRefresh: Bool) async {
        let generation = session.connectionGeneration
        baseline = nil
        draft = nil
        loadedGeneration = nil
        feedback = nil

        if forceRefresh || session.serverConfig == nil {
            await session.refreshConfig()
        }

        guard !Task.isCancelled,
              generation == session.connectionGeneration,
              let loaded = session.serverConfig else {
            return
        }

        baseline = loaded
        draft = loaded
        loadedGeneration = generation
    }

    private func saveConfig() async {
        guard hasValidLoadedConfig,
              let baseline,
              var updated = draft,
              updated != baseline,
              !isSaving,
              let expectedGeneration = loadedGeneration else {
            return
        }

        // Only normalize webhook URLs / script paths if the user actually modified those rows.
        if updated.webhook?.urls != baseline.webhook?.urls,
           var webhook = updated.webhook,
           let urls = webhook.urls {
            webhook.urls = urls
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            updated.webhook = webhook
        }

        if updated.script?.paths != baseline.script?.paths,
           var script = updated.script,
           let paths = script.paths {
            script.paths = paths
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            updated.script = script
        }

        isSaving = true
        feedback = nil
        defer { isSaving = false }

        do {
            let saved = try await session.saveConfigChanges(
                draft: updated,
                baseline: baseline,
                expectedGeneration: expectedGeneration
            )
            guard expectedGeneration == session.connectionGeneration else { return }
            self.baseline = saved
            self.draft = saved
            self.loadedGeneration = expectedGeneration
            feedback = FeedbackBanner(style: .success, message: "Server configuration saved.")
        } catch {
            guard expectedGeneration == session.connectionGeneration else { return }
            feedback = FeedbackBanner(style: .error, message: error.localizedDescription)
        }
    }
}
