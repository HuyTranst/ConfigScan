import SwiftUI

/// Điểm vào công khai cho module ConfigTool (DoLynk-Care ConfigTool).
/// Giữ nguyên toàn bộ mã nguồn gốc bên trong module, không chỉnh sửa logic.
public struct ConfigToolEntryView: View {
    @StateObject private var store = ConfigToolStore()

    public init() {}

    public var body: some View {
        ConfigToolHomeView()
            .environmentObject(store)
    }
}
