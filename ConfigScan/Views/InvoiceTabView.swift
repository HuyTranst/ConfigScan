import SwiftUI
import UIKit

enum InvoiceSectionTab: String, CaseIterable, Identifiable {
    case invoices = "Hóa Đơn / Báo Giá"
    case debts = "Công Nợ"
    case installSearch = "Lắp Đặt/Tìm Kiếm"
    var id: String { rawValue }
}

enum DebtFilterMode: String, CaseIterable, Identifiable {
    case all = "Tất cả"
    case unpaid = "Còn nợ"
    case paid = "Hết nợ"
    var id: String { rawValue }
}

struct InvoiceTabView: View {
    @StateObject private var store = LocalInvoiceStore.shared

    @State private var sectionTab: InvoiceSectionTab = .invoices
    @State private var searchText: String = ""
    @State private var selectedMonth: String = "Tất cả"
    @State private var editingInvoice: LocalInvoiceRecord?
    @State private var previewInvoice: LocalInvoiceRecord?
    @State private var showCatalogSheet: Bool = false

    // Công nợ
    @State private var debtSearch: String = ""
    @State private var debtFilter: DebtFilterMode = .all
    @State private var editingDebt: DebtRecord?
    @State private var pendingToggleDebt: DebtRecord?

    private var availableMonths: [String] {
        let months = Set(store.invoices.map(\.monthYearKey)).sorted(by: >)
        return ["Tất cả"] + months
    }

    private var filteredInvoices: [LocalInvoiceRecord] {
        store.invoices.filter { inv in
            let matchMonth = (selectedMonth == "Tất cả") || (inv.monthYearKey == selectedMonth)
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchSearch = q.isEmpty
                || inv.customerName.lowercased().contains(q)
                || inv.customerPhone.lowercased().contains(q)
                || inv.jobTitle.lowercased().contains(q)
            return matchMonth && matchSearch
        }
    }

    private var filteredDebts: [DebtRecord] {
        store.debts.filter { d in
            let matchStatus: Bool
            switch debtFilter {
            case .all: matchStatus = true
            case .unpaid: matchStatus = !d.isPaid
            case .paid: matchStatus = d.isPaid
            }
            let q = debtSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchSearch = q.isEmpty
                || d.customerName.lowercased().contains(q)
                || d.customerPhone.lowercased().contains(q)
                || d.descriptionText.lowercased().contains(q)
            return matchStatus && matchSearch
        }
    }

    private var totalUnpaidDebt: Double {
        store.debts.filter { !$0.isPaid }.reduce(0) { $0 + $1.debtAmount }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Chế độ", selection: $sectionTab) {
                    ForEach(InvoiceSectionTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white)

                if sectionTab == .invoices {
                    invoiceListBody
                } else if sectionTab == .debts {
                    debtListBody
                } else {
                    InstallationSearchTabView(authStore: BaoHanhAuthStore.shared) { rec in
                        editingInvoice = LocalInvoiceRecord(
                            customerName: rec.tenKhachHang,
                            customerPhone: rec.soDienThoai,
                            customerAddress: rec.diaChi,
                            jobTitle: rec.congViec
                        )
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(sectionTab.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                store.loadCompany()
            }
            .sheet(item: $editingInvoice) { rec in
                InvoiceEditorSheet(store: store, initialRecord: rec) { saved in
                    store.upsertInvoice(saved)
                }
            }
            .sheet(item: $previewInvoice) { rec in
                InvoiceImageExportSheet(record: rec, company: store.company)
            }
            .sheet(isPresented: $showCatalogSheet) {
                ProductCatalogSheet(store: store)
            }
            .sheet(item: $editingDebt) { debt in
                DebtEditorSheet(store: store, initialDebt: debt) { saved in
                    store.upsertDebt(saved)
                }
            }
            .alert("Xác nhận đổi trạng thái công nợ", isPresented: Binding(
                get: { pendingToggleDebt != nil },
                set: { if !$0 { pendingToggleDebt = nil } }
            )) {
                Button("Hủy", role: .cancel) {
                    pendingToggleDebt = nil
                }
                Button("Xác nhận") {
                    if let target = pendingToggleDebt {
                        store.toggleDebtPaid(id: target.id)
                    }
                    pendingToggleDebt = nil
                }
            } message: {
                if let target = pendingToggleDebt {
                    let customer = target.customerName.isEmpty ? "Khách lẻ" : target.customerName
                    let nextStatus = target.isPaid ? "Còn nợ" : "Hết nợ"
                    Text("Bạn có chắc muốn chuyển công nợ của \"\(customer)\" (\(LocalInvoiceStore.formatCurrency(target.debtAmount)) đ) sang trạng thái \"\(nextStatus)\"?")
                }
            }
        }
    }

    // MARK: - Danh sách Hóa Đơn / Phiếu Thu / Báo Giá

    private var invoiceListBody: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("Tìm tên khách, SĐT...", text: $searchText)
                            .autocorrectionDisabled()
                        if !searchText.isEmpty {
                            Button { searchText = "" } label: {
                                Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)

                    Picker("Tháng", selection: $selectedMonth) {
                        ForEach(availableMonths, id: \.self) { m in
                            Text(m).tag(m)
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                }

                HStack(spacing: 10) {
                    Button {
                        editingInvoice = LocalInvoiceRecord()
                    } label: {
                        Label("Tạo hóa đơn mới", systemImage: "plus.circle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(red: 27/255, green: 54/255, blue: 93/255))
                            .cornerRadius(10)
                    }

                    Button {
                        showCatalogSheet = true
                    } label: {
                        Label("Kho SP (\(store.products.count))", systemImage: "shippingbox.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Color(red: 27/255, green: 54/255, blue: 93/255))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color(red: 27/255, green: 54/255, blue: 93/255).opacity(0.1))
                            .cornerRadius(10)
                    }
                }
            }
            .padding(12)
            .background(Color.white)

            if filteredInvoices.isEmpty {
                VStack(spacing: 14) {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text(store.invoices.isEmpty ? "Chưa có hóa đơn / phiếu thu / báo giá nào" : "Không tìm thấy chứng từ phù hợp")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text("Bấm \"Tạo hóa đơn mới\" để lập Phiếu thu, Hóa đơn hoặc Báo giá và xuất ảnh gửi khách.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .background(Color(.systemGroupedBackground))
            } else {
                List {
                    ForEach(filteredInvoices) { inv in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(inv.documentType.rawValue)
                                    .font(.caption2.bold())
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(badgeColor(for: inv.documentType))
                                    .cornerRadius(6)

                                Text(inv.customerName.isEmpty ? "Khách lẻ" : inv.customerName)
                                    .font(.system(size: 15, weight: .bold))

                                Spacer()

                                Text("\(LocalInvoiceStore.formatCurrency(inv.totalAmount)) đ")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(.red)
                            }

                            if !inv.customerPhone.isEmpty {
                                Text("SĐT: \(inv.customerPhone)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            if !inv.jobTitle.isEmpty {
                                Text(inv.jobTitle)
                                    .font(.caption)
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                            }
                            HStack {
                                Text("Ngày: \(inv.date.formatted(date: .numeric, time: .omitted)) • \(inv.items.count) mục")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("Xuất ảnh") {
                                    previewInvoice = inv
                                }
                                .font(.caption.bold())
                                .buttonStyle(.bordered)
                                Button("Sửa") {
                                    editingInvoice = inv
                                }
                                .font(.caption.bold())
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            store.deleteInvoice(id: filteredInvoices[idx].id)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private func badgeColor(for type: InvoiceDocumentType) -> Color {
        switch type {
        case .receipt: return Color(red: 27/255, green: 54/255, blue: 93/255)
        case .invoice: return .orange
        case .quote: return .teal
        }
    }

    // MARK: - Danh sách Ghi Chú Công Nợ

    private var debtListBody: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tổng tiền còn nợ")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("\(LocalInvoiceStore.formatCurrency(totalUnpaidDebt)) đ")
                            .font(.title3.bold())
                            .foregroundColor(.red)
                    }
                    Spacer()
                    Button {
                        editingDebt = DebtRecord()
                    } label: {
                        Label("Thêm công nợ", systemImage: "plus.circle.fill")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.red.opacity(0.88))
                            .cornerRadius(10)
                    }
                }

                HStack(spacing: 8) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("Tìm tên khách, SĐT công nợ...", text: $debtSearch)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)

                    Picker("Lọc", selection: $debtFilter) {
                        ForEach(DebtFilterMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                }
            }
            .padding(12)
            .background(Color.white)

            if filteredDebts.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "creditcard.trianglebadge.exclamationmark")
                        .font(.system(size: 46))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text("Chưa có ghi chú công nợ nào")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .background(Color(.systemGroupedBackground))
            } else {
                List {
                    ForEach(filteredDebts) { debt in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .center, spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(debt.customerName.isEmpty ? "Khách lẻ" : debt.customerName)
                                        .font(.system(size: 15, weight: .bold))
                                    Text(debt.isPaid ? "Trạng thái: Đã hết nợ" : "Trạng thái: Đang còn nợ")
                                        .font(.caption.bold())
                                        .foregroundColor(debt.isPaid ? .green : .red)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 3) {
                                    Toggle(isOn: Binding(
                                        get: { !debt.isPaid },
                                        set: { _ in
                                            pendingToggleDebt = debt
                                        }
                                    )) {
                                        EmptyView()
                                    }
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .tint(.red)
                                    Text("← Hết nợ | Còn nợ →")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                            }

                            HStack {
                                Text("Ngày: \(debt.date.formatted(date: .numeric, time: .omitted))")
                                if !debt.customerPhone.isEmpty {
                                    Text("• SĐT: \(debt.customerPhone)")
                                }
                            }
                            .font(.caption)
                            .foregroundColor(.secondary)

                            if !debt.customerAddress.isEmpty {
                                Text("Địa chỉ: \(debt.customerAddress)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }

                            if !debt.descriptionText.isEmpty {
                                Text(debt.descriptionText)
                                    .font(.caption)
                                    .foregroundColor(.primary)
                            }

                            HStack {
                                Text("Số tiền nợ:")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text("\(LocalInvoiceStore.formatCurrency(debt.debtAmount)) đ")
                                    .font(.subheadline.bold())
                                    .foregroundColor(debt.isPaid ? .green : .red)
                                Spacer()
                                Button("Sửa") {
                                    editingDebt = debt
                                }
                                .font(.caption.bold())
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            store.deleteDebt(id: filteredDebts[idx].id)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }
}

// MARK: - Form Tạo / Sửa Hóa Đơn (Hỗ trợ Báo Giá, Khách hàng cũ, Kéo thả vị trí & Ghi chú)

private struct InvoiceEditorSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: LocalInvoiceStore
    let onSave: (LocalInvoiceRecord) -> Void

    @State private var record: LocalInvoiceRecord
    @State private var showPickerSheet: Bool = false
    @State private var showCustomerPicker: Bool = false
    @State private var showPreviewSheet: Bool = false
    @State private var isReordering: Bool = false
    @State private var customerSavedBanner: String?

    init(store: LocalInvoiceStore, initialRecord: LocalInvoiceRecord, onSave: @escaping (LocalInvoiceRecord) -> Void) {
        self.store = store
        self._record = State(initialValue: initialRecord)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Loại chứng từ") {
                    Picker("Loại", selection: $record.documentType) {
                        ForEach(InvoiceDocumentType.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)

                    DatePicker("Ngày lập", selection: $record.date, displayedComponents: .date)
                }

                Section {
                    if !store.customers.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Chọn nhanh khách cũ đã lưu:")
                                    .font(.caption.bold())
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button("Xem tất cả (\(store.customers.count))") {
                                    showCustomerPicker = true
                                }
                                .font(.caption.bold())
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(store.customers) { cust in
                                        let isCurrent = !record.customerName.isEmpty &&
                                            cust.name.caseInsensitiveCompare(record.customerName) == .orderedSame
                                        Button {
                                            record.customerName = cust.name
                                            record.customerPhone = cust.phone
                                            if !cust.address.isEmpty {
                                                record.customerAddress = cust.address
                                            }
                                            if record.jobTitle.isEmpty {
                                                record.jobTitle = cust.lastJobTitle
                                            }
                                        } label: {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(cust.name)
                                                    .font(.caption.bold())
                                                    .foregroundColor(isCurrent ? .white : .primary)
                                                if !cust.phone.isEmpty {
                                                    Text(cust.phone)
                                                        .font(.caption2)
                                                        .foregroundColor(isCurrent ? .white.opacity(0.85) : .secondary)
                                                }
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(isCurrent ? Color.blue : Color(.systemGray6))
                                            .cornerRadius(8)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    TextField("Tên khách hàng", text: $record.customerName)
                    TextField("Số điện thoại khách hàng", text: $record.customerPhone)
                        .keyboardType(.phonePad)
                    TextField("Địa chỉ khách hàng", text: $record.customerAddress)
                    TextField("Nội dung công việc", text: $record.jobTitle)

                    Button {
                        store.saveCustomerDirect(
                            name: record.customerName,
                            phone: record.customerPhone,
                            address: record.customerAddress,
                            jobTitle: record.jobTitle
                        )
                        customerSavedBanner = "Đã lưu thông tin khách hàng vào danh bạ!"
                    } label: {
                        Label("Lưu thông tin khách", systemImage: "person.badge.plus")
                            .font(.subheadline.bold())
                            .foregroundColor(.blue)
                    }
                    .disabled(record.customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                              record.customerPhone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let customerSavedBanner {
                        Text(customerSavedBanner)
                            .font(.caption.bold())
                            .foregroundColor(.green)
                    }
                } header: {
                    Text("Thông tin khách hàng (tự động lưu)")
                }

                Section {
                    Button {
                        showPickerSheet = true
                    } label: {
                        Label("Chọn từ Kho sản phẩm (\(store.products.count) SP)", systemImage: "plus.square.fill.on.square.fill")
                            .font(.subheadline.bold())
                    }

                    Button {
                        record.items.append(LocalInvoiceItem(name: "Hạng mục mới", descriptionText: "", unit: "Cái", quantity: 1, price: 0))
                    } label: {
                        Label("Thêm hạng mục tự nhập", systemImage: "plus.circle")
                            .font(.subheadline)
                    }

                    if record.items.count > 1 {
                        Toggle("Chế độ nắm thả sắp xếp vị trí", isOn: $isReordering)
                    }
                } header: {
                    Text("Hạng mục / Nội dung (\(record.items.count))")
                }

                if isReordering {
                    Section("Kéo icon ☰ để sắp xếp thứ tự dòng") {
                        ForEach(record.items) { item in
                            HStack {
                                Image(systemName: "line.3.horizontal")
                                    .foregroundColor(.secondary)
                                Text(item.name)
                                    .font(.subheadline.bold())
                                Spacer()
                                Text("\(item.quantity) \(item.unit)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .onMove { indices, newOffset in
                            record.items.move(fromOffsets: indices, toOffset: newOffset)
                        }
                        .onDelete { offsets in
                            record.items.remove(atOffsets: offsets)
                        }
                    }
                    .environment(\.editMode, .constant(.active))
                } else {
                    ForEach(Array(record.items.indices), id: \.self) { idx in
                        Section {
                            HStack {
                                Text("#\(idx + 1)")
                                    .font(.caption.bold())
                                    .foregroundColor(.secondary)
                                TextField("Tên hạng mục", text: $record.items[idx].name)
                                    .font(.subheadline.bold())
                                if idx > 0 {
                                    Button {
                                        record.items.swapAt(idx, idx - 1)
                                    } label: {
                                        Image(systemName: "arrow.up.circle")
                                    }
                                    .buttonStyle(.plain)
                                }
                                if idx < record.items.count - 1 {
                                    Button {
                                        record.items.swapAt(idx, idx + 1)
                                    } label: {
                                        Image(systemName: "arrow.down.circle")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            TextField("Mô tả sản phẩm / ghi chú", text: $record.items[idx].descriptionText)
                                .font(.caption)
                            HStack {
                                TextField("Đơn vị", text: $record.items[idx].unit)
                                    .frame(width: 70)
                                Stepper("SL: \(record.items[idx].quantity)", value: $record.items[idx].quantity, in: 1...9999)
                            }
                            HStack {
                                Text("Đơn giá (đ)")
                                Spacer()
                                TextField("0", value: $record.items[idx].price, format: .number)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 120)
                            }
                            HStack {
                                Text("Thành tiền")
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("\(LocalInvoiceStore.formatCurrency(record.items[idx].total)) đ")
                                    .bold()
                                    .foregroundColor(.red)
                            }
                        }
                    }
                    .onDelete { offsets in
                        record.items.remove(atOffsets: offsets)
                    }
                }

                Section("Ghi chú phía dưới phiếu") {
                    TextEditor(text: $record.notes)
                        .frame(minHeight: 96)
                        .font(.subheadline)
                }

                Section("Tổng cộng") {
                    HStack {
                        Text("Tổng tiền")
                            .font(.headline)
                        Spacer()
                        Text("\(LocalInvoiceStore.formatCurrency(record.totalAmount)) đ")
                            .font(.title3.bold())
                            .foregroundColor(.red)
                    }
                    Text(LocalInvoiceStore.numberToVietnameseWords(Int(record.totalAmount)))
                        .font(.caption.italic())
                        .foregroundColor(.secondary)
                }

                Section {
                    Button {
                        onSave(record)
                        showPreviewSheet = true
                    } label: {
                        HStack {
                            Spacer()
                            Label("Lưu & Xuất Hình Ảnh", systemImage: "photo.on.rectangle.angled")
                                .font(.headline)
                            Spacer()
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(record.documentType.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onSave(record)
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .sheet(isPresented: $showPickerSheet) {
                ProductPickerSheet(products: store.products) { picked in
                    record.items.append(
                        LocalInvoiceItem(
                            name: picked.name,
                            descriptionText: picked.descriptionText,
                            unit: picked.unit,
                            quantity: 1,
                            price: picked.price
                        )
                    )
                }
            }
            .sheet(isPresented: $showCustomerPicker) {
                CustomerPickerSheet(store: store) { cust in
                    record.customerName = cust.name
                    record.customerPhone = cust.phone
                    if !cust.address.isEmpty {
                        record.customerAddress = cust.address
                    }
                    if record.jobTitle.isEmpty {
                        record.jobTitle = cust.lastJobTitle
                    }
                }
            }
            .sheet(isPresented: $showPreviewSheet) {
                InvoiceImageExportSheet(record: record, company: store.company)
            }
        }
    }
}

// MARK: - Chọn Khách hàng đã lưu

private struct CustomerPickerSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: LocalInvoiceStore
    let onSelect: (SavedCustomer) -> Void

    @State private var query: String = ""

    private var filtered: [SavedCustomer] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return store.customers }
        return store.customers.filter {
            $0.name.lowercased().contains(q) || $0.phone.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { cust in
                    Button {
                        onSelect(cust)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(cust.name)
                                    .font(.subheadline.bold())
                                    .foregroundColor(.primary)
                                Spacer()
                                if !cust.phone.isEmpty {
                                    Text(cust.phone)
                                        .font(.caption.bold())
                                        .foregroundColor(.blue)
                                }
                            }
                            if !cust.address.isEmpty {
                                Text("Đ/c: \(cust.address)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            if !cust.lastJobTitle.isEmpty {
                                Text(cust.lastJobTitle)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { filtered[$0].id }
                    for id in ids { store.deleteCustomer(id: id) }
                }
            }
            .searchable(text: $query, prompt: "Tìm tên hoặc SĐT khách hàng...")
            .navigationTitle("Khách hàng đã lưu (\(store.customers.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Chọn sản phẩm từ kho

private struct ProductPickerSheet: View {
    @Environment(\.dismiss) var dismiss
    let products: [CatalogProduct]
    let onSelect: (CatalogProduct) -> Void

    @State private var query: String = ""

    private var filtered: [CatalogProduct] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return products }
        return products.filter {
            $0.name.lowercased().contains(q) || $0.descriptionText.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { p in
                Button {
                    onSelect(p)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(p.name)
                                .font(.subheadline.bold())
                                .foregroundColor(.primary)
                            Spacer()
                            Text("\(LocalInvoiceStore.formatCurrency(p.price)) đ / \(p.unit)")
                                .font(.caption.bold())
                                .foregroundColor(.blue)
                        }
                        if !p.descriptionText.isEmpty {
                            Text(p.descriptionText)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .searchable(text: $query, prompt: "Tìm tên hoặc mô tả sản phẩm...")
            .navigationTitle("Chọn từ Kho (\(products.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Quản lý & Chỉnh sửa Kho sản phẩm

private struct ProductCatalogSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: LocalInvoiceStore

    @State private var query: String = ""
    @State private var editingProduct: CatalogProduct?

    private var filtered: [CatalogProduct] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return store.products }
        return store.products.filter {
            $0.name.lowercased().contains(q) || $0.descriptionText.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { p in
                    Button {
                        editingProduct = p
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(p.name)
                                    .font(.subheadline.bold())
                                    .foregroundColor(.primary)
                                Spacer()
                                Text("\(LocalInvoiceStore.formatCurrency(p.price)) đ / \(p.unit)")
                                    .font(.caption.bold())
                                    .foregroundColor(.blue)
                            }
                            if !p.descriptionText.isEmpty {
                                Text(p.descriptionText)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .onDelete { offsets in
                    let idsToRemove = offsets.map { filtered[$0].id }
                    store.products.removeAll { idsToRemove.contains($0.id) }
                }
            }
            .searchable(text: $query, prompt: "Tìm sản phẩm trong kho...")
            .navigationTitle("Kho Sản Phẩm (\(store.products.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        editingProduct = CatalogProduct(name: "", descriptionText: "", unit: "Cái", price: 0)
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $editingProduct) { prod in
                ProductEditSheet(initialProduct: prod) { saved in
                    if let idx = store.products.firstIndex(where: { $0.id == saved.id }) {
                        store.products[idx] = saved
                    } else {
                        store.products.insert(saved, at: 0)
                    }
                }
            }
        }
    }
}

private struct ProductEditSheet: View {
    @Environment(\.dismiss) var dismiss
    let initialProduct: CatalogProduct
    let onSave: (CatalogProduct) -> Void

    @State private var name: String = ""
    @State private var desc: String = ""
    @State private var unit: String = "Cái"
    @State private var priceText: String = ""

    private let unitPresets = ["Con", "Cái", "Mét", "Bộ", "Hộp", "Cuộn", "Gói", "Chiếc", "Lần"]

    private var previewPrice: Double {
        Double(priceText.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")) ?? 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Tên sản phẩm / Hạng mục", systemImage: "tag.fill")
                            .font(.caption.bold())
                            .foregroundColor(Color(red: 27/255, green: 54/255, blue: 93/255))
                        TextField("VD: Camera Imou IPC-S21FTP...", text: $name)
                            .font(.system(size: 15, weight: .semibold))
                            .padding(10)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                    .padding(.vertical, 4)

                    VStack(alignment: .leading, spacing: 6) {
                        Label("Mô tả chi tiết / Thông số", systemImage: "text.alignleft")
                            .font(.caption.bold())
                            .foregroundColor(Color(red: 27/255, green: 54/255, blue: 93/255))
                        TextField("VD: Độ phân giải 2MP, đàm thoại 2 chiều...", text: $desc, axis: .vertical)
                            .lineLimit(2...4)
                            .font(.system(size: 14))
                            .padding(10)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Thông tin cơ bản")
                }

                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Chọn nhanh đơn vị tính", systemImage: "list.bullet.rectangle")
                            .font(.caption.bold())
                            .foregroundColor(Color(red: 27/255, green: 54/255, blue: 93/255))

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(unitPresets, id: \.self) { preset in
                                    let isSelected = unit.trimmingCharacters(in: .whitespacesAndNewlines)
                                        .caseInsensitiveCompare(preset) == .orderedSame
                                    Button {
                                        unit = preset
                                    } label: {
                                        Text(preset)
                                            .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                                            .foregroundColor(isSelected ? .white : .primary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(isSelected ? Color(red: 41/255, green: 91/255, blue: 255/255) : Color(.systemGray6))
                                            .cornerRadius(16)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Hoặc tự sửa đơn vị:")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            TextField("Nhập đơn vị (Con, Cái, Mét...)", text: $unit)
                                .font(.system(size: 14, weight: .medium))
                                .padding(10)
                                .background(Color(.systemGray6))
                                .cornerRadius(8)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Đơn vị tính")
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Đơn giá bán (VNĐ)", systemImage: "dongsign.circle.fill")
                            .font(.caption.bold())
                            .foregroundColor(Color(red: 27/255, green: 54/255, blue: 93/255))
                        HStack {
                            TextField("0", text: $priceText)
                                .keyboardType(.numberPad)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                            Text("đ / \(unit.isEmpty ? "Cái" : unit)")
                                .font(.caption.bold())
                                .foregroundColor(.secondary)
                        }
                        .padding(10)
                        .background(Color(.systemGray6))
                        .cornerRadius(8)

                        if previewPrice > 0 {
                            Text("Hiển thị: \(LocalInvoiceStore.formatCurrency(previewPrice)) đ / \(unit.isEmpty ? "Cái" : unit)")
                                .font(.caption.bold())
                                .foregroundColor(.blue)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Giá bán")
                }

                Section {
                    Button {
                        saveProduct()
                    } label: {
                        HStack {
                            Spacer()
                            Label(initialProduct.name.isEmpty ? "Thêm vào kho" : "Lưu thay đổi", systemImage: "checkmark.circle.fill")
                                .font(.headline)
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 8)
                    }
                    .listRowBackground(Color(red: 41/255, green: 91/255, blue: 255/255))
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(initialProduct.name.isEmpty ? "Thêm sản phẩm mới" : "Chỉnh sửa sản phẩm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        saveProduct()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .onAppear {
                name = initialProduct.name
                desc = initialProduct.descriptionText
                unit = initialProduct.unit.isEmpty ? "Cái" : initialProduct.unit
                priceText = initialProduct.price > 0 ? "\(Int(initialProduct.price))" : ""
            }
        }
    }

    private func saveProduct() {
        var updated = initialProduct
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.name = cleanName.isEmpty ? "Sản phẩm mới" : cleanName
        updated.descriptionText = desc.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.unit = cleanUnit.isEmpty ? "Cái" : cleanUnit
        updated.price = previewPrice
        onSave(updated)
        dismiss()
    }
}

// MARK: - Form Thêm / Sửa Công Nợ

private struct DebtEditorSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: LocalInvoiceStore
    let onSave: (DebtRecord) -> Void

    @State private var debt: DebtRecord
    @State private var amountText: String = ""
    @State private var showCustomerPicker: Bool = false

    init(store: LocalInvoiceStore, initialDebt: DebtRecord, onSave: @escaping (DebtRecord) -> Void) {
        self.store = store
        self._debt = State(initialValue: initialDebt)
        self._amountText = State(initialValue: initialDebt.debtAmount > 0 ? "\(Int(initialDebt.debtAmount))" : "")
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin công nợ") {
                    DatePicker("Ngày tháng", selection: $debt.date, displayedComponents: .date)
                    if !store.customers.isEmpty {
                        Button {
                            showCustomerPicker = true
                        } label: {
                            Label("Chọn từ khách hàng đã lưu", systemImage: "person.crop.circle")
                                .font(.subheadline)
                        }
                    }
                    TextField("Tên khách hàng", text: $debt.customerName)
                    TextField("Số điện thoại", text: $debt.customerPhone)
                        .keyboardType(.phonePad)
                    TextField("Địa chỉ khách hàng", text: $debt.customerAddress)
                    TextField("Mô tả nội dung nợ", text: $debt.descriptionText)
                    TextField("Số tiền nợ (VNĐ)", text: $amountText)
                        .keyboardType(.numberPad)
                }

                Section("Trạng thái") {
                    Picker("Trạng thái", selection: $debt.isPaid) {
                        Text("Còn nợ").tag(false)
                        Text("Hết nợ").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Ghi chú Công Nợ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        debt.debtAmount = Double(amountText) ?? 0
                        onSave(debt)
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .sheet(isPresented: $showCustomerPicker) {
                CustomerPickerSheet(store: store) { cust in
                    debt.customerName = cust.name
                    debt.customerPhone = cust.phone
                    if !cust.address.isEmpty {
                        debt.customerAddress = cust.address
                    }
                }
            }
        }
    }
}

// MARK: - Xem trước & Xuất hình ảnh Hóa Đơn / Phiếu Thu / Báo Giá

private struct InvoiceImageExportSheet: View {
    @Environment(\.dismiss) var dismiss
    let record: LocalInvoiceRecord
    let company: InvoiceCompanySettings

    @State private var renderedImage: UIImage?
    @State private var savedBanner: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView([.vertical, .horizontal]) {
                    LocalInvoicePaperView(record: record, company: company)
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                        .padding(16)
                }
                .background(Color(.systemGroupedBackground))

                if let savedBanner {
                    Text(savedBanner)
                        .font(.caption.bold())
                        .foregroundColor(.green)
                        .padding(.vertical, 6)
                }

                HStack(spacing: 12) {
                    if let img = renderedImage {
                        ShareLink(
                            item: Image(uiImage: img),
                            preview: SharePreview("\(record.documentType.rawValue) - \(record.customerName)", image: Image(uiImage: img))
                        ) {
                            Label("Chia sẻ / Gửi ảnh", systemImage: "square.and.arrow.up")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color(red: 27/255, green: 54/255, blue: 93/255))
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }

                        Button {
                            UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                            savedBanner = "Đã lưu ảnh vào Thư viện Ảnh (Photos)."
                        } label: {
                            Label("Lưu vào Ảnh", systemImage: "arrow.down.to.line")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.orange)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                    }
                }
                .padding(14)
                .background(Color.white)
            }
            .navigationTitle("Xem trước \(record.documentType.rawValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                renderedImage = LocalInvoicePaperView(record: record, company: company).renderUIImage()
            }
        }
    }
}
