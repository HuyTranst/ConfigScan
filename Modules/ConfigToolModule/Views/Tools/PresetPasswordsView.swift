import SwiftUI

struct PresetPasswordsView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: ConfigToolStore

    @State private var label: String = ""
    @State private var username: String = "admin"
    @State private var password: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Thêm mật khẩu cài sẵn") {
                    TextField("Nhãn gợi nhớ (VD: Công trình A)", text: $label)
                    TextField("Tài khoản", text: $username)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    DoLynkPasswordField(placeholder: "Mật khẩu", text: $password)
                    Button("Lưu mật khẩu") {
                        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.addPresetPassword(
                            label: name.isEmpty ? "Mật khẩu \(store.presetPasswords.count + 1)" : name,
                            username: username.isEmpty ? "admin" : username,
                            password: password
                        )
                        label = ""
                        password = ""
                    }
                    .disabled(password.isEmpty)
                }

                Section("Danh sách mật khẩu đang lưu") {
                    ForEach(store.presetPasswords) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.label).font(.system(size: 14, weight: .semibold))
                                Text("User: \(item.username) • Pass: ••••••")
                                    .font(.system(size: 12))
                                    .foregroundColor(DoLynkTheme.textSecondary)
                            }
                            Spacer()
                        }
                    }
                    .onDelete(perform: store.removePresetPassword)
                }
            }
            .navigationTitle("Mật khẩu cài sẵn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
