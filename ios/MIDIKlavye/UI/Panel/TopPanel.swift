import SwiftUI
import MIDICore

struct TopPanel: View {
    @EnvironmentObject var state: AppState
    @Binding var showSounds: Bool
    @Binding var showSettings: Bool
    var compact: Bool

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: compact ? .center : .bottom, spacing: compact ? 10 : 14) {
                if !compact { Brand() }
                LCDView(top: lcdTop, bottom: lcdBottom, width: compact ? 168 : 196)
                PanelControl(caption: "Sound", compact: compact) {
                    InstrumentMenu(library: state.library)
                }
                if state.settings.mode == .keys {
                    PanelControl(caption: "Octave", compact: compact) {
                        HStack(spacing: 6) {
                            Button { state.changeOctave(-1) } label: { Image(systemName: "minus") }
                                .accessibilityLabel(Text("Octave down"))
                            Button { state.changeOctave(1) } label: { Image(systemName: "plus") }
                                .accessibilityLabel(Text("Octave up"))
                        }
                        .buttonStyle(HardwareButtonStyle())
                    }
                }
                PanelControl(caption: "Sustain", compact: compact) {
                    Button { state.setSustain(!state.sustain) } label: { Text("SUS") }
                        .buttonStyle(HardwareButtonStyle(led: state.sustain, minWidth: 52))
                        .accessibilityLabel(Text("Sustain"))
                }
                PanelControl(caption: "Mode", compact: compact) {
                    HStack(spacing: 4) {
                        Button { setMode(.keys) } label: { Image(systemName: "pianokeys") }
                            .buttonStyle(HardwareButtonStyle(led: state.settings.mode == .keys, ledColor: Palette.ledGreen, minWidth: 48))
                            .accessibilityLabel(Text("Keyboard"))
                        Button { setMode(.pads) } label: { Image(systemName: "square.grid.4x3.fill") }
                            .buttonStyle(HardwareButtonStyle(led: state.settings.mode == .pads, ledColor: Palette.ledGreen, minWidth: 48))
                            .accessibilityLabel(Text("Pads"))
                    }
                }
                PanelControl(caption: "Volume", compact: compact) {
                    KnobView(value: Binding(get: { state.settings.volume }, set: { state.settings.volume = $0 }),
                             size: compact ? 30 : 38)
                }
                PanelControl(caption: "My Sounds", compact: compact) {
                    Button { showSounds = true } label: { Image(systemName: "waveform") }
                        .buttonStyle(HardwareButtonStyle(minWidth: 44))
                        .accessibilityLabel(Text("My Sounds"))
                }
                PanelControl(caption: "Settings", compact: compact) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape.fill") }
                        .buttonStyle(HardwareButtonStyle(minWidth: 44))
                        .accessibilityLabel(Text("Settings"))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, compact ? 6 : 10)
        }
    }

    private func setMode(_ m: PlayMode) {
        guard state.settings.mode != m else { return }
        state.allNotesOff()
        state.settings.mode = m
    }

    private var noteText: String {
        guard let n = state.lastNote else { return "---" }
        return Theory.name(n, style: state.settings.labels == .solfege ? .solfege : .letter)
    }

    private var lcdTop: String {
        state.instrumentName.uppercased()
    }

    private var lcdBottom: String {
        let vel = String(format: "V%03d", state.lastVelocity)
        if state.settings.mode == .keys {
            var s = "OCT C\(state.settings.octave)  \(noteText.padding(toLength: 4, withPad: " ", startingAt: 0)) \(vel)"
            if abs(state.pitchBend) > 0.02 { s += String(format: " PB%+.1f", state.pitchBend) }
            return s
        }
        let bank = PadBank.names[state.settings.padBank]
        var s = "BANK \(bank)  \(noteText.padding(toLength: 4, withPad: " ", startingAt: 0)) \(vel)"
        if state.settings.repeatOn { s += " R\(Names.repeatDivision(state.settings.repeatDivision))" }
        return s
    }
}

private struct Brand: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("MIDI")
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xF2F3F5), Color(hex: 0x9EA2AA)], startPoint: .top, endPoint: .bottom))
            Text("KLAVYE")
                .font(.system(size: 9, weight: .heavy))
                .tracking(3)
                .foregroundStyle(Palette.accent)
        }
        .padding(.bottom, 14)
    }
}

/// Enstrüman seçici (dahili sesler + kullanıcı sesleri)
struct InstrumentMenu: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var library: SampleLibrary

    var body: some View {
        Menu {
            Section("Built-in Sounds") {
                ForEach(SynthPresetID.allCases, id: \.self) { p in
                    Button { state.settings.instrument = .synth(p) } label: {
                        if state.settings.instrument == .synth(p) { Label(Names.synth(p), systemImage: "checkmark") } else { Text(Names.synth(p)) }
                    }
                }
            }
            if !library.items.isEmpty {
                Section("My Sounds") {
                    ForEach(library.items) { item in
                        Button { state.settings.instrument = .sample(item.id) } label: {
                            if state.settings.instrument == .sample(item.id) { Label(item.name, systemImage: "checkmark") } else { Text(item.name) }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(state.instrumentName).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold))
            }
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(Color(hex: 0xDADCE2))
            .padding(.horizontal, 10)
            .frame(width: 140, height: 34)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x4C4F57), Color(hex: 0x2C2E34)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.75), radius: 2, y: 2.5))
        }
        .accessibilityLabel(Text("Sound"))
    }
}
