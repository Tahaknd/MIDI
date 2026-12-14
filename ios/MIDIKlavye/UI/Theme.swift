import SwiftUI
import UIKit
import MIDICore

enum Palette {
    static let pads: [UIColor] = [
        0xFF4D4D, 0xFF8A2A, 0xFFD23F, 0x5BE35B, 0x2EE6C5, 0x3AA0FF, 0xA66BFF, 0xFF4FB0,
        0xE8453C, 0xF06A1A, 0x19C39A, 0x2FBF55, 0x2F86E6, 0x8E4FE0, 0x6C6CFF, 0x00D0A0,
    ].map { UIColor(hex: $0) }

    static func pad(_ i: Int) -> UIColor { pads[((i % pads.count) + pads.count) % pads.count] }

    static let lcdBackground = Color(hex: 0x9DBB5C)
    static let lcdText = Color(hex: 0x1C2A0C)
    static let ledRed = Color(hex: 0xFF3B30)
    static let ledGreen = Color(hex: 0x30FF6A)
    static let accent = Color(hex: 0xFF8A2A)
}

extension UIColor {
    convenience init(hex: Int, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    init(hex: Int, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// Yerelleştirilmiş adlar (String Catalog: Localizable.xcstrings)
enum Names {
    static func synth(_ p: SynthPresetID) -> String {
        switch p {
        case .piano: return String(localized: "Piano")
        case .epiano: return String(localized: "Electric Piano")
        case .organ: return String(localized: "Organ")
        case .synth: return String(localized: "Synth Lead")
        case .pad: return String(localized: "Synth Pad")
        case .bass: return String(localized: "Bass")
        case .pluck: return String(localized: "Pluck")
        case .strings: return String(localized: "Strings")
        }
    }

    static func drum(_ d: DrumID) -> String {
        switch d {
        case .kick: return String(localized: "Kick")
        case .kick808: return String(localized: "808 Kick")
        case .snare: return String(localized: "Snare")
        case .snare808: return String(localized: "808 Snare")
        case .rim: return String(localized: "Rim")
        case .clap: return String(localized: "Clap")
        case .snap: return String(localized: "Snap")
        case .hat: return String(localized: "Closed Hi-Hat")
        case .openhat: return String(localized: "Open Hi-Hat")
        case .ride: return String(localized: "Ride")
        case .crash: return String(localized: "Crash")
        case .tomlo: return String(localized: "Low Tom")
        case .tommid: return String(localized: "Mid Tom")
        case .tomhi: return String(localized: "High Tom")
        case .conga: return String(localized: "Conga")
        case .shaker: return String(localized: "Shaker")
        case .cowbell: return String(localized: "Cowbell")
        }
    }

    static func padStyle(_ s: PadStyle) -> String {
        switch s {
        case .rubber: return String(localized: "Silicone")
        case .arcade: return String(localized: "Arcade Buttons")
        case .grid: return String(localized: "Backlit Grid")
        case .neon: return String(localized: "Neon")
        case .flat: return String(localized: "Flat Color")
        }
    }

    static func labelStyle(_ s: NoteLabelStyle) -> String {
        switch s {
        case .none: return String(localized: "Hidden")
        case .letter: return "C D E F G A B"
        case .solfege: return "Do Re Mi Fa Sol La Si"
        }
    }

    static func velocityMode(_ m: VelocityMode) -> String {
        switch m {
        case .position: return String(localized: "Touch position")
        case .touchSize: return String(localized: "Finger contact size")
        case .fixed: return String(localized: "Fixed")
        }
    }

    static func repeatDivision(_ d: Int) -> String {
        switch d {
        case 1: return "1/4"
        case 2: return "1/8"
        case 3: return "1/8T"
        case 4: return "1/16"
        case 6: return "1/16T"
        default: return "1/32"
        }
    }
}

/// Soundpad renkleri (sütun başına), matte siyah gövde
enum PadColors {
    static let columns: [UIColor] = [
        0xFF4FD8, // davul – pembe
        0xFF9A4A, // perküsyon – turuncu
        0x3D9BFF, // bas – mavi
        0x6CF07A, // akor – yeşil
        0x2FEAE0, // melodi – camgöbeği
        0xB27BFF, // doku – mor
        0xFF5470, // vuruşlar – kırmızı
        0xFFE14D, // efekt – sarı
    ].map { UIColor(hex: $0) }

    static func column(_ i: Int) -> UIColor { columns[((i % 8) + 8) % 8] }
    static let body = Color(hex: 0x0E0F12)
    static let bodyEdge = Color(hex: 0x24262C)
    static let ring = UIColor(hex: 0x2FE6F0)
}

extension Names {
    static func column(_ c: KitColumn) -> String {
        switch c {
        case .drums: return String(localized: "Drums")
        case .perc: return String(localized: "Percussion")
        case .bass: return String(localized: "Bass")
        case .chords: return String(localized: "Chords")
        case .lead: return String(localized: "Melody")
        case .texture: return String(localized: "Texture")
        case .hits: return String(localized: "Hits")
        case .fx: return String(localized: "FX")
        }
    }

    static func fx(_ id: String) -> String? {
        switch id {
        case "impact": return String(localized: "Impact")
        case "rise": return String(localized: "Rise")
        case "zap": return String(localized: "Zap")
        case "bell": return String(localized: "Bell")
        case "sub": return String(localized: "Sub")
        default: return nil
        }
    }

    static func columnIcon(_ c: KitColumn) -> String {
        switch c {
        case .drums: return "circle.grid.cross.fill"
        case .perc: return "hand.raised.fill"
        case .bass: return "waveform.path"
        case .chords: return "pianokeys"
        case .lead: return "music.note"
        case .texture: return "cloud.fill"
        case .hits: return "bolt.fill"
        case .fx: return "sparkles"
        }
    }
}
