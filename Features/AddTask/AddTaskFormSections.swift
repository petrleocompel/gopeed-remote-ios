import SwiftUI
import UIKit

enum AddTaskMode: String, CaseIterable, Identifiable {
    case single
    case batch

    var id: String { rawValue }

    var title: String {
        switch self {
        case .single: return "Single"
        case .batch: return "Batch"
        }
    }
}

struct AddTaskHeaderDraft: Identifiable, Hashable {
    let id = UUID()
    var key: String = ""
    var value: String = ""
}

struct AddTaskSingleSections: View {
    @Binding var urlText: String
    @Binding var customName: String
    @Binding var savePath: String
    @Binding var connections: Int
    @Binding var skipVerifyCert: Bool
    @Binding var autoExtract: Bool
    @Binding var archivePassword: String
    @Binding var deleteAfterExtract: Bool
    @Binding var autoTorrent: Bool
    @Binding var headers: [AddTaskHeaderDraft]
    @Binding var selectedFileIndexes: Set<Int>
    let resolvedResult: ResolveResult?
    let isResolving: Bool
    let onResolve: () -> Void

    var body: some View {
        Section("Source") {
            HStack {
                TextField("https://example.com/file.zip or magnet:?xt=…", text: $urlText)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("addTaskUrlField")
                Button("Paste") {
                    if let pasted = UIPasteboard.general.string {
                        urlText = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                .font(.caption.weight(.semibold))
            }

            Button(action: onResolve) {
                if isResolving {
                    ProgressView()
                } else {
                    Label("Resolve Resource", systemImage: "magnifyingglass")
                }
            }
            .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isResolving)
            .accessibilityIdentifier("resolveTaskButton")
        }

        if let resolvedResult {
            AddTaskResolvedSection(result: resolvedResult, selectedFileIndexes: $selectedFileIndexes)
        }

        Section("Download Options") {
            TextField("Custom file name", text: $customName)
            TextField("Save path", text: $savePath)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            AddTaskConnectionsStepper(connections: $connections)
            Toggle("Skip TLS certificate verification", isOn: $skipVerifyCert)
            Toggle("Auto-extract archives", isOn: $autoExtract)
            if autoExtract {
                SecureField("Archive password (optional)", text: $archivePassword)
                Toggle("Delete archive after extract", isOn: $deleteAfterExtract)
            }
            Toggle("Auto-convert torrent files", isOn: $autoTorrent)
        }

        Section("Custom HTTP Headers") {
            ForEach($headers) { $header in
                HStack {
                    TextField("Name", text: $header.key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Value", text: $header.value)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .onDelete { offsets in
                headers.remove(atOffsets: offsets)
            }
            Button("Add Header") {
                headers.append(AddTaskHeaderDraft())
            }
        }
    }
}

struct AddTaskBatchSections: View {
    @Binding var batchText: String
    @Binding var savePath: String
    @Binding var connections: Int

    var body: some View {
        Section("URLs") {
            TextEditor(text: $batchText)
                .frame(minHeight: 160)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("addTaskBatchField")
            Text("One URL or magnet link per line.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Shared Options") {
            TextField("Save path", text: $savePath)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            AddTaskConnectionsStepper(connections: $connections)
        }
    }
}

struct AddTaskResolvedSection: View {
    let result: ResolveResult
    @Binding var selectedFileIndexes: Set<Int>

    var body: some View {
        Section("Resolved Resource") {
            labeledValue("Name", result.res.name.isEmpty ? "Untitled resource" : result.res.name)
            labeledValue("Size", Formatters.formatBytes(result.res.size))
            HStack {
                Text("Range Support")
                Spacer()
                Text(result.res.range ? "Supported" : "Not supported")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((result.res.range ? Color.green : Color.orange).opacity(0.16), in: Capsule())
                    .foregroundStyle(result.res.range ? Color.green : Color.orange)
            }

            if !result.res.files.isEmpty {
                ForEach(Array(result.res.files.enumerated()), id: \.offset) { index, file in
                    Button {
                        toggleFile(index)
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

    private func labeledValue(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func toggleFile(_ index: Int) {
        if selectedFileIndexes.contains(index) {
            selectedFileIndexes.remove(index)
        } else {
            selectedFileIndexes.insert(index)
        }
    }
}

struct AddTaskConnectionsStepper: View {
    @Binding var connections: Int

    var body: some View {
        Stepper(value: $connections, in: 0...128) {
            if connections == 0 {
                Text("Connections: Server default")
            } else {
                Text("Connections: \(connections)")
            }
        }
    }
}
