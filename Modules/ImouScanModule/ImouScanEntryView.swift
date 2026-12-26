import SwiftUI

/// Điểm vào công khai cho module Imou Scan (Imou Installer).
/// Giữ nguyên toàn bộ mã nguồn gốc bên trong module, không chỉnh sửa logic.
public struct ImouScanEntryView: View {
    public init() {}

    public var body: some View {
        ConfigToolHomeView()
            .navigationViewStyle(.stack)
    }
}
