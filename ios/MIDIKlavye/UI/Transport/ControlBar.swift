import SwiftUI
import MIDICore

/// Üst kontrol paneli: her kontrol etiketli ve büyük
struct ControlBar: View {
    @EnvironmentObject var state: AppState
    @Binding var showRecordings: Bool
    @Binding var showSettings: Bool
    var compact: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: compact ? 8 : 12) {
                LogoMark(size: compact ? 30 : 38)
                kitMenu
                playButton
                tempoBox
                toggle(icon: "metronome.fill", title: "Metronome", on: state.settings.metronome) { state.settings.metronome.toggle() }
                recordButton
                toggle(icon: "tray.full.fill", title: "Recordings", on: false) { showRecordings = true }
                toggle(icon: state.editingPads ? "checkmark" : "slider.horizontal.3",
                       title: state.editingPads ? "Done" : "Edit Pads", on: state.editingPads,
                       tint: PadColors.column(7)) { state.editingPads.toggle() }
                toggle(icon: "gearshape.fill", title: "Settings", on: false) { showSettings = true }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 6 : 10)
            .frame(minWidth: 0)
        }
        .background(Color(hex: 0x0A0B0D))
    }

    // MARK: Parçalar

    private var height: CGFloat { compact ? 44 : 54 }

    private func caption(_ t: LocalizedStringKey) -> some View {
        Text(t).font(.system(size: compact ? 9 : 10, weight: .heavy)).textCase(.uppercase).opacity(0.6).lineLimit(1)
    }

    private var kitMenu: some View {
        Menu {
            Picker("Style", selection: Binding(get: { state.kit.id }, set: { state.selectKit($0) })) {
                ForEach(SoundKits.all) { k in
                    if k.id == SoundKits.customID {
                        Label("My Kit (empty, fill with your sounds)", systemImage: "square.dashed").tag(k.id)
                    } else {
                        Text("\(k.name) · \(Int(k.bpm)) BPM").tag(k.id)
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                caption("Style")
                HStack(spacing: 6) {
                    Text(state.kitDisplayName).font(.system(size: compact ? 15 : 17, weight: .heavy, design: .rounded))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).opacity(0.7)
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minWidth: compact ? 110 : 140, minHeight: height, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
        }
        .accessibilityLabel(Text("Style"))
    }

    private var playButton: some View {
        let on = state.anyLoopLaunched
        let color = on ? Color(hex: 0xFF5470) : Color(PadColors.column(3))
        return Button { state.playStop() } label: {
            HStack(spacing: 8) {
                Image(systemName: on ? "stop.fill" : "play.fill").font(.system(size: compact ? 16 : 20, weight: .black))
                Text(on ? "Stop" : "Play").font(.system(size: compact ? 14 : 16, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 18)
            .frame(minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(on ? "Stop" : "Play"))
    }

    private var tempoBox: some View {
        HStack(spacing: 4) {
            stepButton("minus") { state.nudgeTempo(-1) }.accessibilityLabel(Text("Tempo down"))
            VStack(spacing: 0) {
                caption("Tempo")
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(Int(state.settings.tempo))").font(.system(size: compact ? 20 : 24, weight: .black, design: .rounded)).monospacedDigit()
                    Text("BPM").font(.system(size: 10, weight: .heavy)).opacity(0.6)
                }
            }
            .frame(minWidth: compact ? 66 : 80)
            .accessibilityElement(children: .combine)
            stepButton("plus") { state.nudgeTempo(1) }.accessibilityLabel(Text("Tempo up"))
            Button { state.tapTempo() } label: {
                Text("TAP").font(.system(size: compact ? 13 : 15, weight: .black, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(width: compact ? 46 : 54, height: height - 12)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(PadColors.ring)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Tap tempo"))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .frame(minHeight: height)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x1C1E23)))
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 15, weight: .black))
                .frame(width: compact ? 34 : 40, height: height - 12)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0x2A2D34)))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            state.nudgeTempo(icon == "plus" ? 10 : -10)
        })
    }

    private var recordButton: some View {
        Button { state.toggleRecording() } label: {
            HStack(spacing: 8) {
                Circle().fill(state.isRecording ? Color.white : Color(hex: 0xFF3B4E)).frame(width: 14, height: 14)
                VStack(alignment: .leading, spacing: 0) {
                    caption(state.isRecording ? "Recording" : "Record")
                    if let start = state.recordingStarted {
                        TimelineView(.periodic(from: start, by: 1)) { ctx in
                            Text(Self.format(ctx.date.timeIntervalSince(start)))
                                .font(.system(size: compact ? 15 : 17, weight: .black, design: .monospaced))
                        }
                    } else {
                        Text("REC").font(.system(size: compact ? 15 : 17, weight: .black, design: .rounded))
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(state.isRecording ? Color(hex: 0xE5243A) : Color(hex: 0x1C1E23)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(hex: 0xFF3B4E).opacity(state.isRecording ? 0 : 0.7), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(state.isRecording ? "Stop recording" : "Record"))
    }

    private func toggle(icon: String, title: LocalizedStringKey, on: Bool, tint: UIColor = PadColors.ring,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: compact ? 15 : 17, weight: .bold))
                Text(title).font(.system(size: compact ? 9 : 10, weight: .heavy)).lineLimit(1)
            }
            .foregroundStyle(on ? Color.black : Color.white.opacity(0.9))
            .padding(.horizontal, 10)
            .frame(minWidth: compact ? 58 : 70, minHeight: height)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Color(tint) : Color(hex: 0x1C1E23)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
