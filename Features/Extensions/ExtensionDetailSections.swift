import SwiftUI

struct ExtensionDetailOverviewSection: View {
    let ext: GopeedExtension
    let isToggling: Bool
    let onToggle: (Bool) -> Void

    var body: some View {
        Section("Overview") {
            headerBlock
            Toggle(
                "Enabled",
                isOn: Binding(
                    get: { ext.isEnabled },
                    set: { onToggle($0) }
                )
            )
            .disabled(isToggling)

            LabeledContent("Identity") {
                Text(ext.identity)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            if let author = ext.author, !author.isEmpty {
                LabeledContent("Author", value: author)
            }

            LabeledContent("Version", value: ext.version)

            if let devPath = ext.devPath, !devPath.isEmpty {
                LabeledContent("Dev Path") {
                    Text(devPath)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }

            if let updatedDate = ext.updatedDate {
                LabeledContent("Updated", value: Formatters.formatDate(updatedDate))
            }
        }
    }

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(ext.title.isEmpty ? ext.name : ext.title)
                    .font(.title3.weight(.semibold))

                ExtensionBadge(
                    text: "v\(ext.version)",
                    foreground: .accentColor,
                    background: Color.accentColor.opacity(0.14)
                )

                if ext.devMode == true {
                    ExtensionBadge(
                        text: "DEV",
                        foreground: .orange,
                        background: Color.orange.opacity(0.16)
                    )
                }
            }

            if let description = ext.description?.trimmingCharacters(in: .whitespacesAndNewlines),
               !description.isEmpty {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ExtensionDetailLinksSection: View {
    let ext: GopeedExtension

    var body: some View {
        let homepageURL = ext.homepage.flatMap { URL(string: $0) }
        let repoURL = ext.repository?.url.trimmingCharacters(in: .whitespacesAndNewlines)
            .nilIfEmpty.flatMap { URL(string: $0) }
        let scripts = ext.scripts ?? []

        if homepageURL != nil || repoURL != nil || !scripts.isEmpty {
            Section("Links & Scripts") {
                if let homepageURL {
                    Link(destination: homepageURL) {
                        Label("Homepage", systemImage: "globe")
                    }
                }

                if let repoURL {
                    Link(destination: repoURL) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                            if let dir = ext.repository?.directory, !dir.isEmpty {
                                Text("Directory: \(dir)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                ForEach(Array(scripts.enumerated()), id: \.offset) { _, script in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            ExtensionBadge(
                                text: script.event,
                                foreground: .indigo,
                                background: Color.indigo.opacity(0.14)
                            )
                            Spacer()
                            Text(script.entry)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        if let urls = script.match?.urls, !urls.isEmpty {
                            Text("Matches: \(urls.joined(separator: ", "))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
