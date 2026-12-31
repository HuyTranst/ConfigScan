import SwiftUI

struct LoginGateView: View {
    @ObservedObject var authStore: BaoHanhAuthStore

    @State private var username: String = ""
    @State private var password: String = ""
    @State private var showPassword: Bool = false
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    private let brandBlue = Color(red: 41/255, green: 91/255, blue: 255/255)
    private let navyColor = Color(red: 27/255, green: 54/255, blue: 93/255)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    Spacer(minLength: 28)

                    ZStack {
                        Circle()
                            .fill(brandBlue.opacity(0.12))
                            .frame(width: 90, height: 90)
                        Image(systemName: "video.badge.checkmark")
                            .font(.system(size: 42, weight: .semibold))
                            .foregroundColor(brandBlue)
                    }

                    VStack(spacing: 6) {
                        Text("QUỐC HUY CAMERA")
                            .font(.system(size: 22, weight: .heavy))
                            .foregroundColor(navyColor)
                        Text("Đăng nhập hệ thống ConfigScan & Bảo Hành")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Tên đăng nhập")
                                .font(.caption.bold())
                                .foregroundColor(navyColor)
                            TextField("Nhập tài khoản...", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(12)
                                .background(Color(.systemGray6))
                                .cornerRadius(10)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Mật khẩu")
                                .font(.caption.bold())
                                .foregroundColor(navyColor)
                            HStack {
                                if showPassword {
                                    TextField("Nhập mật khẩu...", text: $password)
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()
                                } else {
                                    SecureField("Nhập mật khẩu...", text: $password)
                                }
                                Button {
                                    showPassword.toggle()
                                } label: {
                                    Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                                        .foregroundColor(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(12)
                            .background(Color(.systemGray6))
                            .cornerRadius(10)
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.caption.bold())
                                .foregroundColor(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button {
                            performLogin()
                        } label: {
                            HStack(spacing: 8) {
                                if isLoading {
                                    ProgressView().tint(.white)
                                }
                                Text(isLoading ? "Đang đăng nhập..." : "Đăng nhập (Lưu 30 ngày)")
                                    .font(.headline)
                                    .foregroundColor(.white)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(brandBlue)
                            .cornerRadius(12)
                        }
                        .disabled(isLoading)
                    }
                    .padding(18)
                    .background(Color.white)
                    .cornerRadius(16)
                    .shadow(color: .black.opacity(0.06), radius: 10, y: 4)

                    Text("Phiên đăng nhập sẽ được giữ tự động trong 30 ngày. Sau 30 ngày bạn cần đăng nhập lại để tiếp tục sử dụng.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ẩn bàn phím") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
        }
    }

    private func performLogin() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !p.isEmpty else {
            errorMessage = "Vui lòng nhập đầy đủ tên đăng nhập và mật khẩu."
            return
        }
        isLoading = true
        errorMessage = nil
        Task {
            do {
                let user = try await BaoHanhApiService.shared.login(username: u, password: p)
                await MainActor.run {
                    authStore.saveLogin(username: user.username, tenNhanVien: user.tenNhanVien, role: user.role)
                    isLoading = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                }
            }
        }
    }
}
