import SwiftUI

enum QuickToolDestination: Identifiable {
    case activate
    case modifyIP
    case modifyPassword
    case timeSync
    case encode
    case osd
    case nightVision
    case ipScan
    case ping
    case speedTest
    case restore
    case manualAdd
    case presetPasswords
    case warrantyCheck(String)

    var id: String {
        switch self {
        case .warrantyCheck(let sn): return "warranty_\(sn)"
        case .activate: return "activate"
        case .modifyIP: return "modifyIP"
        case .modifyPassword: return "modifyPassword"
        case .timeSync: return "timeSync"
        case .encode: return "encode"
        case .osd: return "osd"
        case .nightVision: return "nightVision"
        case .ipScan: return "ipScan"
        case .ping: return "ping"
        case .speedTest: return "speedTest"
        case .restore: return "restore"
        case .manualAdd: return "manualAdd"
        case .presetPasswords: return "presetPasswords"
        }
    }
}

struct ConfigToolHomeView: View {
    @EnvironmentObject var store: ConfigToolStore

    @State private var isQuickLinksExpanded: Bool = true
    @State private var activeSheet: QuickToolDestination?
    @State private var selectedDeviceForDetail: DiscoveredDevice?
    @State private var showBatchSheet: QuickToolDestination?

    private let quickLinks: [(title: String, icon: String, color: Color, dest: QuickToolDestination)] = [
        ("Kích hoạt", "checkmark.shield.fill", Color(hex: 0x295BFF), .activate),
        ("Sửa IP", "network", Color(hex: 0x0EA5E9), .modifyIP),
        ("Đổi mật khẩu", "key.fill", Color(hex: 0xF59E0B), .modifyPassword),
        ("Đồng bộ giờ", "clock.arrow.2.circlepath", Color(hex: 0x10B981), .timeSync),
        ("Mã hóa Video", "film.stack.fill", Color(hex: 0x6366F1), .encode),
        ("Cấu hình OSD", "textformat.abc", Color(hex: 0x8B5CF6), .osd),
        ("Ban đêm", "moon.stars.fill", Color(hex: 0x1E293B), .nightVision),
        ("Quét dải IP", "dot.radiowaves.left.and.right", Color(hex: 0x2590FF), .ipScan),
        ("Ping mạng", "waveform.path.ecg", Color(hex: 0x14B8A6), .ping),
        ("Đo tốc độ", "speedometer", Color(hex: 0xEC4899), .speedTest),
        ("Khôi phục gốc", "arrow.counterclockwise.circle.fill", Color(hex: 0xEF4444), .restore),
        ("Thêm thủ công", "plus.circle.fill", Color(hex: 0x64748B), .manualAdd)
    ]

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                DoLynkTheme.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    headerBar
                    if store.isScanning {
                        ProgressView(value: store.scanProgress)
                            .tint(DoLynkTheme.primaryBlue)
                            .scaleEffect(y: 0.7)
                    }

                    ScrollView {
                        VStack(spacing: 12) {
                            networkBanner
                            quickLinkSection
                            searchAndFilterSection
                            deviceListSection
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 10)
                        .padding(.bottom, store.isBatchMode ? 90 : 24)
                    }
                    .refreshable {
                        store.startScan()
                    }
                }

                if store.isBatchMode {
                    batchBottomBar
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(
                isPresented: Binding(
                    get: { selectedDeviceForDetail != nil },
                    set: { if !$0 { selectedDeviceForDetail = nil } }
                )
            ) {
                if let device = selectedDeviceForDetail {
                    DeviceDetailView(device: device)
                }
            }
            .sheet(item: $activeSheet) { dest in
                sheetView(for: dest, devices: store.devices)
            }
            .sheet(item: $showBatchSheet) { dest in
                sheetView(for: dest, devices: store.selectedDevices)
            }
        }
        .onAppear {
            if store.devices.isEmpty && !store.isScanning {
                store.startScan()
            }
        }
    }

    // MARK: - Header Bar (Phong cách DoLynk-Care ConfigTool)

    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ConfigTool")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(DoLynkTheme.textPrimary)
                Text("Công cụ cấu hình thiết bị LAN")
                    .font(.system(size: 12))
                    .foregroundColor(DoLynkTheme.textSecondary)
            }

            Spacer()

            Button {
                activeSheet = .presetPasswords
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Mật khẩu")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(DoLynkTheme.primaryBlue)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(DoLynkTheme.primaryBlue.opacity(0.1))
                .cornerRadius(16)
            }

            Button {
                if store.isScanning {
                    store.stopScan()
                } else {
                    store.clearAndRescan()
                }
            } label: {
                Image(systemName: store.isScanning ? "stop.circle.fill" : "arrow.clockwise.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(store.isScanning ? DoLynkTheme.dangerRed : DoLynkTheme.primaryBlue)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.white)
    }

    // MARK: - Network Info Banner

    private var networkBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: store.networkInfo.isWiFi ? "wifi" : "wifi.exclamationmark")
                .foregroundColor(store.networkInfo.isWiFi ? DoLynkTheme.primaryBlue : DoLynkTheme.warningOrange)
                .font(.system(size: 16, weight: .semibold))

            VStack(alignment: .leading, spacing: 2) {
                Text("Wi-Fi (\(store.networkInfo.interfaceName)): \(store.networkInfo.ipAddress)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(DoLynkTheme.textPrimary)
                Text(store.scanStatusText)
                    .font(.system(size: 11))
                    .foregroundColor(DoLynkTheme.textSecondary)
            }

            Spacer()

            if store.conflictCount > 0 {
                Text("\(store.conflictCount) xung đột IP")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(DoLynkTheme.dangerRed)
                    .cornerRadius(10)
            }
        }
        .padding(12)
        .doLynkCard()
    }

    // MARK: - Quick Link Grid (Lối tắt công cụ y chang DoLynk-Care)

    private var quickLinkSection: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Công cụ nhanh")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(DoLynkTheme.textPrimary)
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isQuickLinksExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(isQuickLinksExpanded ? "Thu gọn" : "Mở rộng")
                            .font(.system(size: 12, weight: .medium))
                        Image(systemName: isQuickLinksExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundColor(DoLynkTheme.textSecondary)
                }
            }

            if isQuickLinksExpanded {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 14) {
                    ForEach(quickLinks, id: \.title) { item in
                        Button {
                            activeSheet = item.dest
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(item.color.opacity(0.12))
                                        .frame(width: 44, height: 44)
                                    Image(systemName: item.icon)
                                        .font(.system(size: 19, weight: .semibold))
                                        .foregroundColor(item.color)
                                }
                                Text(item.title)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(DoLynkTheme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .doLynkCard()
    }

    // MARK: - Search, Filter & Batch Mode

    private var searchAndFilterSection: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(DoLynkTheme.textMuted)
                    TextField("Tìm IP, Serial, MAC, tên thiết bị...", text: $store.searchText)
                        .font(.system(size: 14))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if !store.searchText.isEmpty {
                        Button {
                            store.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(DoLynkTheme.textMuted)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white)
                .cornerRadius(10)

                Menu {
                    Picker("Sắp xếp", selection: $store.selectedSort) {
                        ForEach(DeviceSortType.allCases) { sort in
                            Text(sort.rawValue).tag(sort)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(DoLynkTheme.textPrimary)
                        .frame(width: 38, height: 38)
                        .background(Color.white)
                        .cornerRadius(10)
                }

                Button {
                    withAnimation {
                        store.isBatchMode.toggle()
                        if !store.isBatchMode {
                            store.selectedDeviceIDs.removeAll()
                        }
                    }
                } label: {
                    Text(store.isBatchMode ? "Xong" : "Chọn nhiều")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(store.isBatchMode ? .white : DoLynkTheme.primaryBlue)
                        .padding(.horizontal, 10)
                        .frame(height: 38)
                        .background(store.isBatchMode ? DoLynkTheme.primaryBlue : Color.white)
                        .cornerRadius(10)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DeviceFilterType.allCases) { filter in
                        let isSelected = store.selectedFilter == filter
                        Button {
                            store.selectedFilter = filter
                        } label: {
                            Text(filterTitle(filter))
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                .foregroundColor(isSelected ? .white : DoLynkTheme.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(isSelected ? DoLynkTheme.primaryBlue : Color.white)
                                .cornerRadius(16)
                        }
                    }
                }
            }
        }
    }

    private func filterTitle(_ filter: DeviceFilterType) -> String {
        switch filter {
        case .all: return "Tất cả (\(store.devices.count))"
        case .uninitialized: return "Chưa kích hoạt (\(store.uninitializedCount))"
        case .conflict: return "Xung đột IP (\(store.conflictCount))"
        default: return filter.rawValue
        }
    }

    // MARK: - Device List

    private var deviceListSection: some View {
        VStack(spacing: 10) {
            if store.filteredDevices.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: store.isScanning ? "antenna.radiowaves.left.and.right" : "video.slash")
                        .font(.system(size: 40))
                        .foregroundColor(DoLynkTheme.textMuted)
                    Text(store.isScanning ? "Đang tìm kiếm thiết bị trong mạng LAN..." : "Không tìm thấy thiết bị nào")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(DoLynkTheme.textPrimary)
                    Text("Hãy đảm bảo iPhone đang kết nối cùng mạng Wi-Fi với camera/đầu ghi Dahua hoặc Imou.")
                        .font(.system(size: 12))
                        .foregroundColor(DoLynkTheme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                    if !store.isScanning {
                        Button {
                            store.startScan()
                        } label: {
                            Text("Quét lại ngay")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                                .background(DoLynkTheme.primaryBlue)
                                .cornerRadius(20)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .doLynkCard()
            } else {
                ForEach(store.filteredDevices) { device in
                    DeviceRowCard(
                        device: device,
                        isBatchMode: store.isBatchMode,
                        isSelected: store.selectedDeviceIDs.contains(device.id)
                    ) {
                        if store.isBatchMode {
                            store.toggleSelection(device)
                        } else {
                            selectedDeviceForDetail = device
                        }
                    }
                }
            }
        }
    }

    // MARK: - Batch Bottom Bar

    private var batchBottomBar: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    store.toggleSelectAll()
                } label: {
                    let allSelected = !store.filteredDevices.isEmpty &&
                        Set(store.filteredDevices.map(\.id)).isSubset(of: store.selectedDeviceIDs)
                    HStack(spacing: 6) {
                        Image(systemName: allSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(DoLynkTheme.primaryBlue)
                        Text("Chọn tất cả (\(store.selectedDeviceIDs.count))")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DoLynkTheme.textPrimary)
                    }
                }
                Spacer()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        batchActionBtn("Kích hoạt", color: DoLynkTheme.primaryBlue) {
                            showBatchSheet = .activate
                        }
                        batchActionBtn("Sửa IP", color: Color(hex: 0x0EA5E9)) {
                            showBatchSheet = .modifyIP
                        }
                        batchActionBtn("Đổi MK", color: DoLynkTheme.warningOrange) {
                            showBatchSheet = .modifyPassword
                        }
                        batchActionBtn("Đồng bộ giờ", color: DoLynkTheme.successGreen) {
                            showBatchSheet = .timeSync
                        }
                        batchActionBtn("Khôi phục", color: DoLynkTheme.dangerRed) {
                            showBatchSheet = .restore
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(Color.white.shadow(color: .black.opacity(0.08), radius: 8, y: -2))
    }

    private func batchActionBtn(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(store.selectedDeviceIDs.isEmpty ? Color.gray.opacity(0.4) : color)
                .cornerRadius(8)
        }
        .disabled(store.selectedDeviceIDs.isEmpty)
    }

    // MARK: - Sheet Router

    @ViewBuilder
    private func sheetView(for dest: QuickToolDestination, devices: [DiscoveredDevice]) -> some View {
        switch dest {
        case .activate:
            BatchActivateView(targetDevices: devices)
        case .modifyIP:
            BatchModifyIPView(targetDevices: devices)
        case .modifyPassword:
            ModifyPasswordView(targetDevices: devices)
        case .timeSync:
            TimeSyncView(targetDevices: devices)
        case .encode:
            EncodeConfigView(targetDevices: devices)
        case .osd:
            OSDConfigView(targetDevices: devices)
        case .nightVision:
            NightVisionConfigView(targetDevices: devices)
        case .ipScan:
            IPSegmentScanView()
        case .ping:
            PingToolView(initialHost: devices.first?.ip ?? "\(store.networkInfo.subnetPrefix).1")
        case .speedTest:
            NetworkSpeedTestView(devices: devices)
        case .restore:
            FactoryResetView(targetDevices: devices)
        case .manualAdd:
            ManualAddDeviceView()
        case .presetPasswords:
            PresetPasswordsView()
        case .warrantyCheck(let sn):
            CTWarrantyCheckView(initialSN: sn)
        }
    }
}

struct DeviceRowCard: View {
    let device: DiscoveredDevice
    let isBatchMode: Bool
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                if isBatchMode {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundColor(isSelected ? DoLynkTheme.primaryBlue : DoLynkTheme.textMuted)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(device.brand == .imou ? DoLynkTheme.imouOrange.opacity(0.12) : DoLynkTheme.primaryBlue.opacity(0.10))
                        .frame(width: 48, height: 48)
                    Image(systemName: device.category.iconName)
                        .font(.system(size: 20))
                        .foregroundColor(device.brand == .imou ? DoLynkTheme.imouOrange : DoLynkTheme.primaryBlue)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(device.displayName)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(DoLynkTheme.textPrimary)
                            .lineLimit(1)

                        Text(device.brand.rawValue)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(device.brand == .imou ? DoLynkTheme.imouOrange : DoLynkTheme.primaryBlue)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background((device.brand == .imou ? DoLynkTheme.imouOrange : DoLynkTheme.primaryBlue).opacity(0.12))
                            .cornerRadius(4)
                    }

                    HStack(spacing: 8) {
                        Text(device.ip)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundColor(DoLynkTheme.primaryBlue)
                        Text("•")
                            .foregroundColor(DoLynkTheme.textMuted)
                        Text("SN: \(device.serialNo)")
                            .font(.system(size: 12))
                            .foregroundColor(DoLynkTheme.textSecondary)
                            .lineLimit(1)
                    }

                    HStack(spacing: 8) {
                        if !device.mac.isEmpty {
                            Text("MAC: \(device.mac)")
                                .font(.system(size: 11))
                                .foregroundColor(DoLynkTheme.textMuted)
                        }
                        Spacer()
                        statusBadge
                    }
                }

                if !isBatchMode {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(DoLynkTheme.textMuted)
                }
            }
            .padding(12)
            .doLynkCard()
        }
        .buttonStyle(.plain)
    }

    private var statusBadge: some View {
        let color: Color = device.isIpConflict
            ? DoLynkTheme.dangerRed
            : (device.isInitialized ? DoLynkTheme.successGreen : DoLynkTheme.warningOrange)
        return Text(device.statusText)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(color.opacity(0.12))
            .cornerRadius(6)
    }
}
