# HƯỚNG DẪN SỬ DỤNG & KHẮC PHỤC LỖI CONFIGSCAN (iOS / Android / Google Apps Script)

Tài liệu tổng hợp ngắn gọn cách cài đặt, cập nhật Google Apps Script (`code.gs`) và xử lý toàn bộ các lỗi thường gặp.

---

## 1. Cập Nhật `code.gs` Lên Google Apps Script (Tránh Lỗi `Action khong hop le`)

> **Lỗi thường gặp:** App báo `Action khong hop le: deleteInstallation` dù đã dán code mới và bấm Lưu.  
> **Nguyên nhân:** Bấm nhầm **Triển khai mới (New deployment)** làm đổi link `/exec`, hoặc quên chọn **Phiên bản mới (New version)** khi chỉnh sửa bản triển khai cũ.

### Cách làm đúng để giữ nguyên link `/exec` đang chạy trong App & Web Netlify:
1. Mở Google Sheets **`Bao_Hanh`** → menu **Tiện ích mở rộng (Extensions)** → **Apps Script**.
2. Dán toàn bộ nội dung file `D:\Bao Hanh\code.gs` vào `Code.gs` → bấm **Lưu (Ctrl+S)**.
3. Bấm **Triển khai (Deploy)** → chọn **Quản lý các bản triển khai (Manage deployments)**.
4. Tìm đúng bản triển khai đang hoạt động (link kết thúc bằng `...QOBsmgwO4l/exec`) → bấm biểu tượng **Cây bút (Chỉnh sửa)**.
5. Ở mục **Phiên bản (Version)**, bắt buộc chọn **Phiên bản mới (New version)**.
6. Đảm bảo quyền truy cập là **Bất kỳ ai (Anyone)** → bấm **Triển khai (Deploy)**.

---

## 2. Quét IP & Lưu Danh Sách Camera (Tab Imou Scan)

- **Phân biệt Imou & Dahua:** App tự ưu tiên nhận diện Imou trước rồi mới đến Dahua để tránh nhận nhầm.
- **Lưu danh sách (`Lưu DS`):** Nút **`Lưu DS`** nằm ngay trong từng thẻ lần quét (Lần quét #1, #2...).
  - Chỉ lưu các IP **có số SN** (phân biệt rõ Imou / Dahua), bỏ qua router và các IP không có SN.
  - Tự động định vị GPS khi mở form lưu.
  - **Không lưu hình ảnh** lên Google Drive để tiết kiệm dung lượng Google.
- **Tìm kiếm danh sách (`Tìm DS`):** Hỗ trợ tìm theo tên khách hàng, số SN, IP, MAC và lọc theo khoảng cách GPS gần đúng (`< 200m`, `< 1km`, `< 5km`, `Gần nhất`).

---

## 3. Lắp Đặt / Tìm Kiếm & Tạo Mới (Tab Hóa Đơn)

- **Phân biệt hiển thị tự động:**
  - **Khách hàng lắp đặt:** Giữ nguyên giao diện bảo hành, lập hóa đơn, xem ảnh (1–4 ảnh). **Không có nút Xóa** để tránh mất dữ liệu khách hàng.
  - **Danh sách Quét IP:** Hiển thị riêng tên khách, địa chỉ, SĐT, tổng số camera (**Imou / Dahua**), danh sách IP + SN + hãng, chỉ giữ lại nút **`Sửa`** (Admin), **`Bản đồ`** và **`Xóa`** (có xác nhận). Chạm vào thẻ để mở form chi tiết đầy đủ.
- **Tạo mới / Sửa lắp đặt:**
  - Có nút **`Quét SN`** ngay cạnh ô `Số SN thiết bị *` để quét mã QR / Barcode bằng camera.
  - Hỗ trợ **Chụp ảnh** hoặc **Chọn 1–3 ảnh** từ thư viện bên dưới form và tự động nén upload lên Google Drive.
  - Có nút **`Check-in`** để tự động lấy tọa độ GPS gắn vào link Google Maps.

---

## 4. Khắc Phục Lỗi Quyền & Kết Nối Trên Điện Thoại

1. **Không quét được IP LAN / Không nhận camera:**
   - Vào **Cài đặt iPhone → ConfigScan → Mạng cục bộ (Local Network)** và bật **Bật (ON)**.
   - Kiểm tra điện thoại đang kết nối đúng Wi-Fi cùng lớp mạng với camera (tránh dùng 4G/5G khi quét LAN).
2. **Không Check-in / Không định vị được GPS:**
   - Cấp quyền **Vị trí (Khi dùng ứng dụng)** cho ConfigScan và bật GPS trên máy.
3. **Không quét được QR / Chụp ảnh:**
   - Cấp quyền **Camera** và **Ảnh (Photos)** cho ConfigScan trong Cài đặt thiết bị.
4. **Cài đặt bản iOS `.ipa` không cần chữ ký:**
   - Dùng **TrollStore** trên iPhone để cài trực tiếp file `ConfigScan.ipa` tải từ GitHub Actions Artifacts (không cần tài khoản Apple Developer).
