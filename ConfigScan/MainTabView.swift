import SwiftUI
import ConfigToolModule
import ImouScanModule

enum MainTab: Int, CaseIterable {
    case configTool = 0
    case imouScan = 1
    case test1 = 2
    case test2 = 3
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

            TestPlaceholderView(
                title: "Test1",
                subtitle: "Khu vực thử nghiệm tính năng mới (sẽ phát triển sau).",
                iconName: "hammer.fill",
                accentColor: .orange
            )
            .tabItem {
                Label("Test1", systemImage: "hammer.fill")
            }
            .tag(MainTab.test1)

            TestPlaceholderView(
                title: "Test2",
                subtitle: "Khu vực thử nghiệm tính năng mới (sẽ phát triển sau).",
                iconName: "slider.horizontal.3",
                accentColor: .purple
            )
            .tabItem {
                Label("Test2", systemImage: "slider.horizontal.3")
            }
            .tag(MainTab.test2)

            SettingsView()
                .tabItem {
                    Label("Cài Đặt", systemImage: "gearshape.fill")
                }
                .tag(MainTab.settings)
        }
        .tint(Color(red: 41/255, green: 91/255, blue: 255/255))
        .scrollDismissesKeyboard(.interactively)
    }
}
