import SwiftUI

/// Detail screen for inspecting a Gopeed extension, checking updates, editing dynamic settings, and uninstalling.
public struct ExtensionDetailView: View {
    fileprivate enum BannerStyle {
        case success
        case error
    }

    fileprivate struct BannerMessage: Equatable {
        let style: BannerStyle
        let text: String
    }

    public let session: AppSession
    public let extensionIdentity: String
    private let initialGeneration: UInt64

    @Environment(\.dismiss) private var dismiss

    @State private var refreshedExtension: GopeedExtension?
    @State private var refreshedGeneration: UInt64?
    @State private var isRemovedOnServer = false
    @State private var settingDrafts: [String: JSONValue] = [:]
    @State private var numberTextDrafts: [String: String] = [:]
    @State private var isToggling = false
    @State private var isCheckingUpdate = false
    @State private var isUpgrading = false
    @State private var hasCheckedUpdate = false
    @State private var updateCheckResult: UpdateCheckExtensionResponse?
    @State private var isSavingSettings = false
    @State private var isDeleting = false
    @State private var showUninstallConfirmation = false
    @State private var banner: BannerMessage?

    public init(session: AppSession, extensionIdentity: String, initialGeneration: UInt64? = nil) {
        self.session = session
        self.extensionIdentity = extensionIdentity
        self.initialGeneration = initialGeneration ?? session.connectionGeneration
    }

    public init(session: AppSession, extensionItem: GopeedExtension) {
        self.init(session: session, extensionIdentity: extensionItem.identity, initialGeneration: session.connectionGeneration)
    }

    private var liveExtension: GopeedExtension? {
        guard session.connectionGeneration == initialGeneration, !isRemovedOnServer else {
            return nil
        }
        guard let listed = session.extensions.first(where: { $0.identity == extensionIdentity }) else {
            return nil
        }
        if refreshedGeneration == initialGeneration, let refreshedExtension {
            return refreshedExtension
        }
        return listed
    }

    public var body: some View {
        Group {
            if let ext = liveExtension {
                detailForm(for: ext)
            } else {
                ContentUnavailableView(
                    "Extension Unavailable",
                    systemImage: "puzzlepiece.extension",
                    description: Text("This extension was removed or belongs to a previous server session.")
                )
            }
        }
        .navigationTitle(liveExtension.map { $0.title.isEmpty ? $0.name : $0.title } ?? "Extension")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(session.connectionGeneration)-\(extensionIdentity)") {
            await refreshExtensionDetail()
        }
    }

    private func detailForm(for currentExtension: GopeedExtension) -> some View {
        Form {
            if let banner {
                Section {
                    bannerView(banner)
                }
            }

            ExtensionDetailOverviewSection(
                ext: currentExtension,
                isToggling: isToggling,
                onToggle: { newValue in
                    Task { await toggleEnabled(currentExtension, enabled: newValue) }
                }
            )
            ExtensionDetailLinksSection(ext: currentExtension)
            updatesSection(for: currentExtension)

            if let settings = currentExtension.settings, !settings.isEmpty {
                ExtensionSettingsSection(
                    settings: settings,
                    settingDrafts: $settingDrafts,
                    numberTextDrafts: $numberTextDrafts,
                    isSaving: isSavingSettings,
                    onSave: {
                        Task {
                            await saveSettings(for: currentExtension, settings: settings)
                        }
                    }
                )
            }

            uninstallSection
        }
        .refreshable {
            await refreshExtensionDetail()
        }
        .onAppear { loadSettingDrafts(from: currentExtension) }
        .onChange(of: currentExtension.settings) { _, _ in loadSettingDrafts(from: currentExtension) }
        .confirmationDialog(
            "Uninstall \(currentExtension.title)?",
            isPresented: $showUninstallConfirmation,
            titleVisibility: .visible
        ) {
            Button("Uninstall Extension", role: .destructive) {
                Task { await uninstallExtension(currentExtension) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the extension and its configuration from the Gopeed server.")
        }
    }
}

// MARK: - Sections

private extension ExtensionDetailView {
    func updatesSection(for currentExtension: GopeedExtension) -> some View {
        Section("Updates") {
            Button {
                Task { await checkForUpdates(for: currentExtension) }
            } label: {
                HStack {
                    Label("Check for Updates", systemImage: "arrow.triangle.2.circlepath")
                    Spacer()
                    if isCheckingUpdate { ProgressView() }
                }
            }
            .disabled(isCheckingUpdate || isUpgrading)
            .accessibilityIdentifier("checkExtensionUpdateButton")

            if hasCheckedUpdate {
                if let result = updateCheckResult, result.hasUpdate {
                    Label("Version \(result.newVersion) available", systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.green)

                    Button {
                        Task { await upgradeExtension(currentExtension) }
                    } label: {
                        HStack {
                            Label("Upgrade Now", systemImage: "arrow.down.circle.fill")
                                .fontWeight(.semibold)
                            Spacer()
                            if isUpgrading { ProgressView() }
                        }
                    }
                    .disabled(isUpgrading)
                    .accessibilityIdentifier("upgradeExtensionButton")
                } else {
                    Label("Up to date (v\(currentExtension.version))", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    var uninstallSection: some View {
        Section {
            Button(role: .destructive) {
                showUninstallConfirmation = true
            } label: {
                HStack {
                    Spacer()
                    if isDeleting {
                        ProgressView()
                            .padding(.trailing, 6)
                    }
                    Label("Uninstall Extension", systemImage: "trash")
                    Spacer()
                }
            }
            .disabled(isDeleting)
            .accessibilityIdentifier("uninstallExtensionButton")
        }
    }

    func bannerView(_ banner: BannerMessage) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: banner.style == .success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(banner.style == .success ? .green : .red)
            Text(banner.text)
                .font(.footnote)
            Spacer(minLength: 4)
            Button {
                self.banner = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
    }
}

// MARK: - Actions

private extension ExtensionDetailView {
    func refreshExtensionDetail() async {
        guard session.connectionGeneration == initialGeneration,
              let client = session.client else {
            refreshedExtension = nil
            refreshedGeneration = nil
            return
        }
        let gen = session.connectionGeneration
        do {
            let fresh = try await client.getExtension(identity: extensionIdentity)
            guard !Task.isCancelled,
                  gen == session.connectionGeneration,
                  gen == initialGeneration else {
                return
            }
            refreshedExtension = fresh
            refreshedGeneration = gen
            isRemovedOnServer = false
            loadSettingDrafts(from: fresh)
            await session.refreshExtensions()
        } catch let error as GopeedAPIError {
            guard !Task.isCancelled,
                  gen == session.connectionGeneration,
                  gen == initialGeneration else {
                return
            }
            switch error {
            case .httpError(let statusCode, _) where statusCode == 404:
                refreshedExtension = nil
                refreshedGeneration = nil
                isRemovedOnServer = true
                await session.refreshExtensions()
            case .serverError(let code, let message)
                where code == 404 || message.lowercased().contains("not found") || message.lowercased().contains("not exist"):
                refreshedExtension = nil
                refreshedGeneration = nil
                isRemovedOnServer = true
                await session.refreshExtensions()
            default:
                banner = BannerMessage(style: .error, text: error.localizedDescription)
            }
        } catch {
            guard !Task.isCancelled,
                  gen == session.connectionGeneration,
                  gen == initialGeneration else {
                return
            }
            banner = BannerMessage(style: .error, text: error.localizedDescription)
        }
    }

    func loadSettingDrafts(from ext: GopeedExtension) {
        var drafts: [String: JSONValue] = [:]
        var numberTexts: [String: String] = [:]

        for setting in ext.settings ?? [] {
            let value = setting.value ?? ExtensionSettingsSection.defaultValue(for: setting)
            drafts[setting.name] = value
            if setting.type == .number {
                numberTexts[setting.name] = ExtensionSettingsSection.formatNumberDraft(value)
            }
        }

        settingDrafts = drafts
        numberTextDrafts = numberTexts
    }

    func toggleEnabled(_ ext: GopeedExtension, enabled: Bool) async {
        guard session.connectionGeneration == initialGeneration else { return }
        let gen = session.connectionGeneration
        isToggling = true
        banner = nil
        defer { isToggling = false }
        do {
            try await session.toggleExtension(ext, enabled: enabled)
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            refreshedExtension = nil
            refreshedGeneration = nil
        } catch {
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            banner = BannerMessage(style: .error, text: error.localizedDescription)
        }
    }

    func checkForUpdates(for ext: GopeedExtension) async {
        guard session.connectionGeneration == initialGeneration else { return }
        let gen = session.connectionGeneration
        isCheckingUpdate = true
        banner = nil
        defer { isCheckingUpdate = false }
        do {
            let result = try await session.checkExtensionUpdate(ext)
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            updateCheckResult = result
            hasCheckedUpdate = true
        } catch {
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            banner = BannerMessage(style: .error, text: error.localizedDescription)
        }
    }

    func upgradeExtension(_ ext: GopeedExtension) async {
        guard session.connectionGeneration == initialGeneration else { return }
        let gen = session.connectionGeneration
        isUpgrading = true
        banner = nil
        defer { isUpgrading = false }
        do {
            try await session.upgradeExtension(ext)
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            refreshedExtension = nil
            refreshedGeneration = nil
            updateCheckResult = nil
            hasCheckedUpdate = false
            banner = BannerMessage(style: .success, text: "Extension upgraded successfully.")
        } catch {
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            banner = BannerMessage(style: .error, text: error.localizedDescription)
        }
    }

    func saveSettings(for ext: GopeedExtension, settings: [ExtensionSetting]) async {
        guard session.connectionGeneration == initialGeneration else { return }
        let payloadResult = ExtensionSettingsSection.buildPayload(
            settings: settings,
            settingDrafts: settingDrafts,
            numberTextDrafts: numberTextDrafts
        )
        let payload: [String: JSONValue]
        switch payloadResult {
        case let .success(validPayload):
            payload = validPayload
        case let .failure(validationError):
            banner = BannerMessage(style: .error, text: validationError.message)
            return
        }

        let gen = session.connectionGeneration
        isSavingSettings = true
        banner = nil
        defer { isSavingSettings = false }

        do {
            try await session.updateExtensionSettings(ext, settings: payload)
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            refreshedExtension = nil
            refreshedGeneration = nil
            banner = BannerMessage(style: .success, text: "Settings saved.")
        } catch {
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            banner = BannerMessage(style: .error, text: error.localizedDescription)
        }
    }

    func uninstallExtension(_ ext: GopeedExtension) async {
        guard session.connectionGeneration == initialGeneration else { return }
        let gen = session.connectionGeneration
        isDeleting = true
        banner = nil
        defer { isDeleting = false }
        do {
            try await session.deleteExtension(ext)
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            refreshedExtension = nil
            refreshedGeneration = nil
            isRemovedOnServer = true
            dismiss()
        } catch {
            guard gen == session.connectionGeneration, gen == initialGeneration else { return }
            banner = BannerMessage(style: .error, text: error.localizedDescription)
        }
    }
}
