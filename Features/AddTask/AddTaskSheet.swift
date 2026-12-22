import SwiftUI

/// Modal sheet for creating a single resolved/direct task or a batch of URLs.
public struct AddTaskSheet: View {
    @Bindable public var session: AppSession

    @Environment(\.dismiss) private var dismiss

    @State private var mode: AddTaskMode = .single
    @State private var urlText: String = ""
    @State private var batchText: String = ""
    @State private var customName: String = ""
    @State private var savePath: String = ""
    @State private var connections: Int = 0
    @State private var skipVerifyCert = false
    @State private var autoExtract = false
    @State private var archivePassword: String = ""
    @State private var deleteAfterExtract = false
    @State private var autoTorrent = false
    @State private var headers: [AddTaskHeaderDraft] = []
    @State private var resolvedResult: ResolveResult?
    @State private var resolvedForRequest: ResolveRequest?
    @State private var resolvedForGeneration: UInt64?
    @State private var selectedFileIndexes: Set<Int> = []
    @State private var isResolving = false
    @State private var isCreating = false
    @State private var errorMessage: String?
    @State private var partialBatchMessage: String?
    @State private var showPartialBatchAlert = false

    public init(session: AppSession) {
        self.session = session
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Mode", selection: $mode) {
                        ForEach(AddTaskMode.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("addTaskModePicker")
                }

                if mode == .single {
                    AddTaskSingleSections(
                        urlText: $urlText,
                        customName: $customName,
                        savePath: $savePath,
                        connections: $connections,
                        skipVerifyCert: $skipVerifyCert,
                        autoExtract: $autoExtract,
                        archivePassword: $archivePassword,
                        deleteAfterExtract: $deleteAfterExtract,
                        autoTorrent: $autoTorrent,
                        headers: $headers,
                        selectedFileIndexes: $selectedFileIndexes,
                        resolvedResult: resolvedResult,
                        isResolving: isResolving,
                        onResolve: { Task { await resolveResource() } }
                    )
                } else {
                    AddTaskBatchSections(
                        batchText: $batchText,
                        savePath: $savePath,
                        connections: $connections
                    )
                }

                if let errorMessage, !errorMessage.isEmpty {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        session.isPresentingAddTask = false
                        dismiss()
                    }
                    .accessibilityIdentifier("cancelAddTaskButton")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create Task") {
                        Task { await create() }
                    }
                    .disabled(!canCreate || isCreating)
                    .accessibilityIdentifier("createTaskSubmitButton")
                }
            }
            .disabled(isCreating)
            .overlay {
                if isCreating {
                    ProgressView("Creating…")
                        .padding(20)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            .task {
                await prepareDefaults()
            }
            .onChange(of: urlText) { _, _ in
                invalidateResolvedResult()
            }
            .onChange(of: headers) { _, _ in
                invalidateResolvedResult()
            }
            .onChange(of: skipVerifyCert) { _, _ in
                invalidateResolvedResult()
            }
            .onChange(of: session.connectionGeneration) { _, _ in
                invalidateResolvedResult()
            }
            .alert("Partial Success", isPresented: $showPartialBatchAlert) {
                Button("OK") {
                    dismissSheet()
                }
            } message: {
                Text(partialBatchMessage ?? "")
            }
        }
        .accessibilityIdentifier("addTaskSheet")
    }
}

private extension AddTaskSheet {
    var trimmedURL: String {
        urlText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var batchURLs: [String] {
        batchText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var canCreate: Bool {
        switch mode {
        case .single:
            return !trimmedURL.isEmpty
        case .batch:
            return !batchURLs.isEmpty
        }
    }

    var currentResolveRequest: ResolveRequest {
        ResolveRequest(req: makeRequest(url: trimmedURL), opts: makeOptions(includeSelectFiles: false))
    }

    var canUseResolvedTask: Bool {
        resolvedResult != nil
            && resolvedForRequest == currentResolveRequest
            && resolvedForGeneration == session.connectionGeneration
    }

    @MainActor
    func prepareDefaults() async {
        if session.serverConfig == nil {
            await session.refreshConfig()
        }
        if savePath.isEmpty {
            savePath = session.serverConfig?.downloadDir ?? ""
        }
        if let archive = session.serverConfig?.archive {
            autoExtract = archive.autoExtract
            deleteAfterExtract = archive.deleteAfterExtract ?? false
        }
        if let torrent = session.serverConfig?.autoTorrent {
            autoTorrent = torrent.enable
        }
    }

    @MainActor
    func resolveResource() async {
        guard let client = session.client else {
            errorMessage = "Not connected to a Gopeed server."
            return
        }
        isResolving = true
        errorMessage = nil
        defer { isResolving = false }

        let resolveRequest = currentResolveRequest
        let generation = session.connectionGeneration

        do {
            let result = try await client.resolve(resolveRequest)
            guard resolveRequest == currentResolveRequest, generation == session.connectionGeneration else {
                return
            }
            resolvedResult = result
            selectedFileIndexes = Set(result.res.files.indices)
            if customName.isEmpty, !result.res.name.isEmpty {
                customName = result.res.name
            }
            resolvedForRequest = currentResolveRequest
            resolvedForGeneration = generation
        } catch {
            guard resolveRequest == currentResolveRequest, generation == session.connectionGeneration else {
                return
            }
            invalidateResolvedResult()
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    func create() async {
        guard let client = session.client else {
            errorMessage = "Not connected to a Gopeed server."
            return
        }
        isCreating = true
        errorMessage = nil
        defer { isCreating = false }

        do {
            if mode == .batch {
                try await createBatch(using: client)
            } else {
                try await createSingle(using: client)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    func createSingle(using client: any GopeedAPIClientProtocol) async throws {
        let createdID: String
        if canUseResolvedTask, let resolvedResult {
            createdID = try await client.createTask(
                CreateTaskWithResolve(rid: resolvedResult.id, opts: makeOptions(includeSelectFiles: true))
            )
        } else {
            createdID = try await client.createTask(
                CreateTaskWithRequest(req: makeRequest(url: trimmedURL), opts: makeOptions(includeSelectFiles: true))
            )
        }
        await session.refreshTasks()
        session.selectedTaskID = createdID
        dismissSheet()
    }

    @MainActor
    func createBatch(using client: any GopeedAPIClientProtocol) async throws {
        let requests = batchURLs.map { DownloadRequest(url: $0) }
        let submittedCount = requests.count
        let response = try await client.createTaskBatch(
            CreateTaskBatchRequest(reqs: requests, opts: makeOptions(includeSelectFiles: false))
        )

        if response.taskIds.isEmpty {
            errorMessage = "The server did not create any tasks."
            return
        }

        await session.refreshTasks()

        if response.taskIds.count < submittedCount {
            let message = "Created \(response.taskIds.count) of \(submittedCount) tasks."
            session.actionBannerMessage = message
            partialBatchMessage = message
            showPartialBatchAlert = true
            return
        }

        dismissSheet()
    }

    func dismissSheet() {
        session.isPresentingAddTask = false
        dismiss()
    }

    func invalidateResolvedResult() {
        resolvedResult = nil
        resolvedForRequest = nil
        resolvedForGeneration = nil
        selectedFileIndexes.removeAll()
    }

    func makeRequest(url: String) -> DownloadRequest {
        let headerMap = compiledHeaders()
        let extra: ReqExtra? = headerMap.isEmpty ? nil : .http(HttpReqExtra(header: headerMap))
        return DownloadRequest(
            url: url,
            extra: extra,
            skipVerifyCert: skipVerifyCert ? true : nil
        )
    }

    func makeOptions(includeSelectFiles: Bool) -> DownloadOptions {
        let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        let path = savePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = archivePassword.trimmingCharacters(in: .whitespacesAndNewlines)
        let selectFiles: [Int]?
        if includeSelectFiles, resolvedResult != nil, !selectedFileIndexes.isEmpty {
            selectFiles = selectedFileIndexes.sorted()
        } else {
            selectFiles = nil
        }

        return DownloadOptions(
            name: name.isEmpty ? nil : name,
            path: path.isEmpty ? nil : path,
            selectFiles: selectFiles,
            extra: HttpOptsExtra(
                connections: connections > 0 ? connections : nil,
                autoTorrent: autoTorrent,
                autoExtract: autoExtract,
                archivePassword: password.isEmpty ? nil : password,
                deleteAfterExtract: autoExtract ? deleteAfterExtract : nil
            )
        )
    }

    func compiledHeaders() -> [String: String] {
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
}
