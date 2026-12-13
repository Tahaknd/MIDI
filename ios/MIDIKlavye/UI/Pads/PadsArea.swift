import SwiftUI
import MIDICore

private struct PadRef: Identifiable { let id: Int }

struct PadsArea: View {
    @EnvironmentObject var state: AppState
    @State private var editing: PadRef?

    var body: some View {
        VStack(spacing: 8) {
            PadGridView(library: state.library) { editing = PadRef(id: $0) }
                .padding(state.settings.padStyle == .flat ? 0 : 14)
                .background(PadChassis(style: state.settings.padStyle))
            PadControls()
        }
        .padding(10)
        .sheet(item: $editing) { ref in
            PadEditSheet(index: ref.id, pad: state.settings.pads[ref.id], library: state.library)
        }
    }
}

/// Padlerin oturduğu gövde
struct PadChassis: View {
    let style: PadStyle

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        switch style {
        case .rubber:
            shape
                .fill(LinearGradient(colors: [Color(hex: 0x2C2D31), Color(hex: 0x1A1B1E)], startPoint: .top, endPoint: .bottom))
                .overlay(shape.stroke(Color.white.opacity(0.07), lineWidth: 1))
                .shadow(color: .black.opacity(0.7), radius: 12, y: 8)
        case .grid:
            shape
                .fill(Color(hex: 0x0B0B0D))
                .overlay(shape.stroke(Color(hex: 0x26262A), lineWidth: 1))
                .shadow(color: .black.opacity(0.7), radius: 10, y: 6)
        case .neon:
            shape.fill(RadialGradient(colors: [Color(hex: 0x16161F), Color(hex: 0x060609)], center: .top, startRadius: 0, endRadius: 600))
        case .flat:
            Color.clear
        }
    }
}

struct PadGridView: UIViewRepresentable {
    @EnvironmentObject var state: AppState
    @ObservedObject var library: SampleLibrary
    var onEdit: (Int) -> Void

    func makeUIView(context: Context) -> PadGridUIView {
        let view = PadGridUIView()
        let state = self.state
        view.onDown = { [weak state] index, velocity in state?.padDown(index, velocity: velocity) }
        view.onUp = { [weak state] hit in state?.padUp(hit) }
        return view
    }

    func updateUIView(_ view: PadGridUIView, context: Context) {
        let s = state.settings
        view.onEdit = onEdit
        view.editing = state.padEditing
        view.configure(pads: s.pads, labels: s.pads.map { state.padLabel($0) }, style: s.padStyle,
                       layout: s.padLayout, bank: s.padBank, velocityMode: s.velocityMode)
    }
}

/// Banka, note repeat, görünüm ve düzenleme kontrolleri
struct PadControls: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                if state.settings.padLayout == .fourByFour {
                    HStack(spacing: 5) {
                        ForEach(0..<4, id: \.self) { b in
                            Button(PadBank.names[b]) { state.settings.padBank = b }
                                .buttonStyle(HardwareButtonStyle(led: state.settings.padBank == b, ledColor: Palette.ledGreen))
                                .accessibilityLabel(Text("Bank \(PadBank.names[b])"))
                        }
                    }
                }
                HStack(spacing: 5) {
                    Button { state.settings.repeatOn.toggle() } label: { Text("Note Repeat") }
                        .buttonStyle(HardwareButtonStyle(led: state.settings.repeatOn))
                    Button { state.settings.repeatBpm = max(40, state.settings.repeatBpm - 1) } label: { Image(systemName: "minus") }
                        .buttonStyle(HardwareButtonStyle(minWidth: 34))
                        .simultaneousGesture(LongPressGesture().onEnded { _ in state.settings.repeatBpm = max(40, state.settings.repeatBpm - 10) })
                    Text("\(state.settings.repeatBpm) BPM")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(Palette.lcdText)
                        .padding(.horizontal, 8).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Palette.lcdBackground))
                    Button { state.settings.repeatBpm = min(240, state.settings.repeatBpm + 1) } label: { Image(systemName: "plus") }
                        .buttonStyle(HardwareButtonStyle(minWidth: 34))
                        .simultaneousGesture(LongPressGesture().onEnded { _ in state.settings.repeatBpm = min(240, state.settings.repeatBpm + 10) })
                    Menu {
                        Picker("Interval", selection: $state.settings.repeatDivision) {
                            ForEach([1, 2, 3, 4, 6, 8], id: \.self) { Text(Names.repeatDivision($0)).tag($0) }
                        }
                    } label: {
                        Text(Names.repeatDivision(state.settings.repeatDivision)).frame(minWidth: 44)
                    }
                    .buttonStyle(HardwareButtonStyle())
                }
                HStack(spacing: 5) {
                    Menu {
                        Picker("Pad type", selection: $state.settings.padStyle) {
                            ForEach(PadStyle.allCases, id: \.self) { Text(Names.padStyle($0)).tag($0) }
                        }
                        Picker("Layout", selection: $state.settings.padLayout) {
                            Text("4×4 (banks)").tag(PadLayout.fourByFour)
                            Text("8×8 (64 pads)").tag(PadLayout.eightByEight)
                        }
                    } label: {
                        Label(Names.padStyle(state.settings.padStyle), systemImage: "paintpalette")
                    }
                    .buttonStyle(HardwareButtonStyle())
                    Button { state.padEditing.toggle() } label: { Text("Edit") }
                        .buttonStyle(HardwareButtonStyle(led: state.padEditing, ledColor: Palette.accent))
                }
                if state.padEditing {
                    Text("Tap a pad to set it up")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}
