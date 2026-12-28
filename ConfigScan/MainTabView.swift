import SwiftUI
import ConfigToolModule
import ImouScanModule

final class DDNSLaunchBridge: ObservableObject {
    static let shared = DDNSLaunchBridge()

    @Published var pendingIP: String?
    @Published var pendingPort: Int?
    @Published var pendingUsername: String?
    @Published var pendingPassword: String?
    @Published var triggerToken: UUID?

    private init() {}

    func apply(userInfo: [AnyHashable: Any]) {
        if let ip = userInfo["ip"] as? String, !ip.isEmpty {
            pendingIP = ip
        }
        if let port = userInfo["port"] as? Int, port > 0 {
            pendingPort = port
        }
        if let user = userInfo["username"] as? String, !user.isEmpty {
            pendingUsername = user
        }
        if let pass = userInfo["password"] as? String, !pass.isEmpty {
            pendingPassword = pass
        }
        triggerToken = UUID()
    }
}

enum MainTab: Int, CaseIterable {
    case configTool = 0
    case imouScan = 1
    case setDDNS = 2
    case invoice = 3
    case settings = 4
}

struct MainTabView: View {
    @State private var selectedTab: MainTab = .configTool

    init() {
        // Đảm bảo TabBar luôn có nền rõ ràng, dễ nhìn trên mọi màn hình iOS
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor.systemBackground
        UITabBar.appearance().standardAppearance = appearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ConfigToolEntryView()
                .tabItem {
                    Label("ConfigTool", systemImage: "wrench.and.screwdriver.fill")
                }
                .tag(MainTab.configTool)

            ImouScanEntryView()
                .tabItem {
                    Label("Imou Scan", systemImage: "dot.radiowaves.left.and.right")
                }
                .tag(MainTab.imouScan)

            DDNSTestView()
                .tabItem {
                    Label("Set DDNS", systemImage: "globe")
                }
                .tag(MainTab.setDDNS)

            InvoiceTabView()
                .tabItem {
                    Label("Hóa Đơn", systemImage: "doc.text.fill")
                }
                .tag(MainTab.invoice)

            SettingsView()
                .tabItem {
                    Label("Cài Đặt", systemImage: "gearshape.fill")
                }
                .tag(MainTab.settings)
        }
        .tint(Color(red: 41/255, green: 91/255, blue: 255/255))
        .scrollDismissesKeyboard(.interactively)
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ConfigScan.OpenDDNSWithDevice"))) { note in
            if let info = note.userInfo {
                DDNSLaunchBridge.shared.apply(userInfo: info)
            }
            selectedTab = .setDDNS
        }
    }
}
