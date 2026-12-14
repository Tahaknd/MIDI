import SwiftUI
import Combine
import MIDICore

private struct PadRef: Identifiable { let column: Int; let row: Int; var id: Int { column * 8 + row } }

/// Soundpad: üstte sütun başlıkları (dokun = sütunu durdur), 8×8 ışıklı pad, sağda satır başlatma butonları.
struct SoundpadArea: View {
    @EnvironmentObject var state: AppState
    @State private var editing: PadRef?

    var body: some View {
        GeometryReader { geo in
            let pitch = cellPitch(geo.size)
            let grid = pitch * 8 - pitch * 0.12
            HStack(alignment: .bottom, spacing: pitch * 0.2) {
                VStack(spacing: pitch * 0.14) {
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { c in
                            ColumnHeader(column: c, width: pitch * 0.92, height: pitch * 0.62)
                                .frame(width: pitch)
                        }
                    }
                    .frame(width: grid + pitch * 0.12)
                    SoundpadGrid { c, r in editing = PadRef(column: c, row: r) }
                        .frame(width: grid, height: grid)
                }
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { r in
                        SceneButton(row: r, size: pitch * 0.62)
                            .frame(width: pitch * 0.8, height: pitch)
                    }
                }
            }
            .padding(.horizontal, pitch * 0.3)
            .padding(.vertical, pitch * 0.26)
            .background(Chassis(radius: pitch * 0.4))
            .overlay(alignment: .top) {
                if state.editingPads {
                    Text("Tap a pad to choose its sound")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(Capsule().fill(Color(PadColors.column(7))))
                        .offset(y: -14)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(10)
        .onChange(of: state.demoOpen) { v in
            if let v, v.hasPrefix("pad:") {
                let n = v.dropFirst(4).split(separator: ",").compactMap { Int($0) }
                if n.count == 2 { editing = PadRef(column: n[0], row: n[1]) }
            }
        }
        .sheet(item: $editing) { ref in
            PadSetupSheet(column: ref.column, row: ref.row, library: state.library, recorder: state.recorder)
        }
    }

    private func cellPitch(_ s: CGSize) -> CGFloat {
        let byWidth = (s.width - 20) / 9.6
        let byHeight = (s.height - 20) / 9.4
        return max(24, min(byWidth, byHeight))
    }
}

/// Sütun başlığı: renk + ad. Çalıyorsa yanar; dokununca sütunu durdurur.
private struct ColumnHeader: View {
    @EnvironmentObject var state: AppState
    let column: Int
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let col = KitColumn(rawValue: column)!
        let color = Color(PadColors.column(column))
        let playing = state.launchedRow[column] != nil
        Button { state.stopColumn(column) } label: {
            VStack(spacing: 1) {
                Image(systemName: playing ? "stop.fill" : Names.columnIcon(col))
                    .font(.system(size: height * 0.3, weight: .heavy))
                if width > 44 {
                    Text(Names.column(col))
                        .font(.system(size: max(8, min(11, width * 0.16)), weight: .heavy, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .foregroundStyle(playing ? Color.black.opacity(0.8) : color)
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: height * 0.28, style: .continuous)
                .fill(playing ? color : color.opacity(0.12)))
            .shadow(color: playing ? color.opacity(0.8) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(Names.column(col)))
        .accessibilityHint(Text("Stops this column"))
    }
}

/// Satır başlatma: o satırdaki tüm loop'ları birlikte açar/kapatır
private struct SceneButton: View {
    @EnvironmentObject var state: AppState
    let row: Int
    let size: CGFloat

    var body: some View {
        let lit = state.sceneLit(row)
        let ring = Color(PadColors.ring)
        Button { state.launchScene(row) } label: {
            ZStack {
                Circle().fill(lit ? ring : ring.opacity(0.14))
                    .overlay(Circle().strokeBorder(ring.opacity(lit ? 0 : 0.5), lineWidth: 1.2))
                    .shadow(color: lit ? ring.opacity(0.9) : .clear, radius: 8)
                HStack(spacing: 1) {
                    Image(systemName: "play.fill").font(.system(size: size * 0.26, weight: .black))
                    Text("\(row + 1)").font(.system(size: size * 0.3, weight: .black, design: .rounded))
                }
                .foregroundStyle(lit ? Color.black.opacity(0.8) : ring)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Launch row \(row + 1)"))
    }
}

struct SoundpadGrid: UIViewRepresentable {
    @EnvironmentObject var state: AppState
    var onEdit: (Int, Int) -> Void

    func makeUIView(context: Context) -> SoundpadGridUIView {
        let v = SoundpadGridUIView()
        let state = self.state
        v.sequencer = state.sequencer
        v.onTap = { [weak state] c, r, vel in state?.padDown(column: c, row: r, velocity: vel) }
        v.onRelease = { [weak state] c, r in state?.padUp(column: c, row: r) }
        context.coordinator.cancel = state.hitFlash.sink { [weak v] c, r in v?.flashPad(column: c, row: r) }
        return v
    }

    final class Coordinator { var cancel: AnyCancellable? }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func updateUIView(_ v: SoundpadGridUIView, context: Context) {
        v.onEdit = onEdit
        let loops = (0..<64).map { state.isLoopPad(column: $0 % 8, row: $0 / 8) }
        v.configure(faces: state.faces, loopPads: loops, launched: state.launchedRow, sounding: state.soundingRow,
                    editing: state.editingPads, style: state.settings.padStyle)
    }
}

/// Mat siyah gövde, ince eğimli kenar
struct Chassis: View {
    var radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color(hex: 0x17181C), Color(hex: 0x0B0C0E)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.02)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            .shadow(color: .black.opacity(0.8), radius: 18, y: 10)
    }
}
