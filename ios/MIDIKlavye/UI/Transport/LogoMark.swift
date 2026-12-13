import SwiftUI

/// Uygulama logosu: 3×3 ışıklı pad, biri vurulmuş (ikon ile aynı tasarım)
struct LogoMark: View {
    var size: CGFloat = 28

    private static let colors: [Int] = [0xFF4FD8, 0xB27BFF, 0x3D9BFF,
                                        0xFF9A4A, 0xFFFFFF, 0x2FEAE0,
                                        0xFFE14D, 0x6CF07A, 0x2FEAE0]

    var body: some View {
        let cell = size * 0.27
        let gap = size * 0.065
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x1C1D24), Color(hex: 0x07070A)], startPoint: .top, endPoint: .bottom))
            VStack(spacing: gap) {
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: gap) {
                        ForEach(0..<3, id: \.self) { c in
                            let hex = Self.colors[r * 3 + c]
                            RoundedRectangle(cornerRadius: cell * 0.22, style: .continuous)
                                .fill(Color(hex: hex))
                                .frame(width: cell, height: cell)
                                .shadow(color: Color(hex: hex == 0xFFFFFF ? 0xFF4FD8 : hex).opacity(0.8), radius: cell * 0.35)
                        }
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
