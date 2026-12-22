import SwiftUI

struct SavedServersCard: View {
    let profiles: [ServerProfile]
    let activeProfileID: UUID?
    let isConnecting: Bool
    let onConnect: (ServerProfile) -> Void
    let onEdit: (ServerProfile) -> Void
    let onDelete: (ServerProfile) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Saved Servers")
                .font(.headline)
                .padding(.horizontal, 4)

            List {
                ForEach(profiles) { profile in
                    savedServerRow(profile)
                        .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                        .listRowBackground(Color(.secondarySystemGroupedBackground))
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button("Delete", role: .destructive) {
                                onDelete(profile)
                            }
                        }
                }
            }
            .listStyle(.plain)
            .scrollDisabled(true)
            .frame(minHeight: CGFloat(profiles.count) * 76)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func savedServerRow(_ profile: ServerProfile) -> some View {
        HStack(spacing: 12) {
            Button {
                onConnect(profile)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(profile.name)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                        if activeProfileID == profile.id {
                            Text("Active")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.15), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    Text(profile.displayHost)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let version = profile.lastKnownVersion, !version.isEmpty {
                        Text("Gopeed v\(version)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isConnecting)

            Button {
                onEdit(profile)
            } label: {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Edit \(profile.name)")

            Button(role: .destructive) {
                onDelete(profile)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete \(profile.name)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
    }
}
