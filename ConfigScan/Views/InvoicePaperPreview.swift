import SwiftUI
import UIKit

/// Mẫu xuất hình ảnh Phiếu Thu / Hóa Đơn giống 100% thiết kế mẫu đính kèm + bổ sung SĐT công ty & Mô tả hạng mục
struct LocalInvoicePaperView: View {
    let record: LocalInvoiceRecord
    let company: InvoiceCompanySettings

    private let navyColor = Color(red: 27/255, green: 54/255, blue: 93/255)
    private let lightBg = Color(red: 244/255, green: 247/255, blue: 250/255)
    private let totalBg = Color(red: 229/255, green: 235/255, blue: 242/255)
    private let borderGray = Color(red: 215/255, green: 222/255, blue: 230/255)

    private var dateString: String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.day, .month, .year], from: record.date)
        return "Ngày \(comps.day ?? 1) tháng \(comps.month ?? 1) năm \(comps.year ?? 2026)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header Công ty + SĐT
            VStack(alignment: .leading, spacing: 3) {
                Text(company.name.isEmpty ? "QUỐC HUY CAMERA" : company.name.uppercased())
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(navyColor)

                if !company.subtitle.isEmpty {
                    Text(company.subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(.gray)
                }

                if !company.phone.isEmpty {
                    Text("SĐT / Hotline: \(company.phone)")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(navyColor.opacity(0.85))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 22)

            Rectangle()
                .fill(navyColor)
                .frame(height: 1.5)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 16)

            // Tiêu đề PHIẾU THU / HÓA ĐƠN
            VStack(spacing: 4) {
                Text(record.documentType.rawValue)
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundColor(navyColor)

                Text(dateString)
                    .font(.system(size: 11, design: .default).italic())
                    .foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 16)

            // Khung thông tin khách hàng
            HStack(spacing: 0) {
                Rectangle()
                    .fill(navyColor)
                    .frame(width: 4)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top) {
                        Text("Tên khách hàng:")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(navyColor)
                            .frame(width: 108, alignment: .leading)
                        Text(record.customerName.isEmpty ? "Khách lẻ" : record.customerName)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                        if !record.customerPhone.isEmpty {
                            Text(" • SĐT: \(record.customerPhone)")
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                        }
                        Spacer(minLength: 0)
                    }

                    if !record.customerAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        HStack(alignment: .top) {
                            Text("Địa chỉ:")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(navyColor)
                                .frame(width: 108, alignment: .leading)
                            Text(record.customerAddress)
                                .font(.system(size: 10.5))
                                .foregroundColor(.black)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }

                    HStack(alignment: .top) {
                        Text("Nội dung công việc:")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(navyColor)
                            .frame(width: 108, alignment: .leading)
                        Text(record.jobTitle.isEmpty ? "Lắp đặt & cấu hình hệ thống Camera" : record.jobTitle)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.black)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(lightBg)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(borderGray, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .padding(.horizontal, 20)
            .padding(.bottom, 16)

            // Bảng hạng mục
            VStack(spacing: 0) {
                // Header bảng
                HStack(spacing: 0) {
                    Text("STT")
                        .frame(width: 28, alignment: .center)
                    Text("HẠNG MỤC / NỘI DUNG")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 4)
                    Text("SỐ LƯỢNG")
                        .frame(width: 64, alignment: .center)
                    Text("ĐƠN GIÁ (Đ)")
                        .frame(width: 72, alignment: .trailing)
                    Text("THÀNH TIỀN\n(Đ)")
                        .multilineTextAlignment(.trailing)
                        .frame(width: 76, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 9)
                .background(navyColor)

                // Các dòng sản phẩm + Mô tả
                ForEach(Array(record.items.enumerated()), id: \.element.id) { idx, item in
                    HStack(alignment: .top, spacing: 0) {
                        Text("\(idx + 1)")
                            .frame(width: 28, alignment: .center)
                            .foregroundColor(.gray)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.black)
                                .fixedSize(horizontal: false, vertical: true)
                            if !item.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(item.descriptionText)
                                    .font(.system(size: 8.5))
                                    .foregroundColor(.gray)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 4)

                        Text("\(item.quantity) \(item.unit.lowercased())")
                            .frame(width: 64, alignment: .center)
                            .foregroundColor(.black)

                        Text(LocalInvoiceStore.formatCurrency(item.price))
                            .frame(width: 72, alignment: .trailing)
                            .foregroundColor(.black)

                        Text(LocalInvoiceStore.formatCurrency(item.total))
                            .fontWeight(.bold)
                            .frame(width: 76, alignment: .trailing)
                            .foregroundColor(.black)
                    }
                    .font(.system(size: 10))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .background(idx % 2 == 0 ? Color.white : Color(red: 250/255, green: 251/255, blue: 253/255))

                    Rectangle()
                        .fill(borderGray.opacity(0.6))
                        .frame(height: 0.6)
                }

                // Dòng TỔNG CỘNG
                HStack(spacing: 0) {
                    Spacer()
                    Text("TỔNG CỘNG:")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(navyColor)
                        .padding(.trailing, 14)
                    Text("\(LocalInvoiceStore.formatCurrency(record.totalAmount)) đ")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(Color(red: 211/255, green: 47/255, blue: 47/255))
                        .frame(width: 96, alignment: .trailing)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(totalBg)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(borderGray, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            // Số tiền bằng chữ
            HStack(alignment: .top, spacing: 4) {
                Text("Số tiền bằng chữ:")
                    .font(.system(size: 10.5, weight: .bold).italic())
                    .foregroundColor(.black)
                Text(LocalInvoiceStore.numberToVietnameseWords(Int(record.totalAmount)))
                    .font(.system(size: 10.5).italic())
                    .foregroundColor(.black.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            // Ghi chú ưu đãi & bảo hành phía dưới
            let trimmedNotes = record.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedNotes.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ghi chú:")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(navyColor)
                    ForEach(trimmedNotes.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, id: \.self) { line in
                        Text("• \(line.trimmingCharacters(in: .whitespaces))")
                            .font(.system(size: 9.5))
                            .foregroundColor(.black.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(lightBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(borderGray, lineWidth: 0.8)
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }

            // Chữ ký 2 bên
            HStack(alignment: .top) {
                VStack(spacing: 4) {
                    Text("Khách hàng")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.black)
                    Text("(Ký, ghi rõ họ tên)")
                        .font(.system(size: 9.5).italic())
                        .foregroundColor(.gray)
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 4) {
                    Text("Người lập phiếu")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.black)
                    Text("(Ký, ghi rõ họ tên)")
                        .font(.system(size: 9.5).italic())
                        .foregroundColor(.gray)
                    Text(company.name.isEmpty ? "Quốc Huy Camera" : company.name)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(navyColor)
                        .padding(.top, 4)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .frame(width: 440)
        .background(Color.white)
    }

    @MainActor
    func renderUIImage() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 3.0
        return renderer.uiImage
    }
}
