import SwiftUI
import CoreLocation

private enum InstallSubMode: String, CaseIterable, Identifiable {
    case search = "Tìm kiếm"
    case form = "Tạo mới / Sửa"
    var id: String { rawValue }
}

private enum WarrantyFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case valid = "Còn BH"
    case expired = "Hết BH"
    var id: String { rawValue }
}

private final class LocationCheckInManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var completion: ((Result<(lat: String, lng: String), Error>) -> Void)?

    @Published var isLocating: Bool = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestCheckIn(completion: @escaping (Result<(lat: String, lng: String), Error>) -> Void) {
        self.completion = completion
        isLocating = true
        let status = manager.authorizationStatus
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            isLocating = false
            completion(.failure(NSError(domain: "GPS", code: -1, userInfo: [NSLocalizedDescriptionKey: "Bạn chưa cấp quyền Vị trí cho ConfigScan trong Cài Đặt iPhone."])))
        default:
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard isLocating else { return }
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            isLocating = false
            completion?(.failure(NSError(domain: "GPS", code: -1, userInfo: [NSLocalizedDescriptionKey: "Quyền vị trí bị từ chối."])))
            completion = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        isLocating = false
        guard let loc = locations.last else { return }
        let latStr = String(format: "%.6f", loc.coordinate.latitude)
        let lngStr = String(format: "%.6f", loc.coordinate.longitude)
        completion?(.success((latStr, lngStr)))
        completion = nil
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isLocating = false
        completion?(.failure(error))
        completion = nil
    }
}

private struct DriveImageLightboxRequest: Identifiable {
    let id = UUID()
    let title: String
    let imageUrls: [String]
    let startIndex: Int
}

struct InstallationSearchTabView: View {
    @ObservedObject var authStore: BaoHanhAuthStore
    let onCreateInvoiceFromInstall: (InstallationRecord) -> Void

    @StateObject private var gpsManager = LocationCheckInManager()

    @State private var subMode: InstallSubMode = .search
    @State private var searchQuery: String = ""
    @State private var warrantyFilter: WarrantyFilter = .all
    @State private var records: [InstallationRecord] = []
    @State private var isLoadingList: Bool = false
    @State private var listError: String?

    @State private var detailRecord: InstallationRecord?
    @State private var lightboxRequest: DriveImageLightboxRequest?

    // Form Tạo / Sửa lắp đặt
    @State private var editingId: String = ""
    @State private var soSN: String = ""
    @State private var tenKhachHang: String = ""
    @State private var diaChi: String = ""
    @State private var soDienThoai: String = ""
    @State private var congViec: String = ""
    @State private var ngayLapDat: Date = Date()
    @State private var passwordCam: String = ""
    @State private var showPassCam: Bool = false
    @State private var warrantyMonths: Int = 24
    @State private var latText: String = ""
    @State private var lngText: String = ""
    @State private var googleMapLink: String = ""
    @State private var isSaving: Bool = false
    @State private var formBanner: String?
    @State private var formError: String?

    private var filteredRecords: [InstallationRecord] {
        records.filter { rec in
            switch warrantyFilter {
            case .all: return true
            case .valid: return rec.warrantyExpiryInfo.isValid
            case .expired: return !rec.warrantyExpiryInfo.isValid
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Chế độ", selection: $subMode) {
                ForEach(InstallSubMode.allCases) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white)

            if subMode == .search {
                searchListBody
            } else {
                installFormBody
            }
        }
        .onAppear {
            if passwordCam.isEmpty,
               let saved = UserDefaults.standard.string(forKey: "ConfigScan.DefaultPassword") {
                passwordCam = saved
            }
            if records.isEmpty {
                loadLatest()
            }
        }
        .sheet(item: $detailRecord) { rec in
            InstallationDetailSheet(
                record: rec,
                isAdmin: authStore.currentUser?.isAdmin == true,
                onEdit: {
                    detailRecord = nil
                    startEditing(rec)
                },
                onCreateInvoice: {
                    detailRecord = nil
                    onCreateInvoiceFromInstall(rec)
                },
                onOpenImage: { idx in
                    lightboxRequest = DriveImageLightboxRequest(
                        title: rec.tenKhachHang.isEmpty ? rec.soSN : rec.tenKhachHang,
                        imageUrls: rec.imageLinks,
                        startIndex: idx
                    )
                }
            )
        }
        .fullScreenCover(item: $lightboxRequest) { req in
            DriveImageLightboxSheet(request: req)
        }
    }

    // MARK: - Tìm kiếm & Danh sách lắp đặt

    private var searchListBody: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("Tìm Tên, SĐT, Số SN, Địa chỉ...", text: $searchQuery)
                            .autocorrectionDisabled()
                            .onSubmit { runSearch() }
                        if !searchQuery.isEmpty {
                            Button { searchQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)

                    Button {
                        runSearch()
                    } label: {
                        Text("Tìm")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color(red: 41/255, green: 91/255, blue: 255/255))
                            .cornerRadius(10)
                    }
                }

                HStack(spacing: 8) {
                    Picker("Lọc", selection: $warrantyFilter) {
                        ForEach(WarrantyFilter.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)

                    Button {
                        resetForm()
                        formBanner = nil
                        formError = nil
                        subMode = .form
                    } label: {
                        Label("Tạo mới", systemImage: "plus.circle.fill")
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(red: 19/255, green: 198/255, blue: 154/255))
                            .cornerRadius(8)
                    }

                    Button {
                        loadLatest()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.bold())
                            .padding(8)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                }
            }
            .padding(12)
            .background(Color.white)

            if isLoadingList {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView("Đang tải dữ liệu từ Google Sheet...")
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else if let listError {
                VStack(spacing: 10) {
                    Spacer()
                    Text(listError)
                        .font(.subheadline)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                    Button("Thử lại") { loadLatest() }
                        .buttonStyle(.borderedProminent)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else if filteredRecords.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Image(systemName: "tray")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)
                    Text("Không có dữ liệu lắp đặt")
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List(filteredRecords) { rec in
                    let bh = rec.warrantyExpiryInfo
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            detailRecord = rec
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(rec.tenKhachHang.isEmpty ? "Khách lẻ" : rec.tenKhachHang)
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    Text(bh.label)
                                        .font(.caption2.bold())
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(bh.isValid ? Color.green : Color.red)
                                        .cornerRadius(6)
                                }

                                HStack {
                                    Text("SN: \(rec.soSN)")
                                        .font(.caption.bold())
                                        .foregroundColor(.blue)
                                    Spacer()
                                    if !rec.soDienThoai.isEmpty {
                                        Text("SĐT: \(rec.soDienThoai)")
                                            .font(.caption.bold())
                                            .foregroundColor(.primary)
                                    }
                                }

                                if !rec.diaChi.isEmpty {
                                    Text("Đ/c: \(rec.diaChi)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                if !rec.congViec.isEmpty {
                                    Text("Công việc: \(rec.congViec)")
                                        .font(.caption)
                                        .foregroundColor(.primary)
                                }

                                HStack(spacing: 8) {
                                    Text("Lắp: \(rec.ngayLapDat)")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                    if !rec.nguoiNhap.isEmpty {
                                        Text("• NV: \(rec.nguoiNhap)")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Text("Chạm xem chi tiết →")
                                        .font(.caption2.bold())
                                        .foregroundColor(.blue)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button {
                                    onCreateInvoiceFromInstall(rec)
                                } label: {
                                    Label("Lập hóa đơn", systemImage: "doc.badge.plus")
                                        .font(.caption.bold())
                                }
                                .buttonStyle(.borderedProminent)

                                if !rec.googleMapLink.isEmpty, let url = URL(string: rec.googleMapLink) {
                                    Link(destination: url) {
                                        Label("Bản đồ", systemImage: "map.fill")
                                            .font(.caption.bold())
                                    }
                                    .buttonStyle(.bordered)
                                }

                                if authStore.currentUser?.isAdmin == true {
                                    Button {
                                        startEditing(rec)
                                    } label: {
                                        Label("Sửa", systemImage: "pencil")
                                            .font(.caption.bold())
                                    }
                                    .buttonStyle(.bordered)
                                }

                                ForEach(Array(rec.imageLinks.enumerated()), id: \.offset) { idx, _ in
                                    Button {
                                        lightboxRequest = DriveImageLightboxRequest(
                                            title: rec.tenKhachHang.isEmpty ? rec.soSN : rec.tenKhachHang,
                                            imageUrls: rec.imageLinks,
                                            startIndex: idx
                                        )
                                    } label: {
                                        Label("Ảnh \(idx + 1)", systemImage: "photo")
                                            .font(.caption.bold())
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    // MARK: - Form Tạo Mới / Sửa Lắp Đặt

    private var installFormBody: some View {
        Form {
            Section(editingId.isEmpty ? "Tạo mới khách hàng lắp đặt" : "Đang sửa bản ghi (Admin)") {
                TextField("Số SN thiết bị *", text: $soSN)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                TextField("Tên khách hàng *", text: $tenKhachHang)
                TextField("Địa chỉ *", text: $diaChi)
                TextField("Số điện thoại *", text: $soDienThoai)
                    .keyboardType(.phonePad)
                TextField("Nội dung công việc / Ghi chú", text: $congViec)
                DatePicker("Ngày lắp đặt *", selection: $ngayLapDat, displayedComponents: .date)
            }

            Section("Bảo hành, Mật khẩu & Vị trí GPS") {
                Picker("Thời hạn bảo hành", selection: $warrantyMonths) {
                    Text("6 tháng").tag(6)
                    Text("12 tháng").tag(12)
                    Text("18 tháng").tag(18)
                    Text("24 tháng").tag(24)
                }
                .pickerStyle(.segmented)

                HStack {
                    if showPassCam {
                        TextField("Mật khẩu Camera", text: $passwordCam)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("Mật khẩu Camera", text: $passwordCam)
                    }
                    Button {
                        showPassCam.toggle()
                    } label: {
                        Image(systemName: showPassCam ? "eye.slash.fill" : "eye.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("Link Google Maps", text: $googleMapLink)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                        Button {
                            triggerGpsCheckIn()
                        } label: {
                            HStack(spacing: 4) {
                                if gpsManager.isLocating {
                                    ProgressView().scaleEffect(0.75)
                                } else {
                                    Image(systemName: "location.fill")
                                }
                                Text(gpsManager.isLocating ? "Đang lấy..." : "Check-in")
                                    .font(.caption.bold())
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(red: 41/255, green: 91/255, blue: 255/255))
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                        .disabled(gpsManager.isLocating)
                    }
                    if !latText.isEmpty && !lngText.isEmpty {
                        Text("Tọa độ GPS: \(latText), \(lngText)")
                            .font(.caption2)
                            .foregroundColor(.green)
                    }
                }
            }

            if let formBanner {
                Section {
                    Text(formBanner).font(.subheadline).foregroundColor(.green)
                }
            }
            if let formError {
                Section {
                    Text(formError).font(.subheadline).foregroundColor(.red)
                }
            }

            Section {
                Button {
                    submitInstall()
                } label: {
                    HStack {
                        Spacer()
                        if isSaving { ProgressView() }
                        Text(isSaving ? "Đang lưu lên Google Sheet..." : (editingId.isEmpty ? "Lưu mới lắp đặt" : "Cập nhật thông tin"))
                            .font(.headline)
                        Spacer()
                    }
                }
                .disabled(isSaving)

                if !editingId.isEmpty {
                    Button("Hủy sửa (Chuyển sang Tạo mới)", role: .destructive) {
                        resetForm()
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func triggerGpsCheckIn() {
        formError = nil
        gpsManager.requestCheckIn { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let coords):
                    latText = coords.lat
                    lngText = coords.lng
                    googleMapLink = "https://maps.google.com/?q=\(coords.lat),\(coords.lng)"
                    formBanner = "Đã Check-in vị trí GPS thành công!"
                case .failure(let err):
                    formError = "Lỗi Check-in GPS: \(err.localizedDescription)"
                }
            }
        }
    }

    private func loadLatest() {
        isLoadingList = true
        listError = nil
        Task {
            do {
                let rows = try await BaoHanhApiService.shared.getLatestInstallations(limit: 25)
                await MainActor.run {
                    records = rows
                    isLoadingList = false
                }
            } catch {
                await MainActor.run {
                    listError = error.localizedDescription
                    isLoadingList = false
                }
            }
        }
    }

    private func runSearch() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            loadLatest()
            return
        }
        isLoadingList = true
        listError = nil
        Task {
            do {
                let rows = try await BaoHanhApiService.shared.searchInstallations(query: q)
                await MainActor.run {
                    records = rows
                    isLoadingList = false
                }
            } catch {
                await MainActor.run {
                    listError = error.localizedDescription
                    isLoadingList = false
                }
            }
        }
    }

    private func startEditing(_ rec: InstallationRecord) {
        editingId = rec.id
        soSN = rec.soSN
        tenKhachHang = rec.tenKhachHang
        diaChi = rec.diaChi
        soDienThoai = rec.soDienThoai
        congViec = rec.congViec
        passwordCam = rec.passwordCam
        warrantyMonths = rec.thoiHanBaoHanh
        latText = rec.lat
        lngText = rec.lng
        googleMapLink = rec.googleMapLink
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        if let d = f.date(from: rec.ngayLapDat) {
            ngayLapDat = d
        }
        formBanner = nil
        formError = nil
        subMode = .form
    }

    private func resetForm() {
        editingId = ""
        soSN = ""
        tenKhachHang = ""
        diaChi = ""
        soDienThoai = ""
        congViec = ""
        ngayLapDat = Date()
        warrantyMonths = 24
        latText = ""
        lngText = ""
        googleMapLink = ""
    }

    private func submitInstall() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isSaving = true
        formBanner = nil
        formError = nil
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let dateStr = f.string(from: ngayLapDat)
        let nv = authStore.currentUser?.tenNhanVien ?? authStore.currentUser?.username ?? "Nhân viên"
        let role = authStore.currentUser?.role ?? "user"
        let isUpd = !editingId.isEmpty

        Task {
            do {
                let msg = try await BaoHanhApiService.shared.saveOrUpdateInstallation(
                    isUpdate: isUpd,
                    id: editingId,
                    userRole: role,
                    soSN: soSN,
                    tenKhachHang: tenKhachHang,
                    diaChi: diaChi,
                    soDienThoai: soDienThoai,
                    congViec: congViec,
                    ngayLapDat: dateStr,
                    passwordCam: passwordCam,
                    thoiHanBaoHanh: warrantyMonths,
                    lat: latText,
                    lng: lngText,
                    googleMapLink: googleMapLink,
                    nguoiNhap: nv
                )
                await MainActor.run {
                    formBanner = msg
                    isSaving = false
                    resetForm()
                    loadLatest()
                }
            } catch {
                await MainActor.run {
                    formError = error.localizedDescription
                    isSaving = false
                }
            }
        }
    }
}

// MARK: - Xem Chi Tiết Lắp Đặt + Tải Ảnh Trực Tiếp Từ Google Drive

private struct InstallationDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let record: InstallationRecord
    let isAdmin: Bool
    let onEdit: () -> Void
    let onCreateInvoice: () -> Void
    let onOpenImage: (Int) -> Void

    @State private var showCamPass: Bool = false
    @State private var copiedBanner: String?
    @State private var innerLightboxRequest: DriveImageLightboxRequest?

    var body: some View {
        NavigationStack {
            List {
                Section("Thông tin khách hàng") {
                    row("Tên khách hàng", record.tenKhachHang.isEmpty ? "Khách lẻ" : record.tenKhachHang)
                    row("Số điện thoại", record.soDienThoai)
                    row("Địa chỉ", record.diaChi)
                    row("Công việc", record.congViec)
                }

                Section("Thiết bị & Bảo hành") {
                    row("Số Serial (SN)", record.soSN)
                    row("Ngày lắp đặt", record.ngayLapDat)
                    let bh = record.warrantyExpiryInfo
                    HStack {
                        Text("Bảo hành").foregroundColor(.secondary)
                        Spacer()
                        Text(bh.label)
                            .font(.caption.bold())
                            .foregroundColor(bh.isValid ? .green : .red)
                    }
                    if !record.passwordCam.isEmpty {
                        HStack {
                            Text("Password Cam").foregroundColor(.secondary)
                            Spacer()
                            Text(showCamPass ? record.passwordCam : String(repeating: "•", count: record.passwordCam.count))
                                .font(.system(.body, design: .monospaced))
                            Button { showCamPass.toggle() } label: {
                                Image(systemName: showCamPass ? "eye.slash.fill" : "eye.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                            Button {
                                UIPasteboard.general.string = record.passwordCam
                                copiedBanner = "Đã sao chép Password Cam"
                            } label: {
                                Image(systemName: "doc.on.doc").foregroundColor(.blue)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if !record.nguoiNhap.isEmpty {
                        row("Nhân viên nhập", record.nguoiNhap)
                    }
                }

                if !record.googleMapLink.isEmpty || (!record.lat.isEmpty && !record.lng.isEmpty) {
                    Section("Vị trí GPS / Bản đồ") {
                        if !record.lat.isEmpty && !record.lng.isEmpty {
                            row("Tọa độ", "\(record.lat), \(record.lng)")
                        }
                        if let url = URL(string: record.googleMapLink) {
                            Link(destination: url) {
                                Label("Mở chỉ đường Google Maps", systemImage: "map.fill")
                                    .font(.subheadline.bold())
                            }
                        }
                    }
                }

                if !record.imageLinks.isEmpty {
                    Section("Hình ảnh lắp đặt (\(record.imageLinks.count))") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(Array(record.imageLinks.enumerated()), id: \.offset) { idx, link in
                                    Button {
                                        innerLightboxRequest = DriveImageLightboxRequest(
                                            title: record.tenKhachHang.isEmpty ? record.soSN : record.tenKhachHang,
                                            imageUrls: record.imageLinks,
                                            startIndex: idx
                                        )
                                    } label: {
                                        DriveAsyncThumbnail(urlString: link, index: idx + 1)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                if let copiedBanner {
                    Section {
                        Text(copiedBanner).font(.caption.bold()).foregroundColor(.green)
                    }
                }

                Section {
                    Button {
                        onCreateInvoice()
                    } label: {
                        Label("Lập hóa đơn cho khách này", systemImage: "doc.badge.plus")
                            .font(.subheadline.bold())
                    }
                    if isAdmin {
                        Button {
                            onEdit()
                        } label: {
                            Label("Chỉnh sửa thông tin (Admin)", systemImage: "pencil")
                                .font(.subheadline.bold())
                        }
                    }
                }
            }
            .navigationTitle("Chi tiết lắp đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .fullScreenCover(item: $innerLightboxRequest) { req in
                DriveImageLightboxSheet(request: req)
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundColor(.secondary)
            Spacer()
            Text(value.isEmpty ? "—" : value)
                .fontWeight(.medium)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
            if !value.isEmpty {
                Button {
                    UIPasteboard.general.string = value
                    copiedBanner = "Đã sao chép \(title)"
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.subheadline)
    }
}

private struct DriveAsyncThumbnail: View {
    let urlString: String
    let index: Int
    @State private var image: UIImage?
    @State private var isLoading: Bool = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(.systemGray6))
                .frame(width: 110, height: 110)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 110, height: 110)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if isLoading {
                VStack(spacing: 4) {
                    ProgressView()
                    Text("Ảnh \(index)").font(.caption2).foregroundColor(.secondary)
                }
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "photo").foregroundColor(.secondary)
                    Text("Chạm tải Ảnh \(index)").font(.caption2).foregroundColor(.secondary)
                }
            }
        }
        .task(id: urlString) {
            isLoading = true
            image = await BaoHanhApiService.shared.fetchDriveImage(from: urlString)
            isLoading = false
        }
    }
}

private struct ZoomableFullImageView: View {
    let image: UIImage
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    var body: some View {
        ScrollView([.horizontal, .vertical], showsIndicators: false) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(
                    width: UIScreen.main.bounds.width * scale,
                    height: UIScreen.main.bounds.height * 0.78 * scale
                )
        }
        .gesture(
            MagnificationGesture()
                .onChanged { val in
                    let delta = val / lastScale
                    lastScale = val
                    scale = min(max(1.0, scale * delta), 5.0)
                }
                .onEnded { _ in
                    lastScale = 1.0
                }
        )
        .onTapGesture(count: 2) {
            withAnimation(.easeInOut(duration: 0.2)) {
                scale = (scale > 1.2) ? 1.0 : 2.5
            }
        }
    }
}

private struct DriveImageLightboxSheet: View {
    @Environment(\.dismiss) private var dismiss
    let request: DriveImageLightboxRequest
    @State private var currentIndex: Int = 0
    @State private var loadedImages: [Int: UIImage] = [:]
    @State private var failedIndices: Set<Int> = []

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if request.imageUrls.isEmpty {
                    Text("Không có hình ảnh").foregroundColor(.white)
                } else {
                    TabView(selection: $currentIndex) {
                        ForEach(Array(request.imageUrls.enumerated()), id: \.offset) { idx, urlStr in
                            ZStack {
                                if let img = loadedImages[idx] {
                                    VStack(spacing: 6) {
                                        ZoomableFullImageView(image: img)
                                        Text("\(Int(img.size.width * img.scale)) × \(Int(img.size.height * img.scale)) px • Chạm đúp hoặc dùng 2 ngón để phóng to")
                                            .font(.caption2)
                                            .foregroundColor(.white.opacity(0.75))
                                            .padding(.bottom, 6)
                                    }
                                } else if failedIndices.contains(idx) {
                                    VStack(spacing: 12) {
                                        Image(systemName: "exclamationmark.triangle")
                                            .font(.largeTitle)
                                            .foregroundColor(.orange)
                                        Text("Không tải được ảnh \(idx + 1) từ Google Drive")
                                            .foregroundColor(.white)
                                        Button("Tải lại") {
                                            failedIndices.remove(idx)
                                            Task { await load(idx: idx, urlStr: urlStr) }
                                        }
                                        .buttonStyle(.borderedProminent)
                                    }
                                } else {
                                    VStack(spacing: 14) {
                                        ProgressView()
                                            .scaleEffect(1.4)
                                            .tint(.white)
                                        Text("Đang tải ảnh kích thước thật (\(idx + 1)/\(request.imageUrls.count))...")
                                            .font(.subheadline.bold())
                                            .foregroundColor(.white)
                                        Text("Vui lòng đợi trong giây lát")
                                            .font(.caption)
                                            .foregroundColor(.white.opacity(0.7))
                                    }
                                    .padding(24)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.12)))
                                }
                            }
                            .tag(idx)
                            .task(id: urlStr) {
                                if loadedImages[idx] == nil {
                                    await load(idx: idx, urlStr: urlStr)
                                }
                            }
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .automatic))
                }
            }
            .navigationTitle("\(request.title) (\(currentIndex + 1)/\(max(1, request.imageUrls.count)))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Đóng") { dismiss() }
                        .font(.headline)
                        .foregroundColor(.white)
                }
            }
            .onAppear {
                currentIndex = min(max(0, request.startIndex), max(0, request.imageUrls.count - 1))
            }
        }
    }

    private func load(idx: Int, urlStr: String) async {
        if let img = await BaoHanhApiService.shared.fetchDriveImage(from: urlStr, fullResolution: true) {
            await MainActor.run { loadedImages[idx] = img }
        } else {
            await MainActor.run { failedIndices.insert(idx) }
        }
    }
}
