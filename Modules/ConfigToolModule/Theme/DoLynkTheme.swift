import SwiftUI

enum DoLynkTheme {
    // Màu chuẩn từ DoLynk-Care (values/colors.xml)
    static let primaryBlue = Color(hex: 0x295BFF)
    static let primaryBlueActive = Color(hex: 0x183ED9)
    static let brandBlueLight = Color(hex: 0x2590FF)
    static let background = Color(hex: 0xF5F6FA)
    static let cardBackground = Color.white
    static let textPrimary = Color(hex: 0x1A1D26)
    static let textSecondary = Color(hex: 0x6B7280)
    static let textMuted = Color(hex: 0x9CA3AF)
    static let divider = Color(hex: 0xECEEF2)

    static let successGreen = Color(hex: 0x10B981)
    static let warningOrange = Color(hex: 0xF59E0B)
    static let dangerRed = Color(hex: 0xEF4444)
    static let imouOrange = Color(hex: 0xFF6A00)
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

struct DoLynkCardStyle: ViewModifier {
    var cornerRadius: CGFloat = 14
    func body(content: Content) -> some View {
        content
            .background(DoLynkTheme.cardBackground)
            .cornerRadius(cornerRadius)
            .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
    }
}

extension View {
    func doLynkCard(cornerRadius: CGFloat = 14) -> some View {
        modifier(DoLynkCardStyle(cornerRadius: cornerRadius))
    }
}

struct DoLynkPasswordField: View {
    let placeholder: String
    @Binding var text: String
    var roundedBorder: Bool = false

    @State private var isVisible: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if isVisible {
                    TextField(placeholder, text: $text)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .modifier(DoLynkRoundedBorderModifier(enabled: roundedBorder))

            Button {
                isVisible.toggle()
            } label: {
                Image(systemName: isVisible ? "eye.slash.fill" : "eye.fill")
                    .font(.system(size: 15))
                    .foregroundColor(DoLynkTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct DoLynkRoundedBorderModifier: ViewModifier {
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.textFieldStyle(.roundedBorder)
        } else {
            content
        }
    }
}
