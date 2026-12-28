import SwiftUI
import UIKit

struct InvoiceTabView: View {
    @StateObject private var store = LocalInvoiceStore.shared

    @State private var searchText: String = ""
    @State private var selectedMonth: String = "Tất cả"
    @State private var editingInvoice: LocalInvoiceRecord?
    @State private var previewInvoice: LocalInvoiceRecord?
    @State private var showCatalogSheet: Bool = false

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

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Thanh tìm kiếm + lọc tháng + nút Tạo mới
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
                        Text(store.invoices.isEmpty ? "Chưa có hóa đơn / phiếu thu nào" : "Không tìm thấy hóa đơn phù hợp")
                            .font(.headline)
                            .foregroundColor(.secondary)
                        Text("Bấm \"Tạo hóa đơn mới\" để lập phiếu thu hoặc hóa đơn và xuất ảnh gửi khách.")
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
                                        .background(inv.documentType == .receipt ? Color(red: 27/255, green: 54/255, blue: 93/255) : Color.orange)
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
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Hóa Đơn / Phiếu Thu")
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
        }
    }
}

// MARK: - Form Tạo / Sửa Hóa Đơn

private struct InvoiceEditorSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: LocalInvoiceStore
    let onSave: (LocalInvoiceRecord) -> Void

    @State private var record: LocalInvoiceRecord
    @State private var showPickerSheet: Bool = false
    @State private var showPreviewSheet: Bool = false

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

                Section("Thông tin khách hàng") {
                    TextField("Tên khách hàng", text: $record.customerName)
                    TextField("Số điện thoại khách hàng", text: $record.customerPhone)
                        .keyboardType(.phonePad)
                    TextField("Nội dung công việc", text: $record.jobTitle)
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
                } header: {
                    Text("Hạng mục / Nội dung (\(record.items.count))")
                }

                ForEach($record.items) { $item in
                    Section {
                        TextField("Tên hạng mục", text: $item.name)
                            .font(.subheadline.bold())
                        TextField("Mô tả sản phẩm / ghi chú", text: $item.descriptionText)
                            .font(.caption)
                        HStack {
                            TextField("Đơn vị", text: $item.unit)
                                .frame(width: 70)
                            Stepper("SL: \(item.quantity)", value: $item.quantity, in: 1...9999)
                        }
                        HStack {
                            Text("Đơn giá (đ)")
                            Spacer()
                            TextField("0", value: $item.price, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 120)
                        }
                        HStack {
                            Text("Thành tiền")
                                .foregroundColor(.secondary)
                            Spacer()
                            Text("\(LocalInvoiceStore.formatCurrency(item.total)) đ")
                                .bold()
                                .foregroundColor(.red)
                        }
                    }
                }
                .onDelete { offsets in
                    record.items.remove(atOffsets: offsets)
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
            .sheet(isPresented: $showPreviewSheet) {
                InvoiceImageExportSheet(record: record, company: store.company)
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

// MARK: - Quản lý Kho sản phẩm

private struct ProductCatalogSheet: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store: LocalInvoiceStore

    @State private var query: String = ""
    @State private var showAddAlert: Bool = false
    @State private var newName: String = ""
    @State private var newDesc: String = ""
    @State private var newUnit: String = "Cái"
    @State private var newPrice: String = ""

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
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(p.name).font(.subheadline.bold())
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
                        showAddAlert = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddAlert) {
                NavigationStack {
                    Form {
                        TextField("Tên sản phẩm", text: $newName)
                        TextField("Mô tả", text: $newDesc)
                        TextField("Đơn vị (Con / Cái / Mét)", text: $newUnit)
                        TextField("Giá tiền (VNĐ)", text: $newPrice)
                            .keyboardType(.numberPad)
                    }
                    .navigationTitle("Thêm sản phẩm mới")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Hủy") { showAddAlert = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Thêm") {
                                let p = Double(newPrice) ?? 0
                                let item = CatalogProduct(
                                    name: newName.isEmpty ? "Sản phẩm mới" : newName,
                                    descriptionText: newDesc,
                                    unit: newUnit.isEmpty ? "Cái" : newUnit,
                                    price: p
                                )
                                store.products.insert(item, at: 0)
                                newName = ""; newDesc = ""; newPrice = ""
                                showAddAlert = false
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Xem trước & Xuất hình ảnh Hóa Đơn / Phiếu Thu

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
