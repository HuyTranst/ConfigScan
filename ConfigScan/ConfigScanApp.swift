import SwiftUI

@main
struct ConfigScanApp: App {
    @StateObject private var authStore = BaoHanhAuthStore.shared

    var body: some Scene {
        WindowGroup {
            Group {
                if authStore.isAuthenticatedValid {
                    MainTabView()
                } else {
                    LoginGateView(authStore: authStore)
                }
            }
            .preferredColorScheme(.light)
        }
    }
}
