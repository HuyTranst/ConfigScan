# ConfigScan (iOS)

Ứng dụng iOS tổng hợp công cụ quét và cấu hình camera **Dahua** & **Imou**, build tự động ra file `.ipa` không cần chữ ký để cài đặt trực tiếp qua **TrollStore**.

## Cấu trúc 5 Tab ở trang chủ
1. **ConfigTool**: Tích hợp nguyên vẹn dự án **DoLynk-Care ConfigTool** (`D:\11\ConfigManager`) chuyên xử lý camera/đầu ghi Dahua qua IP, HTTP/RPC2 và DHIP.
2. **Imou Scan**: Tích hợp nguyên vẹn dự án **Imou Installer** (`D:\11\ImouConfigManager`) tách riêng cho hệ sinh thái Imou.
3. **Test1**: Khu vực chờ phát triển tính năng mới.
4. **Test2**: Khu vực chờ phát triển tính năng mới.
5. **Cài Đặt**: Cấu hình tên đăng nhập và mật khẩu mặc định, tự động đồng bộ sang cả `ConfigTool` và `Imou Scan`.

## Kiến trúc tích hợp
Hai dự án gốc được đóng gói thành 2 static framework module độc lập (`ConfigToolModule` và `ImouScanModule`) trong `project.yml`, giúp giữ nguyên 100% mã nguồn gốc mà không bị xung đột tên file hay struct.

## Cài đặt qua TrollStore
1. Vào tab **Actions** hoặc **Releases** trên GitHub `https://github.com/HuyTranst/ConfigScan`.
2. Tải file `ConfigScan.ipa`.
3. Mở bằng **TrollStore** trên iPhone/iPad và chọn **Install**.
