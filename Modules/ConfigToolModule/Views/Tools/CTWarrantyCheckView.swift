import Foundation
import SwiftUI

struct CTWarrantyResultItem: Identifiable {
    let id = UUID()
    let supplier: String
    let productCode: String
    let productName: String
    let serialNumber: String
    let exportDate: String
    let warrantyMonths: String
    let expireDate: String
    let remainingDays: Int?
    let dealer: String
    let warehouse: String
    let isValid: Bool
    let isProductOnly: Bool
}

final class CTWarrantyClient {
    static let shared = CTWarrantyClient()
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 8.0
        config.timeoutIntervalForResource = 8.0
        self.session = URLSession(configuration: config)
    }

    func checkWarranty(sn: String) async -> [CTWarrantyResultItem] {
        let cleanSn = sn.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanSn.isEmpty else { return [] }

        return await withCheckedContinuation { continuation in
            let group = DispatchGroup()
            var results: [CTWarrantyResultItem] = []
            let lock = NSLock()

            group.enter()
            queryDSS(sn: cleanSn) { items in
                lock.lock(); results.append(contentsOf: items); lock.unlock(); group.leave()
            }
            group.enter()
            queryKbt(sn: cleanSn) { items in
                lock.lock(); results.append(contentsOf: items); lock.unlock(); group.leave()
            }
            group.enter()
            queryVinago(sn: cleanSn) { items in
                lock.lock(); results.append(contentsOf: items); lock.unlock(); group.leave()
            }
            group.enter()
            queryDahuaGlobal(sn: cleanSn) { items in
                lock.lock(); results.append(contentsOf: items); lock.unlock(); group.leave()
            }

            group.notify(queue: .main) {
                continuation.resume(returning: results)
            }
        }
    }

    private func queryDSS(sn: String, completion: @escaping ([CTWarrantyResultItem]) -> Void) {
        guard let url = URL(string: "https://app.dahua.vn:7778/Api.svc/Web/TraCuuBaoHanhTheoSeria?seria=\(sn)") else {
            completion([]); return
        }
        var req = URLRequest(url: url)
        req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        session.dataTask(with: req) { data, _, error in
            guard let data, error == nil,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let dRaw = root["d"] else {
                completion([]); return
            }
            var items: [[String: Any]] = []
            if let dStr = dRaw as? String, let dData = dStr.data(using: .utf8),
               let parsed = try? JSONSerialization.jsonObject(with: dData) as? [[String: Any]] {
                items = parsed
            } else if let parsed = dRaw as? [[String: Any]] {
                items = parsed
            }
            let out: [CTWarrantyResultItem] = items.map { it in
                let remDays = it["SoNgayBaoHanhConLai"] as? Int
                let exportDate = (it["NgayXuat"] as? String) ?? ""
                let thangBh = (it["SoThangBaoHanh"] as? Int) ?? 24
                var expireStr = ""
                let parts = exportDate.components(separatedBy: "/")
                if parts.count == 3, let d = Int(parts[0]), let m = Int(parts[1]), let y = Int(parts[2]) {
                    let totalMonths = m + thangBh
                    expireStr = String(format: "%02d/%02d/%04d", d, ((totalMonths - 1) % 12) + 1, y + (totalMonths - 1) / 12)
                }
                return CTWarrantyResultItem(
                    supplier: "DSS TECH.,JSC (Dahua Vietnam)",
                    productCode: (it["MaHangHoa"] as? String) ?? "",
                    productName: (it["TenHangHoa"] as? String) ?? "Camera IPC Dahua/Imou",
                    serialNumber: (it["SoSeria"] as? String) ?? sn,
                    exportDate: exportDate,
                    warrantyMonths: "\(thangBh) tháng",
                    expireDate: expireStr,
                    remainingDays: remDays,
                    dealer: ((it["TenMD"] as? String) ?? "").replacingOccurrences(of: "Cng Ty", with: "Công Ty"),
                    warehouse: ((it["TenKho"] as? String) ?? "").replacingOccurrences(of: "Kho hng", with: "Kho hàng"),
                    isValid: (remDays ?? -1) > 0,
                    isProductOnly: false
                )
            }
            completion(out)
        }.resume()
    }

    private func queryDahuaGlobal(sn: String, completion: @escaping ([CTWarrantyResultItem]) -> Void) {
        guard let url = URL(string: "https://supportapi.dahuasecurity.com/support/api/doc/docOverseasProduct/selectInfoBtSN?serialNumber=\(sn)") else {
            completion([]); return
        }
        var req = URLRequest(url: url)
        req.setValue("https://support.dahuasecurity.com/", forHTTPHeaderField: "Referer")
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        session.dataTask(with: req) { data, _, error in
            guard let data, error == nil,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let obj = root["data"] as? [String: Any] else {
                completion([]); return
            }
            let inModel = (obj["inModel"] as? String) ?? ""
            let prodName = (obj["prodName"] as? String) ?? ""
            if !inModel.isEmpty || !prodName.isEmpty {
                completion([CTWarrantyResultItem(
                    supplier: "Dahua Global Official Support",
                    productCode: inModel,
                    productName: prodName.isEmpty ? "Thiết bị Dahua / Imou" : prodName,
                    serialNumber: (obj["serialNumber"] as? String) ?? sn,
                    exportDate: "",
                    warrantyMonths: "",
                    expireDate: "",
                    remainingDays: nil,
                    dealer: "Dahua Overseas",
                    warehouse: "",
                    isValid: true,
                    isProductOnly: true
                )])
                return
            }
            completion([])
        }.resume()
    }

    private func queryKbt(sn: String, completion: @escaping ([CTWarrantyResultItem]) -> Void) {
        guard let url = URL(string: "https://kabegroup.vn/kabet/online/") else { completion([]); return }
        var getReq = URLRequest(url: url)
        getReq.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: getReq) { [weak self] data, _, error in
            guard let self, let data, let html1 = String(data: data, encoding: .utf8), error == nil else {
                completion([]); return
            }
            var token = ""
            if let regex = try? NSRegularExpression(pattern: "name=[\"']_token[\"']\\s+value=[\"']([^\"']+)[\"']", options: .caseInsensitive),
               let m = regex.firstMatch(in: html1, range: NSRange(location: 0, length: (html1 as NSString).length)) {
                token = (html1 as NSString).substring(with: m.range(at: 1))
            }
            guard !token.isEmpty else { completion([]); return }

            var postReq = URLRequest(url: url)
            postReq.httpMethod = "POST"
            postReq.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
            postReq.setValue("https://kabegroup.vn/kabet/online/", forHTTPHeaderField: "Referer")
            postReq.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
            let escToken = token.addingPercentEncoding(withAllowedCharacters: allowed) ?? token
            let escSn = sn.addingPercentEncoding(withAllowedCharacters: allowed) ?? sn
            postReq.httpBody = "_token=\(escToken)&txtSN=\(escSn)".data(using: .utf8)

            self.session.dataTask(with: postReq) { data2, _, error2 in
                guard let data2, let html2 = String(data: data2, encoding: .utf8), error2 == nil else {
                    completion([]); return
                }
                let lower = html2.lowercased()
                if !lower.contains("không tìm thấy") && !lower.contains("khong tim thay") &&
                    (lower.contains("bảo hành") || lower.contains("serial") || lower.contains(sn.lowercased())) {
                    var expireVal = "Còn hạn bảo hành"
                    if let dRegex = try? NSRegularExpression(pattern: "(\\d{2}/\\d{2}/\\d{4}|\\d{4}-\\d{2}-\\d{2})"),
                       let dm = dRegex.firstMatch(in: html2, range: NSRange(location: 0, length: (html2 as NSString).length)) {
                        expireVal = (html2 as NSString).substring(with: dm.range(at: 1))
                    }
                    completion([CTWarrantyResultItem(
                        supplier: "KBT / KABE T DISTRIBUTION (KBVISION)",
                        productCode: "Thiết bị KBVISION / KBT",
                        productName: "Camera / Đầu ghi KBVISION",
                        serialNumber: sn,
                        exportDate: "--",
                        warrantyMonths: "--",
                        expireDate: expireVal,
                        remainingDays: nil,
                        dealer: "KBT / KBVISION Group",
                        warehouse: "Kho KBT Việt Nam",
                        isValid: true,
                        isProductOnly: false
                    )])
                    return
                }
                completion([])
            }.resume()
        }.resume()
    }

    private func queryVinago(sn: String, completion: @escaping ([CTWarrantyResultItem]) -> Void) {
        guard let url = URL(string: "https://baohanh.vinagoco.vn/?code=\(sn)") else { completion([]); return }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: req) { data, _, error in
            guard let data, let html = String(data: data, encoding: .utf8), error == nil else {
                completion([]); return
            }
            let lower = html.lowercased()
            if lower.contains(sn.lowercased()) && !lower.contains("không tìm thấy") && !lower.contains("khong tim thay") {
                var modelVal = ""
                if let mRegex = try? NSRegularExpression(pattern: "Model\\s*[:\\s]+([^\\r\\n<]+)", options: .caseInsensitive),
                   let mm = mRegex.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)) {
                    modelVal = (html as NSString).substring(with: mm.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                var expireVal = ""
                if let dRegex = try? NSRegularExpression(pattern: "(\\d{4}-\\d{2}-\\d{2}|\\d{2}/\\d{2}/\\d{4})"),
                   let dm = dRegex.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)) {
                    expireVal = (html as NSString).substring(with: dm.range(at: 1))
                }
                if !modelVal.isEmpty || !expireVal.isEmpty {
                    completion([CTWarrantyResultItem(
                        supplier: "VINAGO CO., LTD (Phân Phối Dahua/Imou)",
                        productCode: modelVal.isEmpty ? "Thiết bị Vinago" : modelVal,
                        productName: "Thiết bị phân phối Vinago",
                        serialNumber: sn,
                        exportDate: "--",
                        warrantyMonths: "--",
                        expireDate: expireVal.isEmpty ? "Còn hạn bảo hành" : expireVal,
                        remainingDays: nil,
                        dealer: "VINAGO Co., Ltd",
                        warehouse: "Kho Vinago",
                        isValid: true,
                        isProductOnly: false
                    )])
                    return
                }
            }
            completion([])
        }.resume()
    }
}

struct CTWarrantyCheckView: View {
    @Environment(\.dismiss) var dismiss
    let initialSN: String

    @State private var snInput: String = ""
    @State private var isChecking: Bool = false
    @State private var results: [CTWarrantyResultItem] = []
    @State private var hasChecked: Bool = false

    var body: some View {
        NavigationStack {
            List {
                Section("Tra cứu bảo hành (4 Nhà phân phối)") {
                    TextField("Nhập số Serial (SN)", text: $snInput)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    Button {
                        runCheck()
                    } label: {
                        HStack {
                            Spacer()
                            if isChecking { ProgressView() }
                            Text(isChecking ? "Đang tra cứu 4 NPP..." : "Kiểm tra bảo hành")
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(isChecking || snInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if hasChecked && !isChecking {
                    if results.isEmpty {
                        Section("Kết quả") {
                            Text("Không tìm thấy thông tin bảo hành cho SN \(snInput) trên 4 nhà phân phối (DSS, KBT, Vinago, Dahua Global).")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    } else {
                        Section("Kết quả (\(results.count))") {
                            ForEach(results) { item in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(item.supplier)
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(DoLynkTheme.primaryBlue)
                                        Spacer()
                                        Text(item.isProductOnly ? "Chính hãng" : (item.isValid ? "Còn BH" : "Hết BH"))
                                            .font(.caption.bold())
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(item.isValid ? Color.green : Color.red)
                                            .cornerRadius(6)
                                    }
                                    if !item.productCode.isEmpty {
                                        Text("Mã SP: \(item.productCode) • \(item.productName)")
                                            .font(.system(size: 13, weight: .medium))
                                    }
                                    Text("SN: \(item.serialNumber)")
                                        .font(.system(size: 12, design: .monospaced))
                                    if !item.exportDate.isEmpty {
                                        Text("Ngày xuất: \(item.exportDate) • Thời hạn: \(item.warrantyMonths)")
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                    if !item.expireDate.isEmpty {
                                        Text("Hết hạn: \(item.expireDate)" + (item.remainingDays != nil ? " (còn \(item.remainingDays!) ngày)" : ""))
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(item.isValid ? .green : .red)
                                    }
                                    if !item.dealer.isEmpty {
                                        Text("Đại lý/Kho: \(item.dealer) \(item.warehouse)")
                                            .font(.system(size: 11))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Check Bảo Hành")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .onAppear {
                snInput = initialSN
                if !snInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasChecked {
                    runCheck()
                }
            }
        }
    }

    private func runCheck() {
        isChecking = true
        hasChecked = false
        Task {
            let res = await CTWarrantyClient.shared.checkWarranty(sn: snInput)
            await MainActor.run {
                self.results = res
                self.isChecking = false
                self.hasChecked = true
            }
        }
    }
}
