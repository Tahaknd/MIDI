import SwiftUI
import MIDICore

/// Alt şerit: Looper (çaldığını kaydet → tekrar etsin) + efektler + mikser
struct PerformanceStrip: View {
    @EnvironmentObject var state: AppState
    @Binding var showMixer: Bool
    var compact: Bool
    var stacked = false

    var body: some View {
        if stacked {
            VStack(spacing: 8) {
                looper
                HStack(spacing: 8) {
                    FXSlider(title: "Filter", icon: "line.diagonal", value: $state.fxFilter, color: PadColors.column(2), compact: true, wide: true)
                    FXSlider(title: "Delay", icon: "repeat", value: $state.fxDelay, color: PadColors.column(4), compact: true, wide: true)
                    FXSlider(title: "Reverb", icon: "dot.radiowaves.left.and.right", value: $state.fxReverb, color: PadColors.column(5), compact: true, wide: true)
                    mixerButton
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(hex: 0x0A0B0D))
        } else {
            rowBody
        }
    }

    private var mixerButton: some View {
        Button { showMixer = true } label: {
            VStack(spacing: 3) {
                Image(systemName: "slider.vertical.3").font(.system(size: compact ? 15 : 17, weight: .bold))
                Text("Mixer").font(.system(size: compact ? 9 : 10, weight: .heavy))
            }
            .foregroundStyle(.white)
            .frame(minWidth: compact || stacked ? 58 : 70, minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
        }
        .buttonStyle(.plain)
    }

    private var rowBody: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: compact ? 8 : 12) {
                looper
                divider
                FXSlider(title: "Filter", icon: "line.diagonal", value: $state.fxFilter, color: PadColors.column(2), compact: compact)
                FXSlider(title: "Delay", icon: "repeat", value: $state.fxDelay, color: PadColors.column(4), compact: compact)
                FXSlider(title: "Reverb", icon: "dot.radiowaves.left.and.right", value: $state.fxReverb, color: PadColors.column(5), compact: compact)
                Button {
                    state.fxFilter = 0; state.fxDelay = 0; state.fxReverb = 0
                } label: {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 14, weight: .bold))
                        .frame(width: 36, height: height)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1C1E23)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.8))
                .accessibilityLabel(Text("Reset effects"))
                divider
                Button { showMixer = true } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "slider.vertical.3").font(.system(size: compact ? 15 : 17, weight: .bold))
                        Text("Mixer").font(.system(size: compact ? 9 : 10, weight: .heavy))
                    }
                    .foregroundStyle(.white)
                    .frame(minWidth: compact ? 58 : 70, minHeight: height)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 6 : 8)
        }
        .background(Color(hex: 0x0A0B0D))
    }

    private var height: CGFloat { compact ? 44 : 54 }
    private var divider: some View { Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1, height: height - 10) }

    // MARK: Looper

    private var looper: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Looper").font(.system(size: compact ? 9 : 10, weight: .heavy)).textCase(.uppercase).opacity(0.6)
                HStack(spacing: 3) {
                    ForEach([1, 2, 4, 8], id: \.self) { b in
                        let on = state.looperBars == b
                        Button { state.setLooperBars(b) } label: {
                            Text("\(b)").font(.system(size: 12, weight: .heavy, design: .rounded))
                                .frame(width: 24, height: 22)
                                .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color.white : Color.white.opacity(0.08)))
                                .foregroundStyle(on ? Color.black : Color.white.opacity(state.looperState == .idle ? 0.9 : 0.35))
                        }
                        .buttonStyle(.plain)
                        .disabled(state.looperState != .idle || !state.looperLayers.isEmpty)
                        .accessibilityLabel(Text("\(b) bars"))
                    }
                    Text("bars").font(.system(size: 9, weight: .bold)).opacity(0.5).fixedSize()
                }
            }
            .foregroundStyle(.white)

            Button { state.looperButton() } label: {
                HStack(spacing: 8) {
                    ZStack {
                        Circle().stroke(Color.white.opacity(0.2), lineWidth: 3)
                        Circle().trim(from: 0, to: state.looperProgress)
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: looperIcon).font(.system(size: 12, weight: .black))
                    }
                    .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(looperTitle).font(.system(size: compact ? 13 : 15, weight: .heavy, design: .rounded)).lineLimit(1)
                        Text(looperSubtitle).font(.system(size: 9, weight: .bold)).opacity(0.75).lineLimit(1)
                    }
                }
                .foregroundStyle(looperTint == .clear ? Color.white : Color.black)
                .padding(.horizontal, 12)
                .frame(minWidth: compact ? 150 : 176, minHeight: height, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(looperTint == .clear ? Color(hex: 0x1C1E23) : looperTint))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(hex: 0xFF3B4E).opacity(state.looperState == .idle ? 0.7 : 0), lineWidth: 1.2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(looperTitle))

            smallButton("arrow.uturn.backward", "Undo", enabled: !state.looperLayers.isEmpty) { state.looperUndo() }
            smallButton("trash", "Clear", enabled: !state.looperLayers.isEmpty || state.looperState != .idle) { state.looperClear() }
        }
    }

    private var looperIcon: String {
        switch state.looperState {
        case .idle: return state.looperLayers.isEmpty ? "record.circle" : "play.fill"
        case .armed: return "hourglass"
        case .recording, .overdub: return "stop.fill"
        case .playing: return "plus"
        }
    }

    private var looperTitle: LocalizedStringKey {
        switch state.looperState {
        case .idle: return state.looperLayers.isEmpty ? "Record Loop" : "Play Loop"
        case .armed: return "Get ready…"
        case .recording: return "Recording loop"
        case .playing: return "Add Layer"
        case .overdub: return "Adding layer"
        }
    }

    private var looperSubtitle: LocalizedStringKey {
        switch state.looperState {
        case .idle: return state.looperLayers.isEmpty ? "Play pads, they repeat" : "\(state.looperLayers.count) layers"
        case .armed: return "Starts on the next bar"
        case .recording, .overdub: return "Tap to finish"
        case .playing: return "\(state.looperLayers.count) layers · playing"
        }
    }

    private var looperTint: Color {
        switch state.looperState {
        case .idle: return .clear
        case .armed: return Color(PadColors.column(7))
        case .recording, .overdub: return Color(hex: 0xFF5470)
        case .playing: return Color(PadColors.column(3))
        }
    }

    private func smallButton(_ icon: String, _ title: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 14, weight: .bold))
                Text(title).font(.system(size: 9, weight: .heavy)).lineLimit(1)
            }
            .foregroundStyle(.white.opacity(enabled ? 0.9 : 0.3))
            .frame(minWidth: 48, minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(title))
    }
}

/// Etiketli yatay efekt kaydırıcısı
struct FXSlider: View {
    let title: LocalizedStringKey
    let icon: String
    @Binding var value: Float
    let color: UIColor
    var compact: Bool
    var wide = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
                Text(title).font(.system(size: compact ? 9 : 10, weight: .heavy)).textCase(.uppercase)
                Spacer(minLength: 2)
                Text("\(Int(value * 100))").font(.system(size: 10, weight: .bold, design: .monospaced)).opacity(0.7)
            }
            .foregroundStyle(.white.opacity(0.75))
            Slider(value: $value, in: 0...1)
                .tint(Color(color))
                .accessibilityLabel(Text(title))
        }
        .padding(.horizontal, 10)
        .frame(width: wide ? nil : (compact ? 120 : 150), height: compact ? 44 : 54)
        .frame(maxWidth: wide ? .infinity : nil)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
    }
}

/// Sütun başına ses seviyesi ve sessize alma
struct MixerSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label {
                        Text("The mixer sets how loud each column is. Example: turn the drums down so your melody stands out, or press M to silence the bass completely. It also changes the volume of your Looper recording.")
                            .font(.subheadline)
                    } icon: { Image(systemName: "slider.vertical.3").foregroundStyle(Color(PadColors.ring)) }
                }
                Section {
                    ForEach(0..<Sequencer.trackCount, id: \.self) { t in
                        HStack(spacing: 12) {
                            let color = t < 8 ? Color(PadColors.column(t)) : Color.white
                            Image(systemName: t < 8 ? Names.columnIcon(KitColumn(rawValue: t)!) : "repeat.circle.fill")
                                .foregroundStyle(color).frame(width: 24)
                            Text(t < 8 ? Names.column(KitColumn(rawValue: t)!) : String(localized: "Looper"))
                                .frame(width: 100, alignment: .leading).lineLimit(1)
                            Slider(value: Binding(get: { state.mix[t].gain }, set: { state.mix[t].gain = $0 }), in: 0...1)
                                .tint(color)
                                .accessibilityLabel(Text("Volume"))
                            Button { state.mix[t].muted.toggle() } label: {
                                Text("M").font(.system(size: 14, weight: .black, design: .rounded))
                                    .frame(width: 34, height: 30)
                                    .background(RoundedRectangle(cornerRadius: 7)
                                        .fill(state.mix[t].muted ? Color(hex: 0xFF5470) : Color.secondary.opacity(0.2)))
                                    .foregroundStyle(state.mix[t].muted ? Color.black : Color.primary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Mute"))
                            .accessibilityAddTraits(state.mix[t].muted ? .isSelected : [])
                        }
                    }
                } footer: {
                    Text("M mutes a column. Changes apply from the next note.")
                }
                Section {
                    Button("Reset mixer") { state.resetMix() }
                }
            }
            .navigationTitle("Mixer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
