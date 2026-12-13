import SwiftUI
import MIDICore

/// Her modda görünen üst çubuk: mod, kit/ritim, tempo, kayıt, kayıtlar, ayarlar
struct TransportBar: View {
    @EnvironmentObject var state: AppState
    @Binding var showRecordings: Bool
    @Binding var showSettings: Bool
    var compact: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: compact ? 8 : 12) {
                HStack(spacing: 8) {
                    LogoMark(size: compact ? 26 : 30)
                    if !compact {
                        Text("MIDI Klavye")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }
                modePicker
                kitMenu
                if state.settings.mode != .soundpad { rhythmButton }
                tempoControl
                recordPill
                barButton("tray.full.fill", label: "Recordings") { showRecordings = true }
                barButton("gearshape.fill", label: "Settings") { showSettings = true }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, compact ? 5 : 7)
        }
        .background(Color(hex: 0x0A0B0D))
    }

    private var modePicker: some View {
        HStack(spacing: 2) {
            modeButton(.soundpad, icon: "square.grid.3x3.fill", label: "Soundpad")
            modeButton(.pads, icon: "square.grid.2x2", label: "My Pads")
            modeButton(.keys, icon: "pianokeys", label: "Keyboard")
        }
        .padding(2)
        .background(Capsule().fill(Color(hex: 0x1C1E23)))
    }

    private func modeButton(_ m: PlayMode, icon: String, label: LocalizedStringKey) -> some View {
        let on = state.settings.mode == m
        return Button {
            guard state.settings.mode != m else { return }
            state.allNotesOff()
            state.settings.mode = m
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                if !compact && on { Text(label).font(.system(size: 12, weight: .bold, design: .rounded)) }
            }
            .foregroundStyle(on ? Color.black : Color.white.opacity(0.75))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Capsule().fill(on ? Color(PadColors.ring) : Color.clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var kitMenu: some View {
        Menu {
            Picker("Style", selection: Binding(get: { state.kit.id }, set: { state.selectKit($0) })) {
                ForEach(SoundKits.all) { k in
                    Text("\(k.name) · \(Int(k.bpm)) BPM").tag(k.id)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "music.quarternote.3").font(.system(size: 11, weight: .bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.kit.name).font(.system(size: 13, weight: .heavy, design: .rounded))
                    if !compact { Text(state.kit.keyName).font(.system(size: 9, weight: .semibold)).opacity(0.6) }
                }
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .bold)).opacity(0.6)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Capsule().fill(Color(hex: 0x1C1E23)))
        }
        .accessibilityLabel(Text("Style"))
    }

    private var rhythmButton: some View {
        let on = state.launchedRow[0] != nil
        return Menu {
            ForEach(0..<8, id: \.self) { r in
                Button { state.toggleRhythm(row: r) } label: {
                    if state.launchedRow[0] == r { Label("Beat \(r + 1)", systemImage: "checkmark") } else { Text("Beat \(r + 1)") }
                }
            }
            if on { Button(role: .destructive) { state.toggleRhythm(row: nil) } label: { Label("Stop", systemImage: "stop.fill") } }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: on ? "stop.fill" : "play.fill").font(.system(size: 11, weight: .bold))
                Text("Rhythm").font(.system(size: 12, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(on ? Color.black : .white)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(Capsule().fill(on ? Color(PadColors.column(0)) : Color(hex: 0x1C1E23)))
        } primaryAction: {
            state.toggleRhythm()
        }
        .accessibilityLabel(Text("Rhythm"))
    }

    private var tempoControl: some View {
        HStack(spacing: 0) {
            Button { state.nudgeTempo(-1) } label: { Image(systemName: "minus").frame(width: 26, height: 32) }
                .accessibilityLabel(Text("Tempo down"))
            Button { state.tapTempo() } label: {
                VStack(spacing: -2) {
                    Text("\(Int(state.settings.tempo))").font(.system(size: 15, weight: .black, design: .monospaced))
                    Text("BPM").font(.system(size: 7, weight: .heavy)).opacity(0.6)
                }
                .frame(minWidth: 40)
            }
            .accessibilityLabel(Text("Tap tempo"))
            .accessibilityValue(Text("\(Int(state.settings.tempo)) BPM"))
            Button { state.nudgeTempo(1) } label: { Image(systemName: "plus").frame(width: 26, height: 32) }
                .accessibilityLabel(Text("Tempo up"))
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(.white)
        .buttonStyle(.plain)
        .background(Capsule().fill(Color(hex: 0x1C1E23)))
    }

    private var recordPill: some View {
        Button { state.toggleRecording() } label: {
            HStack(spacing: 6) {
                Circle().fill(state.isRecording ? Color.white : Color(hex: 0xFF3B4E)).frame(width: 10, height: 10)
                if let start = state.recordingStarted {
                    TimelineView(.periodic(from: start, by: 1)) { ctx in
                        Text(Self.format(ctx.date.timeIntervalSince(start)))
                            .font(.system(size: 13, weight: .black, design: .monospaced))
                    }
                } else {
                    Text("REC").font(.system(size: 12, weight: .black, design: .rounded))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(state.isRecording ? Color(hex: 0xE5243A) : Color(hex: 0x1C1E23)))
            .overlay(Capsule().strokeBorder(Color(hex: 0xFF3B4E).opacity(state.isRecording ? 0 : 0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(state.isRecording ? "Stop recording" : "Record"))
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func barButton(_ icon: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 34, height: 32)
                .background(Capsule().fill(Color(hex: 0x1C1E23)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}
