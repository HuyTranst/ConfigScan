import SwiftUI

struct ManualAddDeviceView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    @State private var ip: String = ""
    @State private var httpPort: String = "80"
    @State private var username: String = "admin"
    @State private var password: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin thiết bị") {
                    TextField("Địa chỉ IP (VD: 192.168.1.108)", text: $ip)
                        .keyboardType(.decimalPad)
                    TextField("Cổng HTTP (Mặc định 80)", text: $httpPort)
                        .keyboardType(.numberPad)
                    TextField("Tài khoản", text: $username)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    DoLynkPasswordField(placeholder: "Mật khẩu", text: $password)
                }

                Section {
                    Button {
                        let port = Int(httpPort) ?? 80
                        store.addManualDevice(ip: ip, port: port, username: username, password: password)
                        dismiss()
                    } label: {
                        HStack {
                            Spacer()
                            Text("Thêm vào danh sách")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(.white)
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                    .listRowBackground(ip.isEmpty ? Color.gray.opacity(0.4) : DoLynkTheme.primaryBlue)
                    .disabled(ip.isEmpty)
                }
            }
            .navigationTitle("Thêm thiết bị thủ công")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
            }
            .onAppear {
                ip = "\(store.networkInfo.subnetPrefix)."
            }
        }
    }
}
