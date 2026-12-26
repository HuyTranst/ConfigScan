import SwiftUI

struct TestPlaceholderView: View {
    let title: String
    let subtitle: String
    let iconName: String
    let accentColor: Color

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.12))
                        .frame(width: 96, height: 96)

                    Image(systemName: iconName)
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundColor(accentColor)
                }

                Text(title)
                    .font(.title2.bold())
                    .foregroundColor(.primary)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)

                Text("Đang phát triển")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(accentColor)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(accentColor.opacity(0.12))
                    .clipShape(Capsule())

                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
