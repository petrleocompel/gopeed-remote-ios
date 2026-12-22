import SwiftUI

struct ConnectionBrandHeader: View {
    var usesWideLayout: Bool

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 76, height: 76)
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "server.rack")
                            .font(.system(size: 14, weight: .bold))
                            .padding(5)
                            .background(.ultraThinMaterial, in: Circle())
                            .offset(x: 6, y: 4)
                    }
            }
            Text("Gopeed Remote")
                .font(.largeTitle.weight(.bold))
            Text("Control your self-hosted Gopeed server")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, usesWideLayout ? 8 : 4)
    }
}
