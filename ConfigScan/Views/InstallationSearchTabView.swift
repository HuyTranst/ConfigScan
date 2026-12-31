import SwiftUI

private enum InstallSubMode: String, CaseIterable, Identifiable {
    case search = "Tìm kiếm"
    case form = "Lưu lắp đặt"
    var id: String { rawValue }
}

private enum WarrantyFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case valid = "Còn BH"
    case expired = "Hết BH"
    var id: String { rawValue }
}

struct InstallationSearchTabView: View {
    @ObservedObject var authStore: BaoHanhAuthStore
    let onCreateInvoiceFromInstall: (InstallationRecord) -> Void

    @State private var subMode: InstallSubMode = .search
    @State private var searchQuery: String = ""
    @State private var warrantyFilter: WarrantyFilter = .all
    @State private var records: [InstallationRecord] = []
    @State private var isLoadingList: Bool = false
    @State private var listError: String?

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

                HStack {
                    Picker("Lọc", selection: $warrantyFilter) {
                        ForEach(WarrantyFilter.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)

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
                        HStack {
                            Text(rec.tenKhachHang.isEmpty ? "Khách lẻ" : rec.tenKhachHang)
                                .font(.system(size: 15, weight: .bold))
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
                                .textSelection(.enabled)
                            Spacer()
                            if !rec.soDienThoai.isEmpty {
                                Text("SĐT: \(rec.soDienThoai)")
                                    .font(.caption.bold())
                                    .foregroundColor(.primary)
                                    .textSelection(.enabled)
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
                        }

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

                                ForEach(Array(rec.imageLinks.enumerated()), id: \.offset) { idx, link in
                                    if let imgUrl = URL(string: link) {
                                        Link(destination: imgUrl) {
                                            Label("Ảnh \(idx + 1)", systemImage: "photo")
                                                .font(.caption.bold())
                                        }
                                        .buttonStyle(.bordered)
                                    }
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

    // MARK: - Form Lưu / Sửa Lắp Đặt

    private var installFormBody: some View {
        Form {
            Section(editingId.isEmpty ? "Thêm khách hàng lắp đặt mới" : "Đang sửa bản ghi (Admin)") {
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

            Section("Bảo hành & Bảo mật") {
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

                TextField("Link Google Maps (tùy chọn)", text: $googleMapLink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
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
                        Text(isSaving ? "Đang lưu lên Google Sheet..." : (editingId.isEmpty ? "Lưu thông tin lắp đặt" : "Cập nhật thông tin"))
                            .font(.headline)
                        Spacer()
                    }
                }
                .disabled(isSaving)

                if !editingId.isEmpty {
                    Button("Hủy sửa (Tạo mới)", role: .destructive) {
                        resetForm()
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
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
                    lat: "",
                    lng: "",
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
