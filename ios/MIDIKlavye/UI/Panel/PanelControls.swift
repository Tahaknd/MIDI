import SwiftUI

/// Kauçuk kaplı donanım butonu; isteğe bağlı LED göstergesi
struct HardwareButtonStyle: ButtonStyle {
    var led: Bool? = nil
    var ledColor: Color = Palette.ledRed
    var minWidth: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(hex: 0xDADCE2))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(minWidth: minWidth, minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(
                        colors: pressed ? [Color(hex: 0x24262B), Color(hex: 0x2F3137)] : [Color(hex: 0x4C4F57), Color(hex: 0x2C2E34)],
                        startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(Color.white.opacity(pressed ? 0.03 : 0.13), lineWidth: 1)
                            .padding(1))
                    .shadow(color: .black.opacity(0.75), radius: pressed ? 0.5 : 2, y: pressed ? 0.5 : 2.5)
            )
            .overlay(alignment: .topTrailing) {
                if let led {
                    Circle()
                        .fill(led ? ledColor : Color(hex: 0x3A1E1E))
                        .frame(width: 6, height: 6)
                        .shadow(color: led ? ledColor : .clear, radius: 4)
                        .padding(5)
                }
            }
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.06), value: pressed)
    }
}

/// Panel üzerindeki bir kontrol + altındaki baskı yazısı
struct PanelControl<Content: View>: View {
    let caption: LocalizedStringKey
    var compact = false
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 4) {
            content
            if !compact {
                Text(caption)
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(1.2)
                    .textCase(.uppercase)
                    .foregroundStyle(Color(hex: 0x9A9EA8))
                    .lineLimit(1)
            }
        }
    }
}

/// Yeşil arka ışıklı LCD ekran
struct LCDView: View {
    let top: String
    let bottom: String
    var width: CGFloat = 196

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(top).font(.system(size: 15, weight: .bold, design: .monospaced))
            Text(bottom).font(.system(size: 12, weight: .semibold, design: .monospaced))
        }
        .foregroundStyle(Palette.lcdText)
        .shadow(color: Palette.lcdText.opacity(0.28), radius: 0, x: 1.2, y: 1.2)  // LCD "gölge" pikseli
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(width: width, alignment: .leading)
        .background(
            ZStack {
                LinearGradient(colors: [Color(hex: 0xB4CF70), Color(hex: 0x8DAC4C)], startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in   // piksel ızgarası
                    var x: CGFloat = 0
                    while x < size.width {
                        ctx.fill(Path(CGRect(x: x, y: 0, width: 0.5, height: size.height)), with: .color(.black.opacity(0.05)))
                        x += 2
                    }
                    var y: CGFloat = 0
                    while y < size.height {
                        ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)), with: .color(.black.opacity(0.05)))
                        y += 2
                    }
                }
                LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.black.opacity(0.55), lineWidth: 1.5))
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(hex: 0x0D0E10))
                .shadow(color: .white.opacity(0.08), radius: 0, y: 1))
    }
}

/// Metal döner düğme: yukarı/sağa sürükleyince artar
struct KnobView: View {
    @Binding var value: Float
    var size: CGFloat = 40
    var label: LocalizedStringKey = "Volume"
    @State private var startValue: Float?

    var body: some View {
        let angle = Angle.degrees(-135 + 270 * Double(value))
        ZStack {
            ForEach(0..<11, id: \.self) { i in
                Rectangle()
                    .fill(Color.white.opacity(i <= Int((value * 10).rounded()) ? 0.75 : 0.25))
                    .frame(width: 1.5, height: 4)
                    .offset(y: -size / 2 - 6)
                    .rotationEffect(.degrees(-135 + 27 * Double(i)))
            }
            Circle()
                .fill(Color.black)
                .frame(width: size + 3, height: size + 3)
                .shadow(color: .black.opacity(0.8), radius: 3, y: 3)
            Circle()
                .fill(AngularGradient(gradient: Gradient(colors: [
                    Color(hex: 0x9A9DA4), Color(hex: 0x55585F), Color(hex: 0xC6C8CD), Color(hex: 0x5C5F66),
                    Color(hex: 0xA4A7AD), Color(hex: 0x4E5158), Color(hex: 0x9A9DA4)]), center: .center))
                .frame(width: size, height: size)
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.28), .clear], center: UnitPoint(x: 0.35, y: 0.3),
                                     startRadius: 0, endRadius: size * 0.6))
                .frame(width: size, height: size)
            Capsule()
                .fill(Palette.accent)
                .frame(width: 3, height: size * 0.3)
                .offset(y: -size * 0.27)
                .rotationEffect(angle)
        }
        .frame(width: size + 18, height: size + 14)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if startValue == nil { startValue = value }
                    let delta = Float(-g.translation.height / 160 + g.translation.width / 320)
                    value = min(1, max(0, (startValue ?? value) + delta))
                }
                .onEnded { _ in startValue = nil }
        )
        .accessibilityElement()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text("\(Int(value * 100))%"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(1, value + 0.05)
            case .decrement: value = max(0, value - 0.05)
            @unknown default: break
            }
        }
    }
}
