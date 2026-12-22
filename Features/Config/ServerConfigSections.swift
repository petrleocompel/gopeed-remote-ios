import SwiftUI

// MARK: - Downloads Section

struct ServerConfigDownloadsSection: View {
    @Binding var draft: DownloaderStoreConfig

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("Download Directory")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("/downloads", text: downloadDirBinding)
                    .font(.body.monospaced())
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("configDownloadDirField")
            }
            .padding(.vertical, 2)

            Stepper(value: maxRunningBinding, in: 1...50) {
                LabeledContent("Max Concurrent Downloads", value: "\(maxRunningBinding.wrappedValue)")
            }

            Stepper(value: httpConnectionsBinding, in: 1...256) {
                LabeledContent("Default HTTP Connections", value: "\(httpConnectionsBinding.wrappedValue)")
            }

            Toggle("Auto-Start Tasks", isOn: autoStartTasksBinding)
            Toggle("Auto-Categorize", isOn: autoCategorizeBinding)
            Toggle("Auto-Delete Missing File Tasks", isOn: autoDeleteMissingBinding)
        } header: {
            Text("Downloads")
        } footer: {
            Text("Changes apply to the remote Gopeed server while preserving untouched server keys such as API settings and categories.")
        }
    }

    private var downloadDirBinding: Binding<String> {
        Binding(
            get: { draft.downloadDir ?? "" },
            set: { draft.downloadDir = $0 }
        )
    }

    private var maxRunningBinding: Binding<Int> {
        Binding(
            get: { min(50, max(1, draft.maxRunning ?? 5)) },
            set: { draft.maxRunning = $0 }
        )
    }

    private var httpConnectionsBinding: Binding<Int> {
        Binding(
            get: { min(256, max(1, draft.httpConnections ?? 16)) },
            set: { draft.httpConnections = $0 }
        )
    }

    private var autoStartTasksBinding: Binding<Bool> {
        Binding(
            get: { draft.autoStartTasks ?? true },
            set: { draft.autoStartTasks = $0 }
        )
    }

    private var autoCategorizeBinding: Binding<Bool> {
        Binding(
            get: { draft.autoCategorize ?? false },
            set: { draft.autoCategorize = $0 }
        )
    }

    private var autoDeleteMissingBinding: Binding<Bool> {
        Binding(
            get: { draft.autoDeleteMissingFileTasks ?? false },
            set: { draft.autoDeleteMissingFileTasks = $0 }
        )
    }
}

// MARK: - Archive Extraction Section

struct ServerConfigArchiveSection: View {
    @Binding var draft: DownloaderStoreConfig

    var body: some View {
        Section("Archive Extraction") {
            Toggle("Auto-Extract Archives", isOn: autoExtractBinding)
            Toggle("Delete Archive After Extraction", isOn: deleteAfterExtractBinding)
                .disabled(!autoExtractBinding.wrappedValue)
        }
    }

    private var autoExtractBinding: Binding<Bool> {
        Binding(
            get: { draft.archive?.autoExtract ?? false },
            set: { newValue in
                var archive = draft.archive ?? ArchiveConfig()
                archive.autoExtract = newValue
                draft.archive = archive
            }
        )
    }

    private var deleteAfterExtractBinding: Binding<Bool> {
        Binding(
            get: { draft.archive?.deleteAfterExtract ?? false },
            set: { newValue in
                var archive = draft.archive ?? ArchiveConfig()
                archive.deleteAfterExtract = newValue
                draft.archive = archive
            }
        )
    }
}

// MARK: - Auto Torrent Section

struct ServerConfigAutoTorrentSection: View {
    @Binding var draft: DownloaderStoreConfig

    var body: some View {
        Section("Auto Torrent") {
            Toggle("Enable Auto-Torrent", isOn: enableBinding)
            Toggle("Delete .torrent After Download", isOn: deleteAfterDownloadBinding)
                .disabled(!enableBinding.wrappedValue)
        }
    }

    private var enableBinding: Binding<Bool> {
        Binding(
            get: { draft.autoTorrent?.enable ?? false },
            set: { newValue in
                var autoTorrent = draft.autoTorrent ?? AutoTorrentConfig()
                autoTorrent.enable = newValue
                draft.autoTorrent = autoTorrent
            }
        )
    }

    private var deleteAfterDownloadBinding: Binding<Bool> {
        Binding(
            get: { draft.autoTorrent?.deleteAfterDownload ?? false },
            set: { newValue in
                var autoTorrent = draft.autoTorrent ?? AutoTorrentConfig()
                autoTorrent.deleteAfterDownload = newValue
                draft.autoTorrent = autoTorrent
            }
        )
    }
}

// MARK: - Proxy Section

struct ServerConfigProxySection: View {
    private static let schemes = ["http", "https", "socks5"]

    @Binding var draft: DownloaderStoreConfig

    var body: some View {
        let proxyEnabled = enableBinding.wrappedValue
        let usesSystemProxy = systemBinding.wrappedValue
        let manualDisabled = !proxyEnabled || usesSystemProxy

        Section("Proxy") {
            Toggle("Enable Proxy", isOn: enableBinding)
            Toggle("Use System Proxy", isOn: systemBinding)
                .disabled(!proxyEnabled)

            Picker("Scheme", selection: schemeBinding) {
                ForEach(Self.schemes, id: \.self) { scheme in
                    Text(scheme.uppercased()).tag(scheme)
                }
            }
            .disabled(manualDisabled)

            TextField("Host (e.g. 127.0.0.1:7890)", text: hostBinding)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(manualDisabled)

            TextField("Username (optional)", text: usernameBinding)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(manualDisabled)

            SecureField("Password (optional)", text: passwordBinding)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(manualDisabled)
        }
    }

    private func updateProxy(_ mutate: @escaping (inout DownloaderProxyConfig) -> Void) {
        var proxy = draft.proxy ?? DownloaderProxyConfig()
        mutate(&proxy)
        draft.proxy = proxy
    }

    private var enableBinding: Binding<Bool> {
        Binding(get: { draft.proxy?.enable ?? false }, set: { val in updateProxy { $0.enable = val } })
    }

    private var systemBinding: Binding<Bool> {
        Binding(get: { draft.proxy?.system ?? true }, set: { val in updateProxy { $0.system = val } })
    }

    private var schemeBinding: Binding<String> {
        Binding(
            get: {
                let current = draft.proxy?.scheme?.lowercased() ?? "http"
                return Self.schemes.contains(current) ? current : "http"
            },
            set: { val in updateProxy { $0.scheme = val } }
        )
    }

    private var hostBinding: Binding<String> {
        Binding(get: { draft.proxy?.host ?? "" }, set: { val in updateProxy { $0.host = val } })
    }

    private var usernameBinding: Binding<String> {
        Binding(
            get: { draft.proxy?.usr ?? "" },
            set: { val in updateProxy { $0.usr = val.isEmpty ? nil : val } }
        )
    }

    private var passwordBinding: Binding<String> {
        Binding(
            get: { draft.proxy?.pwd ?? "" },
            set: { val in updateProxy { $0.pwd = val.isEmpty ? nil : val } }
        )
    }
}

// MARK: - Automation Section

struct ServerConfigAutomationSection: View {
    @Binding var draft: DownloaderStoreConfig

    var body: some View {
        let webhookURLs = draft.webhook?.urls ?? []
        let scriptPaths = draft.script?.paths ?? []

        Section("Automation") {
            Toggle("Enable Webhooks", isOn: webhookEnableBinding)

            ForEach(Array(webhookURLs.indices), id: \.self) { index in
                HStack(spacing: 8) {
                    TextField("https://example.com/webhook", text: webhookURLBinding(at: index))
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .disabled(!webhookEnableBinding.wrappedValue)

                    Button(role: .destructive) {
                        removeWebhookURL(at: index)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove Webhook URL")
                }
            }

            Button {
                addWebhookURL()
            } label: {
                Label("Add Webhook URL", systemImage: "plus.circle")
            }

            Toggle("Enable Scripts", isOn: scriptEnableBinding)

            ForEach(Array(scriptPaths.indices), id: \.self) { index in
                HStack(spacing: 8) {
                    TextField("/scripts/on-complete.sh", text: scriptPathBinding(at: index))
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(!scriptEnableBinding.wrappedValue)

                    Button(role: .destructive) {
                        removeScriptPath(at: index)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove Script Path")
                }
            }

            Button {
                addScriptPath()
            } label: {
                Label("Add Script Path", systemImage: "plus.circle")
            }
        }
    }

    private var webhookEnableBinding: Binding<Bool> {
        Binding(
            get: { draft.webhook?.enable ?? false },
            set: { newValue in
                var webhook = draft.webhook ?? WebhookConfig()
                webhook.enable = newValue
                draft.webhook = webhook
            }
        )
    }

    private func webhookURLBinding(at index: Int) -> Binding<String> {
        Binding(
            get: {
                let urls = draft.webhook?.urls ?? []
                return urls.indices.contains(index) ? urls[index] : ""
            },
            set: { newValue in
                var webhook = draft.webhook ?? WebhookConfig()
                var urls = webhook.urls ?? []
                guard urls.indices.contains(index) else { return }
                urls[index] = newValue
                webhook.urls = urls
                draft.webhook = webhook
            }
        )
    }

    private func addWebhookURL() {
        var webhook = draft.webhook ?? WebhookConfig()
        var urls = webhook.urls ?? []
        urls.append("")
        webhook.urls = urls
        draft.webhook = webhook
    }

    private func removeWebhookURL(at index: Int) {
        var webhook = draft.webhook ?? WebhookConfig()
        var urls = webhook.urls ?? []
        guard urls.indices.contains(index) else { return }
        urls.remove(at: index)
        webhook.urls = urls
        draft.webhook = webhook
    }

    private var scriptEnableBinding: Binding<Bool> {
        Binding(
            get: { draft.script?.enable ?? false },
            set: { newValue in
                var script = draft.script ?? ScriptConfig()
                script.enable = newValue
                draft.script = script
            }
        )
    }

    private func scriptPathBinding(at index: Int) -> Binding<String> {
        Binding(
            get: {
                let paths = draft.script?.paths ?? []
                return paths.indices.contains(index) ? paths[index] : ""
            },
            set: { newValue in
                var script = draft.script ?? ScriptConfig()
                var paths = script.paths ?? []
                guard paths.indices.contains(index) else { return }
                paths[index] = newValue
                script.paths = paths
                draft.script = script
            }
        )
    }

    private func addScriptPath() {
        var script = draft.script ?? ScriptConfig()
        var paths = script.paths ?? []
        paths.append("")
        script.paths = paths
        draft.script = script
    }

    private func removeScriptPath(at index: Int) {
        var script = draft.script ?? ScriptConfig()
        var paths = script.paths ?? []
        guard paths.indices.contains(index) else { return }
        paths.remove(at: index)
        script.paths = paths
        draft.script = script
    }
}
