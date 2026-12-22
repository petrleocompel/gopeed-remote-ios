import SwiftUI
import UIKit

enum ConnectionFormField: Hashable {
    case host
    case apiKey
    case serverName
}

struct ConnectionFormCard: View {
    @Binding var host: String
    @Binding var apiKey: String
    @Binding var serverName: String
    @Binding var isAPIKeyVisible: Bool
    var focusedField: FocusState<ConnectionFormField?>.Binding
    let usesWideLayout: Bool
    let verifiedInfo: ServerInfo?
    let errorMessage: String?
    let isTesting: Bool
    let isConnecting: Bool
    let canSubmit: Bool
    let onPasteHost: () -> Void
    let onAPIKeyEdited: () -> Void
    let onTest: () -> Void
    let onConnect: () -> Void

    private var showsHTTPCleartextNotice: Bool {
        host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("http://")
    }

    private var apiKeyBinding: Binding<String> {
        Binding(
            get: { apiKey },
            set: { newValue in
                guard newValue != apiKey else { return }
                apiKey = newValue
                onAPIKeyEdited()
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            labeledField(title: "Host URL") {
                HStack(spacing: 8) {
                    TextField("https://gopeed.example.com:9999", text: $host)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.URL)
                        .focused(focusedField, equals: .host)
                        .accessibilityIdentifier("connectHostField")
                    Button("Paste", action: onPasteHost)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }
            }

            if showsHTTPCleartextNotice {
                Text("HTTP sends your API key in cleartext. Use HTTPS outside trusted networks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            labeledField(title: "API Key") {
                HStack(spacing: 8) {
                    Group {
                        if isAPIKeyVisible {
                            TextField("Optional API token", text: apiKeyBinding)
                                .accessibilityIdentifier("connectApiKeyField")
                        } else {
                            SecureField("Optional API token", text: apiKeyBinding)
                                .accessibilityIdentifier("connectApiKeyField")
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.password)
                    .focused(focusedField, equals: .apiKey)

                    Button {
                        isAPIKeyVisible.toggle()
                    } label: {
                        Image(systemName: isAPIKeyVisible ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(isAPIKeyVisible ? "Hide API Key" : "Show API Key")
                }
                Text("Sent via X-Api-Token header and stored securely in iOS Keychain.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            labeledField(title: "Server Name") {
                TextField("Optional display name", text: $serverName)
                    .textInputAutocapitalization(.words)
                    .focused(focusedField, equals: .serverName)
                    .accessibilityIdentifier("connectServerNameField")
            }

            if let verifiedInfo {
                Label("Gopeed v\(verifiedInfo.version) · \(verifiedInfo.os)/\(verifiedInfo.arch)", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if let errorMessage, !errorMessage.isEmpty {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            HStack(spacing: 12) {
                Button(action: onTest) {
                    if isTesting {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("Test Connection")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .disabled(!canSubmit)
                .accessibilityIdentifier("testConnectionButton")

                Button(action: onConnect) {
                    if isConnecting {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity)
                    } else {
                        Text("Connect")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSubmit)
                .accessibilityIdentifier("connectSubmitButton")
            }
        }
        .padding(usesWideLayout ? 24 : 16)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        }
    }

    private func labeledField<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            content()
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    Color(.tertiarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
        }
    }
}

/// Normalized `scheme://host[:port]` used to keep a saved API key bound to its original origin.
enum ConnectionHostOrigin {
    static func normalized(from rawInput: String) -> String? {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              let rawScheme = components.scheme, !rawScheme.isEmpty,
              let host = components.host, !host.isEmpty else {
            return nil
        }

        let scheme = rawScheme.lowercased()
        let renderedHost = host.contains(":") ? "[\(host)]" : host.lowercased()
        if let port = components.port {
            return "\(scheme)://\(renderedHost):\(port)"
        }
        return "\(scheme)://\(renderedHost)"
    }
}
