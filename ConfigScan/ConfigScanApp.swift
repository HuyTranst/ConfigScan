import SwiftUI

@main
struct ConfigScanApp: App {
    init() {
        KeyboardDismissManager.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .preferredColorScheme(.light)
        }
    }
}
