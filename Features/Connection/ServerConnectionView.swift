import SwiftUI
import UIKit

/// Remote sign-in screen for connecting to a self-hosted Gopeed server.
public struct ServerConnectionView: View {
    @Bindable public var session: AppSession
    public var isModal: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var host: String = ""
    @State private var apiKey: String = ""
    @State private var serverName: String = ""
    @State private var isAPIKeyVisible: Bool = false
    @State private var editingProfileID: UUID?
    @State private var editingOriginalOrigin: String?
    @State private var hasEditedAPIKey: Bool = false
    @State private var isTesting: Bool = false
    @State private var verifiedInfo: ServerInfo?
    @State private var testError: String?
    @State private var keychainError: String?
    @State private var profilePendingDeletion: ServerProfile?
    @FocusState private var focusedField: ConnectionFormField?

    public init(session: AppSession, isModal: Bool = false) {
        self.session = session
        self.isModal = isModal
    }

    private var usesWideLayout: Bool {
        isModal || horizontalSizeClass == .regular
    }

    private var canSubmit: Bool {
        !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !session.isConnecting && !isTesting
    }

    private var formErrorMessage: String? {
        keychainError ?? testError ?? session.connectionError
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: usesWideLayout ? 28 : 20) {
                    ConnectionBrandHeader(usesWideLayout: usesWideLayout)
                    ConnectionFormCard(
                        host: $host,
                        apiKey: $apiKey,
                        serverName: $serverName,
                        isAPIKeyVisible: $isAPIKeyVisible,
                        focusedField: $focusedField,
                        usesWideLayout: usesWideLayout,
                        verifiedInfo: verifiedInfo,
                        errorMessage: formErrorMessage,
                        isTesting: isTesting,
                        isConnecting: session.isConnecting,
                        canSubmit: canSubmit,
                        onPasteHost: pasteHost,
                        onAPIKeyEdited: handleAPIKeyEdited,
                        onTest: { Task { await testConnection() } },
                        onConnect: { Task { await connect() } }
                    )
                    if !session.profileStore.profiles.isEmpty {
                        SavedServersCard(
                            profiles: session.profileStore.profiles,
                            activeProfileID: session.activeProfile?.id,
                            isConnecting: session.isConnecting,
                            onConnect: { profile in
                                Task { await connectSaved(profile) }
                            },
                            onEdit: populateForm,
                            onDelete: { profilePendingDeletion = $0 }
                        )
                    }
                }
                .frame(maxWidth: usesWideLayout ? 540 : .infinity)
                .padding(.horizontal, usesWideLayout ? 28 : 16)
                .padding(.vertical, usesWideLayout ? 32 : 20)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(isModal ? "Connect Server" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isModal {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            dismiss()
                        }
                    }
                }
            }
            .confirmationDialog(
                "Delete Saved Server?",
                isPresented: Binding(
                    get: { profilePendingDeletion != nil },
                    set: { if !$0 { profilePendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete Server", role: .destructive) {
                    if let profile = profilePendingDeletion {
                        if editingProfileID == profile.id {
                            clearForm()
                        }
                        session.deleteSavedProfile(profile)
                    }
                    profilePendingDeletion = nil
                }
                Button("Cancel", role: .cancel) {
                    profilePendingDeletion = nil
                }
            } message: {
                if let profile = profilePendingDeletion {
                    Text("Remove \(profile.name) from this device. The Gopeed server itself is not changed.")
                }
            }
            .onChange(of: host) { _, newHost in
                verifiedInfo = nil
                clearPrefillIfOriginChanged(newHost)
            }
        }
    }

    private func pasteHost() {
        if let pasted = UIPasteboard.general.string {
            host = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
            verifiedInfo = nil
            testError = nil
        }
    }

    private func populateForm(from profile: ServerProfile) {
        editingProfileID = profile.id
        hasEditedAPIKey = false
        editingOriginalOrigin = ConnectionHostOrigin.normalized(from: profile.hostURLString)
        host = profile.hostURLString
        serverName = profile.name
        verifiedInfo = nil
        testError = nil
        session.connectionError = nil
        focusedField = .host

        do {
            apiKey = try session.profileStore.loadAPIKey(for: profile.id) ?? ""
            keychainError = nil
        } catch {
            apiKey = ""
            keychainError = error.localizedDescription
        }
    }

    private func clearForm() {
        editingProfileID = nil
        editingOriginalOrigin = nil
        hasEditedAPIKey = false
        host = ""
        apiKey = ""
        serverName = ""
        verifiedInfo = nil
        testError = nil
        keychainError = nil
    }

    private func handleAPIKeyEdited() {
        hasEditedAPIKey = true
        keychainError = nil
    }

    private func clearPrefillIfOriginChanged(_ newHost: String) {
        guard !hasEditedAPIKey, let originalOrigin = editingOriginalOrigin else { return }
        let currentOrigin = ConnectionHostOrigin.normalized(from: newHost)
        guard currentOrigin != originalOrigin else { return }
        apiKey = ""
        editingOriginalOrigin = nil
    }

    @MainActor
    private func testConnection() async {
        focusedField = nil
        isTesting = true
        testError = nil
        verifiedInfo = nil
        session.connectionError = nil
        defer { isTesting = false }

        do {
            verifiedInfo = try await session.testConnection(host: host, apiKey: apiKey)
        } catch {
            testError = error.localizedDescription
        }
    }

    @MainActor
    private func connect() async {
        focusedField = nil
        testError = nil
        do {
            _ = try await session.connect(
                host: host,
                apiKey: apiKey,
                name: serverName,
                existingProfileID: editingProfileID
            )
            if isModal {
                dismiss()
            }
        } catch {
            // session.connectionError is already populated by AppSession.connect.
        }
    }

    @MainActor
    private func connectSaved(_ profile: ServerProfile) async {
        testError = nil
        verifiedInfo = nil
        do {
            try await session.connectToSavedProfile(profile)
            if isModal {
                dismiss()
            }
        } catch {
            // session.connectionError is already populated by AppSession.connect.
        }
    }
}
