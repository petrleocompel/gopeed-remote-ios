import SwiftUI

/// Displays all installed Gopeed extensions with live enable/disable toggles and installation flow.
public struct ExtensionsView: View {
    @Bindable private var session: AppSession

    @State private var isPresentingInstallSheet = false
    @State private var pendingToggleIDs: Set<String> = []
    @State private var actionError: String?

    public init(session: AppSession) {
        self.session = session
    }

    public var body: some View {
        List {
            if let errorMessage = actionError ?? session.extensionsError {
                Section {
                    ExtensionErrorBanner(message: errorMessage) {
                        actionError = nil
                    }
                }
            }

            if session.extensions.isEmpty {
                emptyStateSection
            } else {
                Section {
                    ForEach(session.extensions) { ext in
                        NavigationLink {
                            ExtensionDetailView(session: session, extensionItem: ext)
                        } label: {
                            ExtensionRowView(
                                extensionItem: ext,
                                isUpdating: pendingToggleIDs.contains(ext.identity),
                                onToggle: { enabled in
                                    Task {
                                        await toggleExtension(ext, enabled: enabled)
                                    }
                                }
                            )
                        }
                    }
                } header: {
                    Text("\(session.extensions.count) Installed")
                }
            }
        }
        .accessibilityIdentifier("extensionsList")
        .navigationTitle("Extensions")
        .refreshable {
            await session.refreshExtensions()
        }
        .task(id: session.connectionGeneration) {
            pendingToggleIDs.removeAll()
            actionError = nil
            await session.refreshExtensions()
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isPresentingInstallSheet = true
                } label: {
                    Label("Install Extension", systemImage: "plus")
                }
                .accessibilityIdentifier("installExtensionButton")
            }
        }
        .sheet(isPresented: $isPresentingInstallSheet) {
            InstallExtensionSheet(session: session)
        }
    }

    @ViewBuilder
    private var emptyStateSection: some View {
        Section {
            if session.isLoadingExtensions {
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Loading extensions...")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 28)
            } else {
                ContentUnavailableView {
                    Label("No Extensions", systemImage: "puzzlepiece.extension")
                } description: {
                    Text("Install extensions from a Git repository URL or local folder path to extend Gopeed.")
                } actions: {
                    Button {
                        isPresentingInstallSheet = true
                    } label: {
                        Label("Install Extension", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
        }
        .listRowBackground(Color.clear)
    }

    private func toggleExtension(_ ext: GopeedExtension, enabled: Bool) async {
        guard !pendingToggleIDs.contains(ext.identity) else { return }
        pendingToggleIDs.insert(ext.identity)
        actionError = nil
        defer { pendingToggleIDs.remove(ext.identity) }

        do {
            try await session.toggleExtension(ext, enabled: enabled)
        } catch {
            actionError = error.localizedDescription
        }
    }
}

// MARK: - Extension Row

private struct ExtensionRowView: View {
    let extensionItem: GopeedExtension
    let isUpdating: Bool
    let onToggle: (Bool) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(extensionItem.title.isEmpty ? extensionItem.name : extensionItem.title)
                        .font(.headline)
                        .lineLimit(1)

                    ExtensionBadge(
                        text: "v\(extensionItem.version)",
                        foreground: .accentColor,
                        background: Color.accentColor.opacity(0.14)
                    )

                    if extensionItem.devMode == true {
                        ExtensionBadge(
                            text: "DEV",
                            foreground: .orange,
                            background: Color.orange.opacity(0.16)
                        )
                    }
                }

                if let author = extensionItem.author?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !author.isEmpty {
                    Text("by \(author)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if let description = extensionItem.description?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !description.isEmpty {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            Toggle(
                "Enable \(extensionItem.title)",
                isOn: Binding(
                    get: { extensionItem.isEnabled },
                    set: { newValue in
                        if newValue != extensionItem.isEnabled {
                            onToggle(newValue)
                        }
                    }
                )
            )
            .labelsHidden()
            .disabled(isUpdating)
            .accessibilityIdentifier("extensionToggle_\(extensionItem.identity)")
        }
        .padding(.vertical, 4)
        .opacity(extensionItem.isEnabled ? 1.0 : 0.72)
    }
}

// MARK: - Install Extension Sheet

struct InstallExtensionSheet: View {
    let session: AppSession

    @Environment(\.dismiss) private var dismiss

    @State private var sourceURL = ""
    @State private var devMode = false
    @State private var isInstalling = false
    @State private var errorMessage: String?

    private var trimmedSource: String {
        sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        ExtensionErrorBanner(message: errorMessage) {
                            self.errorMessage = nil
                        }
                    }
                }

                Section {
                    TextField(
                        devMode ? "/path/to/extension-folder" : "https://github.com/owner/gopeed-extension",
                        text: $sourceURL
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(devMode ? .default : .URL)
                    .accessibilityIdentifier("installExtensionURLField")

                    Toggle("Developer Mode", isOn: $devMode)
                        .accessibilityIdentifier("installExtensionDevModeToggle")
                } header: {
                    Text("Extension Source")
                } footer: {
                    if devMode {
                        Text("Loads an unpacked extension from a local directory path on the Gopeed server.")
                    } else {
                        Text("Enter a Git repository URL (for example, a GitHub repository URL) to install on the Gopeed server.")
                    }
                }
            }
            .navigationTitle("Install Extension")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .disabled(isInstalling)
                }

                ToolbarItem(placement: .confirmationAction) {
                    if isInstalling {
                        ProgressView()
                    } else {
                        Button("Install") {
                            Task {
                                await install()
                            }
                        }
                        .disabled(trimmedSource.isEmpty)
                        .accessibilityIdentifier("confirmInstallExtensionButton")
                    }
                }
            }
        }
    }

    private func install() async {
        guard !trimmedSource.isEmpty else { return }
        isInstalling = true
        errorMessage = nil
        defer { isInstalling = false }

        do {
            _ = try await session.installExtension(url: trimmedSource, devMode: devMode)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Shared Extension Subviews

struct ExtensionBadge: View {
    let text: String
    let foreground: Color
    let background: Color

    var body: some View {
        Text(text)
            .font(.caption2.monospaced().weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(background, in: Capsule())
    }
}

struct ExtensionErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
            Spacer(minLength: 4)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Error")
        }
        .padding(.vertical, 2)
    }
}
