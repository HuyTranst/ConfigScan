import Foundation
import SwiftUI

enum InvoiceDocumentType: String, Codable, CaseIterable, Identifiable {
    case receipt = "PHIẾU THU"
    case invoice = "HÓA ĐƠN"
    case quote = "BÁO GIÁ"

    var id: String { rawValue }
}

struct CatalogProduct: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var descriptionText: String
    var unit: String
    var price: Double
}

struct LocalInvoiceItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var descriptionText: String = ""
    var unit: String = "Cái"
    var quantity: Int = 1
    var price: Double = 0

    var total: Double { Double(quantity) * price }
}

struct LocalInvoiceRecord: Identifiable, Codable, Equatable {
    static let defaultNotes = "Tặng Hộp Chống Nước\nTặng 3m dây điện / 1 camera\nDây cáp camera tính theo thực tế 1m 8.000đ\nBảo hành 2 năm"

    var id: UUID = UUID()
    var documentType: InvoiceDocumentType = .receipt
    var date: Date = Date()
    var customerName: String = ""
    var customerPhone: String = ""
    var customerAddress: String = ""
    var jobTitle: String = ""
    var items: [LocalInvoiceItem] = []
    var notes: String = LocalInvoiceRecord.defaultNotes
    var createdAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, documentType, date, customerName, customerPhone, customerAddress, jobTitle, items, notes, createdAt
    }

    init(
        id: UUID = UUID(),
        documentType: InvoiceDocumentType = .receipt,
        date: Date = Date(),
        customerName: String = "",
        customerPhone: String = "",
        customerAddress: String = "",
        jobTitle: String = "",
        items: [LocalInvoiceItem] = [],
        notes: String = LocalInvoiceRecord.defaultNotes,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.documentType = documentType
        self.date = date
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.customerAddress = customerAddress
        self.jobTitle = jobTitle
        self.items = items
        self.notes = notes
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        documentType = try c.decodeIfPresent(InvoiceDocumentType.self, forKey: .documentType) ?? .receipt
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        customerName = try c.decodeIfPresent(String.self, forKey: .customerName) ?? ""
        customerPhone = try c.decodeIfPresent(String.self, forKey: .customerPhone) ?? ""
        customerAddress = try c.decodeIfPresent(String.self, forKey: .customerAddress) ?? ""
        jobTitle = try c.decodeIfPresent(String.self, forKey: .jobTitle) ?? ""
        items = try c.decodeIfPresent([LocalInvoiceItem].self, forKey: .items) ?? []
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? Self.defaultNotes
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }

    var totalAmount: Double {
        items.reduce(0) { $0 + $1.total }
    }

    var monthYearKey: String {
        let f = DateFormatter()
        f.dateFormat = "MM/yyyy"
        return f.string(from: date)
    }
}

struct SavedCustomer: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var phone: String
    var address: String = ""
    var lastJobTitle: String = ""
    var updatedAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, name, phone, address, lastJobTitle, updatedAt
    }

    init(id: UUID = UUID(), name: String, phone: String, address: String = "", lastJobTitle: String = "", updatedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.phone = phone
        self.address = address
        self.lastJobTitle = lastJobTitle
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        lastJobTitle = try c.decodeIfPresent(String.self, forKey: .lastJobTitle) ?? ""
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

struct DebtRecord: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var date: Date = Date()
    var customerName: String = ""
    var customerPhone: String = ""
    var customerAddress: String = ""
    var descriptionText: String = ""
    var debtAmount: Double = 0
    var isPaid: Bool = false
    var createdAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case id, date, customerName, customerPhone, customerAddress, descriptionText, debtAmount, isPaid, createdAt
    }

    init(id: UUID = UUID(), date: Date = Date(), customerName: String = "", customerPhone: String = "", customerAddress: String = "", descriptionText: String = "", debtAmount: Double = 0, isPaid: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.date = date
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.customerAddress = customerAddress
        self.descriptionText = descriptionText
        self.debtAmount = debtAmount
        self.isPaid = isPaid
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        customerName = try c.decodeIfPresent(String.self, forKey: .customerName) ?? ""
        customerPhone = try c.decodeIfPresent(String.self, forKey: .customerPhone) ?? ""
        customerAddress = try c.decodeIfPresent(String.self, forKey: .customerAddress) ?? ""
        descriptionText = try c.decodeIfPresent(String.self, forKey: .descriptionText) ?? ""
        debtAmount = try c.decodeIfPresent(Double.self, forKey: .debtAmount) ?? 0
        isPaid = try c.decodeIfPresent(Bool.self, forKey: .isPaid) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

struct InvoiceCompanySettings: Codable, Equatable {
    var name: String = "QUỐC HUY CAMERA"
    var subtitle: String = "Chuyên Lắp Đặt Camera & Hệ Thống Mạng"
    var phone: String = "0909080119"
}

final class LocalInvoiceStore: ObservableObject {
    static let shared = LocalInvoiceStore()

    @Published var invoices: [LocalInvoiceRecord] = [] {
        didSet { persistInvoices() }
    }
    @Published var products: [CatalogProduct] = [] {
        didSet { persistProducts() }
    }
    @Published var company: InvoiceCompanySettings = InvoiceCompanySettings() {
        didSet { persistCompany() }
    }
    @Published var customers: [SavedCustomer] = [] {
        didSet { persistCustomers() }
    }
    @Published var debts: [DebtRecord] = [] {
        didSet { persistDebts() }
    }

    private let invoicesKey = "ConfigScan.LocalInvoices.v1"
    private let productsKey = "ConfigScan.CatalogProducts.v2"
    private let customersKey = "ConfigScan.SavedCustomers.v1"
    private let debtsKey = "ConfigScan.DebtRecords.v1"
    private let companyNameKey = "ConfigScan.CompanyName"
    private let companySubtitleKey = "ConfigScan.CompanySubtitle"
    private let companyPhoneKey = "ConfigScan.CompanyPhone"

    private init() {
        loadCompany()
        loadProducts()
        loadInvoices()
        loadCustomers()
        loadDebts()
    }

    func loadCompany() {
        let d = UserDefaults.standard
        company = InvoiceCompanySettings(
            name: d.string(forKey: companyNameKey) ?? "QUỐC HUY CAMERA",
            subtitle: d.string(forKey: companySubtitleKey) ?? "Chuyên Lắp Đặt Camera & Hệ Thống Mạng",
            phone: d.string(forKey: companyPhoneKey) ?? "0909080119"
        )
    }

    private func persistCompany() {
        let d = UserDefaults.standard
        d.set(company.name, forKey: companyNameKey)
        d.set(company.subtitle, forKey: companySubtitleKey)
        d.set(company.phone, forKey: companyPhoneKey)
    }

    private func loadInvoices() {
        if let data = UserDefaults.standard.data(forKey: invoicesKey),
           let decoded = try? JSONDecoder().decode([LocalInvoiceRecord].self, from: data) {
            invoices = decoded
        }
    }

    private func persistInvoices() {
        if let data = try? JSONEncoder().encode(invoices) {
            UserDefaults.standard.set(data, forKey: invoicesKey)
        }
    }

    private func loadProducts() {
        if let data = UserDefaults.standard.data(forKey: productsKey),
           let decoded = try? JSONDecoder().decode([CatalogProduct].self, from: data),
           !decoded.isEmpty {
            products = decoded
        } else {
            products = Self.defaultExcelProducts
        }
    }

    private func persistProducts() {
        if let data = try? JSONEncoder().encode(products) {
            UserDefaults.standard.set(data, forKey: productsKey)
        }
    }

    func upsertInvoice(_ record: LocalInvoiceRecord) {
        if let idx = invoices.firstIndex(where: { $0.id == record.id }) {
            invoices[idx] = record
        } else {
            invoices.insert(record, at: 0)
        }
        saveCustomerFromInvoice(record)
    }

    func deleteInvoice(id: UUID) {
        invoices.removeAll { $0.id == id }
    }

    func saveCustomerDirect(name: String, phone: String, address: String, jobTitle: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanJob = jobTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty || !cleanPhone.isEmpty else { return }

        if let idx = customers.firstIndex(where: {
            (!cleanPhone.isEmpty && $0.phone == cleanPhone) ||
            (!cleanName.isEmpty && $0.name.caseInsensitiveCompare(cleanName) == .orderedSame)
        }) {
            customers[idx].name = cleanName.isEmpty ? customers[idx].name : cleanName
            customers[idx].phone = cleanPhone.isEmpty ? customers[idx].phone : cleanPhone
            if !cleanAddress.isEmpty { customers[idx].address = cleanAddress }
            if !cleanJob.isEmpty { customers[idx].lastJobTitle = cleanJob }
            customers[idx].updatedAt = Date()
        } else {
            customers.insert(
                SavedCustomer(
                    name: cleanName.isEmpty ? "Khách lẻ" : cleanName,
                    phone: cleanPhone,
                    address: cleanAddress,
                    lastJobTitle: cleanJob
                ),
                at: 0
            )
        }
    }

    private func saveCustomerFromInvoice(_ record: LocalInvoiceRecord) {
        saveCustomerDirect(
            name: record.customerName,
            phone: record.customerPhone,
            address: record.customerAddress,
            jobTitle: record.jobTitle
        )
    }

    func deleteCustomer(id: UUID) {
        customers.removeAll { $0.id == id }
    }

    func upsertDebt(_ debt: DebtRecord) {
        if let idx = debts.firstIndex(where: { $0.id == debt.id }) {
            debts[idx] = debt
        } else {
            debts.insert(debt, at: 0)
        }
    }

    func deleteDebt(id: UUID) {
        debts.removeAll { $0.id == id }
    }

    func toggleDebtPaid(id: UUID) {
        if let idx = debts.firstIndex(where: { $0.id == id }) {
            debts[idx].isPaid.toggle()
        }
    }

    private func loadCustomers() {
        if let data = UserDefaults.standard.data(forKey: customersKey),
           let decoded = try? JSONDecoder().decode([SavedCustomer].self, from: data) {
            customers = decoded
        }
    }

    private func persistCustomers() {
        if let data = try? JSONEncoder().encode(customers) {
            UserDefaults.standard.set(data, forKey: customersKey)
        }
    }

    private func loadDebts() {
        if let data = UserDefaults.standard.data(forKey: debtsKey),
           let decoded = try? JSONDecoder().decode([DebtRecord].self, from: data) {
            debts = decoded
        }
    }

    private func persistDebts() {
        if let data = try? JSONEncoder().encode(debts) {
            UserDefaults.standard.set(data, forKey: debtsKey)
        }
    }

    static func formatCurrency(_ value: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: value)) ?? "\(Int(value))"
    }

    static func numberToVietnameseWords(_ amount: Int) -> String {
        if amount <= 0 { return "Không đồng." }
        let digits = ["không", "một", "hai", "ba", "bốn", "năm", "sáu", "bảy", "tám", "chín"]
        let units = ["", "nghìn", "triệu", "tỷ"]

        func readThreeDigits(_ n: Int, showZeroHundred: Bool) -> String {
            let tram = n / 100
            let chuc = (n % 100) / 10
            let donvi = n % 10
            var parts: [String] = []
            if tram > 0 || showZeroHundred {
                parts.append("\(digits[tram]) trăm")
            }
            if chuc > 1 {
                parts.append("\(digits[chuc]) mươi")
                if donvi == 1 { parts.append("mốt") }
                else if donvi == 5 { parts.append("lăm") }
                else if donvi > 0 { parts.append(digits[donvi]) }
            } else if chuc == 1 {
                parts.append("mười")
                if donvi == 5 { parts.append("lăm") }
                else if donvi > 0 { parts.append(digits[donvi]) }
            } else if donvi > 0 {
                if tram > 0 || showZeroHundred { parts.append("lẻ") }
                parts.append(digits[donvi])
            }
            return parts.joined(separator: " ")
        }

        var num = amount
        var groups: [Int] = []
        while num > 0 {
            groups.append(num % 1000)
            num /= 1000
        }

        var words: [String] = []
        for i in stride(from: groups.count - 1, through: 0, by: -1) {
            let g = groups[i]
            if g == 0 { continue }
            let showZero = i < groups.count - 1
            let text = readThreeDigits(g, showZeroHundred: showZero)
            let unit = i < units.count ? units[i] : ""
            words.append(unit.isEmpty ? text : "\(text) \(unit)")
        }
        let joined = words.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        let cap = joined.prefix(1).uppercased() + joined.dropFirst()
        return "\(cap) đồng chẵn."
    }

    // Toàn bộ 86 sản phẩm từ file Excel/CSV đính kèm
    static let defaultExcelProducts: [CatalogProduct] = [
        CatalogProduct(name: "Camera Imou A22EP", descriptionText: "Camera WiFi trong nhà Ranger 2 2MP, quay quét 360 độ, đàm thoại 2 chiều, hồng ngoại, phát hiện chuyển động", unit: "Con", price: 1200000),
        CatalogProduct(name: "Camera Imou A32EP-L", descriptionText: "Camera WiFi trong nhà Ranger 2 3MP, quay quét 360 độ, đàm thoại 2 chiều, theo dõi chuyển động", unit: "Con", price: 1200000),
        CatalogProduct(name: "Camera Imou A42P-L", descriptionText: "Camera WiFi trong nhà Ranger 2 4MP, quay quét 360 độ, đàm thoại 2 chiều", unit: "Con", price: 750000),
        CatalogProduct(name: "Camera Imou A52P", descriptionText: "Camera WiFi trong nhà Ranger 2 5MP, quay quét 360 độ, đàm thoại 2 chiều", unit: "Con", price: 850000),
        CatalogProduct(name: "Camera Imou Ranger 2 Pro 3MP", descriptionText: "Camera WiFi trong nhà quay quét 360 độ, 3MP, đàm thoại 2 chiều, phát hiện người", unit: "Con", price: 750000),
        CatalogProduct(name: "Camera Imou Ranger 2 Pro 5MP", descriptionText: "Camera WiFi trong nhà quay quét 360 độ, 5MP, đàm thoại 2 chiều, phát hiện người", unit: "Con", price: 950000),
        CatalogProduct(name: "Camera Imou Cue 2E C22SP", descriptionText: "Camera WiFi trong nhà 2MP, góc nhìn cố định, đàm thoại 2 chiều, phát hiện chuyển động", unit: "Con", price: 450000),
        CatalogProduct(name: "Camera Imou Cue C32SP", descriptionText: "Camera WiFi trong nhà 3MP, góc nhìn cố định, đàm thoại 2 chiều", unit: "Con", price: 550000),
        CatalogProduct(name: "Camera Imou Bullet 2C F22P", descriptionText: "Camera WiFi thân trụ ngoài trời 2MP, hồng ngoại, chống bụi nước, phát hiện chuyển động", unit: "Con", price: 750000),
        CatalogProduct(name: "Camera Imou Bullet 2C F32P", descriptionText: "Camera WiFi thân trụ ngoài trời 3MP, hồng ngoại, phát hiện người, chống nước", unit: "Con", price: 850000),
        CatalogProduct(name: "Camera Imou Bullet 2C F52P", descriptionText: "Camera WiFi thân trụ ngoài trời 5MP, hồng ngoại, phát hiện người, chống nước", unit: "Con", price: 1050000),
        CatalogProduct(name: "Camera Imou Bullet 3 S3EP 3MP", descriptionText: "Camera WiFi ngoài trời 3MP, Full Color, đèn trợ sáng, phát hiện người", unit: "Con", price: 1100000),
        CatalogProduct(name: "Camera Imou Bullet 3 S3EP 5MP", descriptionText: "Camera WiFi ngoài trời 5MP, Full Color, đèn trợ sáng, phát hiện người", unit: "Con", price: 1300000),
        CatalogProduct(name: "Camera Imou Cruiser S31FEP", descriptionText: "Camera WiFi ngoài trời quay quét 360 độ 3MP, đàm thoại 2 chiều, cảnh báo chủ động", unit: "Con", price: 1150000),
        CatalogProduct(name: "Camera Imou Cruiser SE+ S41FEP", descriptionText: "Camera WiFi ngoài trời quay quét 360 độ 4MP, Full Color, đàm thoại 2 chiều", unit: "Con", price: 1350000),
        CatalogProduct(name: "Camera Imou Cruiser SE+ S51FEP", descriptionText: "Camera WiFi ngoài trời quay quét 360 độ 5MP, Full Color, đàm thoại 2 chiều", unit: "Con", price: 1500000),
        CatalogProduct(name: "Camera Imou Cruiser 2C S7CP", descriptionText: "Camera WiFi ngoài trời quay quét 360 độ, 3MP, đàm thoại 2 chiều, cảnh báo chủ động", unit: "Con", price: 1250000),
        CatalogProduct(name: "Camera Imou Cruiser Dual S7XP", descriptionText: "Camera WiFi ngoài trời 2 ống kính, góc rộng kết hợp quay quét, độ phân giải tùy phiên bản", unit: "Con", price: 1850000),
        CatalogProduct(name: "Camera Imou Ranger Dual S2XP", descriptionText: "Camera WiFi trong nhà 2 ống kính, quan sát góc rộng và quay quét, đàm thoại 2 chiều", unit: "Con", price: 1450000),
        CatalogProduct(name: "Camera Imou Cruiser 4G K7FP", descriptionText: "Camera ngoài trời quay quét 360 độ dùng SIM 4G, phù hợp nơi không có WiFi", unit: "Con", price: 1900000),
        CatalogProduct(name: "Camera Imou Cell 3C", descriptionText: "Camera pin không dây ngoài trời, kết nối WiFi, phù hợp vị trí khó kéo nguồn", unit: "Con", price: 1800000),
        CatalogProduct(name: "Camera Imou AOV PT", descriptionText: "Camera quay quét ngoài trời hỗ trợ ghi hình AOV, phiên bản WiFi/4G tùy mã", unit: "Con", price: 2300000),
        CatalogProduct(name: "Camera Dahua HAC-HFW1200T", descriptionText: "Camera HDCVI thân trụ 2MP, hồng ngoại, vỏ ngoài trời, chuẩn tín hiệu CVI", unit: "Con", price: 650000),
        CatalogProduct(name: "Camera Dahua HAC-HFW1230T", descriptionText: "Camera HDCVI thân trụ 2MP, hồng ngoại, dòng phổ thông, phù hợp lắp ngoài trời", unit: "Con", price: 750000),
        CatalogProduct(name: "Camera Dahua HAC-HDW1200T", descriptionText: "Camera HDCVI dome bán cầu 2MP, hồng ngoại, lắp trong nhà hoặc mái hiên", unit: "Con", price: 650000),
        CatalogProduct(name: "Camera Dahua HAC-HDW1230T", descriptionText: "Camera HDCVI dome 2MP, hồng ngoại, vỏ kim loại tùy phiên bản", unit: "Con", price: 750000),
        CatalogProduct(name: "Camera Dahua HAC-HFW1500T", descriptionText: "Camera HDCVI thân trụ 5MP, hồng ngoại, quan sát ngoài trời", unit: "Con", price: 1150000),
        CatalogProduct(name: "Camera Dahua HAC-HDW1500T", descriptionText: "Camera HDCVI dome 5MP, hồng ngoại, quan sát trong nhà", unit: "Con", price: 1100000),
        CatalogProduct(name: "Camera Dahua HAC-HFW1800T", descriptionText: "Camera HDCVI thân trụ 8MP/4K, hồng ngoại, tùy mã và phiên bản", unit: "Con", price: 1650000),
        CatalogProduct(name: "Camera Dahua IPC-HFW1230S1", descriptionText: "Camera IP thân trụ 2MP, hồng ngoại, chuẩn nén H.265, hỗ trợ PoE tùy phiên bản", unit: "Con", price: 1050000),
        CatalogProduct(name: "Camera Dahua IPC-HDW1230T1", descriptionText: "Camera IP dome 2MP, hồng ngoại, chuẩn nén H.265, hỗ trợ PoE tùy phiên bản", unit: "Con", price: 1050000),
        CatalogProduct(name: "Camera Dahua IPC-HFW1431S1", descriptionText: "Camera IP thân trụ 4MP, hồng ngoại, chống nước, hỗ trợ PoE tùy phiên bản", unit: "Con", price: 1450000),
        CatalogProduct(name: "Camera Dahua IPC-HDW1431T1", descriptionText: "Camera IP dome 4MP, hồng ngoại, hỗ trợ PoE tùy phiên bản", unit: "Con", price: 1450000),
        CatalogProduct(name: "Camera Dahua IPC-HFW2431T-AS", descriptionText: "Camera IP thân trụ 4MP, Starlight, mic tích hợp tùy phiên bản, PoE", unit: "Con", price: 1950000),
        CatalogProduct(name: "Camera Dahua IPC-HDW2431T-AS", descriptionText: "Camera IP dome 4MP, Starlight, mic tích hợp tùy phiên bản, PoE", unit: "Con", price: 1950000),
        CatalogProduct(name: "Camera Dahua IPC-HFW2831T-AS", descriptionText: "Camera IP thân trụ 8MP/4K, Starlight, hồng ngoại, PoE tùy phiên bản", unit: "Con", price: 2850000),
        CatalogProduct(name: "Camera Dahua IPC-HDW2831T-AS", descriptionText: "Camera IP dome 8MP/4K, Starlight, hồng ngoại, PoE tùy phiên bản", unit: "Con", price: 2850000),
        CatalogProduct(name: "Camera Dahua Full Color 2MP", descriptionText: "Camera IP/HDCVI 2MP có màu ban đêm, đèn trợ sáng, chọn đúng mã theo hệ thống", unit: "Con", price: 1250000),
        CatalogProduct(name: "Camera Dahua Full Color 4MP", descriptionText: "Camera IP/HDCVI 4MP có màu ban đêm, đèn trợ sáng, chọn đúng mã theo hệ thống", unit: "Con", price: 1850000),
        CatalogProduct(name: "Camera Dahua PTZ 2MP", descriptionText: "Camera Speed Dome quay quét, zoom quang tùy model, dùng cho khu vực rộng", unit: "Con", price: 5500000),
        CatalogProduct(name: "Đầu ghi Dahua XVR 4 kênh", descriptionText: "Đầu ghi HDCVI 4 kênh, hỗ trợ camera analog đa chuẩn, ổ cứng SATA", unit: "Cái", price: 1250000),
        CatalogProduct(name: "Đầu ghi Dahua XVR 8 kênh", descriptionText: "Đầu ghi HDCVI 8 kênh, hỗ trợ camera đa chuẩn, ổ cứng SATA", unit: "Cái", price: 1850000),
        CatalogProduct(name: "Đầu ghi Dahua XVR 16 kênh", descriptionText: "Đầu ghi HDCVI 16 kênh, hỗ trợ camera đa chuẩn, ổ cứng SATA", unit: "Cái", price: 2850000),
        CatalogProduct(name: "Đầu ghi Dahua XVR 32 kênh", descriptionText: "Đầu ghi HDCVI 32 kênh, quản lý hệ thống nhiều camera", unit: "Cái", price: 5500000),
        CatalogProduct(name: "Đầu ghi Dahua NVR 4 kênh", descriptionText: "Đầu ghi IP 4 kênh, hỗ trợ camera IP, ổ cứng SATA, xem từ xa", unit: "Cái", price: 1650000),
        CatalogProduct(name: "Đầu ghi Dahua NVR 8 kênh", descriptionText: "Đầu ghi IP 8 kênh, hỗ trợ camera IP, ổ cứng SATA", unit: "Cái", price: 2250000),
        CatalogProduct(name: "Đầu ghi Dahua NVR 16 kênh", descriptionText: "Đầu ghi IP 16 kênh, hỗ trợ camera IP, ổ cứng SATA", unit: "Cái", price: 3500000),
        CatalogProduct(name: "Đầu ghi Imou NVR 4 kênh", descriptionText: "Đầu ghi mạng 4 kênh, quản lý camera IP tương thích, hỗ trợ ổ cứng", unit: "Cái", price: 1800000),
        CatalogProduct(name: "Đầu ghi Imou NVR 8 kênh", descriptionText: "Đầu ghi mạng 8 kênh, quản lý camera IP tương thích, hỗ trợ ổ cứng", unit: "Cái", price: 2600000),
        CatalogProduct(name: "Ổ cứng camera 1TB", descriptionText: "Ổ cứng chuyên dụng giám sát 24/7, dòng WD Purple hoặc Seagate SkyHawk", unit: "Cái", price: 1450000),
        CatalogProduct(name: "Ổ cứng camera 2TB", descriptionText: "Ổ cứng chuyên dụng giám sát 24/7, dòng WD Purple hoặc Seagate SkyHawk", unit: "Cái", price: 1850000),
        CatalogProduct(name: "Ổ cứng camera 4TB", descriptionText: "Ổ cứng chuyên dụng giám sát 24/7, dòng WD Purple hoặc Seagate SkyHawk", unit: "Cái", price: 3200000),
        CatalogProduct(name: "Thẻ nhớ MicroSD 64GB", descriptionText: "Thẻ nhớ dùng cho camera WiFi, nên chọn loại High Endurance chuyên ghi hình", unit: "Cái", price: 150000),
        CatalogProduct(name: "Thẻ nhớ MicroSD 128GB", descriptionText: "Thẻ nhớ dùng cho camera WiFi, nên chọn loại High Endurance chuyên ghi hình", unit: "Cái", price: 260000),
        CatalogProduct(name: "Thẻ nhớ MicroSD 256GB", descriptionText: "Thẻ nhớ dùng cho camera WiFi, nên chọn loại High Endurance chuyên ghi hình", unit: "Cái", price: 450000),
        CatalogProduct(name: "Switch PoE 4 port", descriptionText: "Switch mạng cấp nguồn PoE cho camera IP, công suất tùy model", unit: "Cái", price: 650000),
        CatalogProduct(name: "Switch PoE 8 port", descriptionText: "Switch mạng 8 cổng PoE, dùng cấp nguồn và kết nối camera IP", unit: "Cái", price: 1150000),
        CatalogProduct(name: "Switch PoE 16 port", descriptionText: "Switch mạng 16 cổng PoE, dùng cho hệ thống nhiều camera IP", unit: "Cái", price: 2600000),
        CatalogProduct(name: "Switch mạng 5 port", descriptionText: "Switch LAN 5 cổng 10/100 hoặc Gigabit, không cấp nguồn PoE", unit: "Cái", price: 180000),
        CatalogProduct(name: "Switch mạng 8 port", descriptionText: "Switch LAN 8 cổng 10/100 hoặc Gigabit, không cấp nguồn PoE", unit: "Cái", price: 280000),
        CatalogProduct(name: "Bộ chia PoE Splitter", descriptionText: "Bộ tách nguồn và dữ liệu PoE thành LAN và nguồn DC, kiểm tra điện áp đầu ra", unit: "Bộ", price: 90000),
        CatalogProduct(name: "PoE Injector", descriptionText: "Bộ cấp nguồn PoE đơn cho camera IP, chọn chuẩn 802.3af/at phù hợp", unit: "Cái", price: 180000),
        CatalogProduct(name: "Dây Camera", descriptionText: "Dây đồng trục liền nguồn hoặc dây camera có cường lực, dùng kéo tín hiệu và nguồn", unit: "Mét", price: 8000),
        CatalogProduct(name: "Cáp mạng CAT5E", descriptionText: "Cáp mạng CAT5E 4 đôi, dùng cho camera IP hoặc đi dây mạng", unit: "Mét", price: 6500),
        CatalogProduct(name: "Cáp mạng CAT6", descriptionText: "Cáp mạng CAT6 4 đôi, dùng cho camera IP và đường truyền mạng", unit: "Mét", price: 9500),
        CatalogProduct(name: "Dây điện đôi 2x0.75", descriptionText: "Dây điện đôi cấp nguồn camera, tiết diện 0.75mm²", unit: "Mét", price: 7000),
        CatalogProduct(name: "Ống ruột gà D16", descriptionText: "Ống luồn dây điện ruột gà PVC bảo vệ dây camera", unit: "Mét", price: 4000),
        CatalogProduct(name: "Ống PVC D20", descriptionText: "Ống nhựa PVC luồn và bảo vệ dây camera", unit: "Mét", price: 7000),
        CatalogProduct(name: "Balun camera HD", descriptionText: "Bộ chuyển đổi tín hiệu video HD qua cáp mạng, dùng cho HDCVI/TVI/AHD tương thích", unit: "Cặp", price: 35000),
        CatalogProduct(name: "Balun camera HD loại tốt", descriptionText: "Bộ balun HD chống nhiễu, lõi đồng, hỗ trợ độ phân giải tùy loại", unit: "Cặp", price: 60000),
        CatalogProduct(name: "Jack BNC", descriptionText: "Đầu jack BNC bấm/siết cho dây đồng trục camera", unit: "Cái", price: 5000),
        CatalogProduct(name: "Jack nguồn DC", descriptionText: "Đầu jack nguồn DC 5.5mm đực/cái cho camera", unit: "Cái", price: 5000),
        CatalogProduct(name: "Jack RJ45", descriptionText: "Đầu mạng RJ45 dùng bấm cáp CAT5E/CAT6", unit: "Cái", price: 1500),
        CatalogProduct(name: "Hộp kỹ thuật camera", descriptionText: "Hộp nhựa chống nước che mối nối dây và nguồn camera", unit: "Cái", price: 35000),
        CatalogProduct(name: "Đế camera", descriptionText: "Đế/ hộp chân đế lắp camera, che dây và mối nối", unit: "Cái", price: 45000),
        CatalogProduct(name: "Nguồn Camera 12V 2A", descriptionText: "Adapter nguồn 12V-2A cho camera WiFi/IP hoặc camera analog phù hợp", unit: "Cái", price: 90000),
        CatalogProduct(name: "Nguồn Camera 12V 1A", descriptionText: "Adapter nguồn 12V-1A cho camera công suất thấp, kiểm tra yêu cầu thiết bị", unit: "Cái", price: 65000),
        CatalogProduct(name: "Nguồn Camera 12V 5A", descriptionText: "Nguồn tổng 12V-5A cấp nhiều camera, cần tính tổng dòng tải", unit: "Cái", price: 180000),
        CatalogProduct(name: "Nguồn NVR 12V 3A", descriptionText: "Adapter nguồn 12V-3A cho đầu ghi hoặc thiết bị phù hợp thông số", unit: "Cái", price: 120000),
        CatalogProduct(name: "Nguồn NVR 12V 5A", descriptionText: "Adapter nguồn 12V-5A cho đầu ghi, kiểm tra đúng điện áp và jack", unit: "Cái", price: 180000),
        CatalogProduct(name: "Hộp nguồn tổng 12V", descriptionText: "Hộp nguồn tập trung nhiều ngõ ra 12V, dùng cấp nguồn hệ thống camera", unit: "Cái", price: 450000),
        CatalogProduct(name: "UPS mini 12V", descriptionText: "Bộ lưu điện DC dự phòng cho modem/router/camera, dung lượng tùy loại", unit: "Cái", price: 450000),
        CatalogProduct(name: "Chân đế camera chữ L", descriptionText: "Pát sắt/kim loại chữ L để cố định camera lên tường hoặc cột", unit: "Cái", price: 45000),
        CatalogProduct(name: "Dây rút nhựa", descriptionText: "Dây thít nhựa bó gọn dây camera và dây điện", unit: "Bịch", price: 20000),
        CatalogProduct(name: "Băng keo điện", descriptionText: "Băng keo cách điện dùng quấn mối nối dây", unit: "Cuộn", price: 10000),
        CatalogProduct(name: "Vít nở + vít", descriptionText: "Bộ vít và tắc kê cố định chân đế camera", unit: "Bộ", price: 5000),
        CatalogProduct(name: "Tủ rack mini", descriptionText: "Tủ kỹ thuật treo tường để đầu ghi, switch và phụ kiện", unit: "Cái", price: 650000)
    ]
}
