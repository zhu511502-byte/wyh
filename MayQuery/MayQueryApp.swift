import Foundation
import SwiftUI

@main
struct MayQueryApp: App {
    @StateObject private var settings = AppSettings.shared
    @StateObject private var tokenStore = TokenStore.shared
    @StateObject private var adminSession = AdminSession.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(tokenStore)
                .environmentObject(adminSession)
                .tint(.indigo)
                .preferredColorScheme(settings.appearance.colorScheme)
        }
    }
}
