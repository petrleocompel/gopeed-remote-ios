import SwiftUI

/// Entry point for the Gopeed Remote iOS and iPadOS application.
@main
public struct GopeedRemoteApp: App {
    @State private var session = AppSession()

    public init() {}

    public var body: some Scene {
        WindowGroup {
            RootView(session: session)
        }
    }
}
