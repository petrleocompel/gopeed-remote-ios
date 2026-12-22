import SwiftUI

/// Sheet for editing an existing task's HTTP URL/headers or BitTorrent file selection.
struct PatchTaskSheet: View {
    let session: AppSession
    let task: GopeedTask

    @Environment(\.dismiss) private var dismiss

    @State private var url: String = ""
    @State private var headers: [HeaderDraft] = []
    @State private var initialHeaderKeys: Set<String> = []
    @State private var selectedFileIndexes: Set<Int> = []
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if task.protocolType == .bt {
                    btFilesSection
                } else {
                    httpSection
                }

                if let errorMessage, !errorMessage.isEmpty {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Edit Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task { await save() }
                    }
                    .disabled(
                        isSaving ||
                        (task.protocolType != .bt && url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    )
                }
            }
            .onAppear(perform: populate)
        }
    }

    private var httpSection: some View {
        Group {
            Section("Request") {
                TextField("URL", text: $url)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Section {
                ForEach($headers) { $header in
                    HStack {
                        TextField("Name", text: $header.key)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .disabled(header.isPersistedOnServer)
                        TextField("Value", text: $header.value)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    .deleteDisabled(header.isPersistedOnServer)
                }
                .onDelete(perform: deleteUnsavedHeaders)
                Button("Add Header") {
                    headers.append(HeaderDraft())
                }
            } header: {
                Text("Custom Headers")
            } footer: {
                Text("Gopeed merges HTTP headers on update and keeps omitted server headers.")
            }
        }
    }

    @ViewBuilder
    private var btFilesSection: some View {
        let files = task.meta.res?.files ?? []
        Section("Files") {
            if files.isEmpty {
                Text("No files available for this torrent.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(files.enumerated()), id: \.offset) { index, file in
                    Button {
                        if selectedFileIndexes.contains(index) {
                            selectedFileIndexes.remove(index)
                        } else {
                            selectedFileIndexes.insert(index)
                        }
                    } label: {
                        HStack {
                            Image(systemName: selectedFileIndexes.contains(index) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selectedFileIndexes.contains(index) ? Color.accentColor : Color.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(file.fullPath)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                Text(Formatters.formatBytes(file.size))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    private func populate() {
        url = task.meta.req.url
        if let headerMap = task.meta.req.extra?.http?.header, !headerMap.isEmpty {
            initialHeaderKeys = Set(headerMap.keys)
            headers = headerMap.keys.sorted().map {
                HeaderDraft(key: $0, value: headerMap[$0] ?? "", isPersistedOnServer: true)
            }
        } else {
            initialHeaderKeys = []
            headers = []
        }

        let files = task.meta.res?.files ?? []
        if let selected = task.meta.opts?.selectFiles {
            selectedFileIndexes = Set(selected)
        } else {
            selectedFileIndexes = Set(files.indices)
        }
    }

    @MainActor
    private func save() async {
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            if task.protocolType == .bt {
                var opts = task.meta.opts ?? DownloadOptions()
                opts.selectFiles = selectedFileIndexes.sorted()
                try await session.patchTask(id: task.id, request: PatchTaskRequest(opts: opts))
            } else {
                var request = task.meta.req
                request.url = url.trimmingCharacters(in: .whitespacesAndNewlines)
                let headerMap = compiledHeaders()
                var extra = request.extra?.http ?? HttpReqExtra()
                extra.header = headerMap.isEmpty ? nil : headerMap
                request.extra = .http(extra)
                try await session.patchTask(id: task.id, request: PatchTaskRequest(req: request))
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func compiledHeaders() -> [String: String] {
        var result: [String: String] = [:]
        for header in headers {
            let key = header.key.trimmingCharacters(in: .whitespacesAndNewlines)
            let value = header.value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                result[key] = value
            }
        }
        return result
    }

    private func deleteUnsavedHeaders(at offsets: IndexSet) {
        let removable = offsets.filter { index in
            guard headers.indices.contains(index) else { return false }
            let header = headers[index]
            if header.isPersistedOnServer {
                return false
            }
            let key = header.key.trimmingCharacters(in: .whitespacesAndNewlines)
            return key.isEmpty || !initialHeaderKeys.contains(key)
        }
        headers.remove(atOffsets: IndexSet(removable))
    }
}

private struct HeaderDraft: Identifiable, Hashable {
    let id = UUID()
    var key: String = ""
    var value: String = ""
    var isPersistedOnServer: Bool = false
}
