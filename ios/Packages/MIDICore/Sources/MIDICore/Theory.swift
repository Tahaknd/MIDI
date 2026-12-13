import Foundation

public enum NoteLabelStyle: String, CaseIterable, Codable, Sendable {
    case none, letter, solfege
}

public enum Theory {
    static let letters = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    static let solfege = ["Do", "Do#", "Re", "Re#", "Mi", "Fa", "Fa#", "Sol", "Sol#", "La", "La#", "Si"]

    public static func isBlack(_ note: Int) -> Bool {
        [1, 3, 6, 8, 10].contains(((note % 12) + 12) % 12)
    }

    /// "C4", "F#2" veya "Do4"
    public static func name(_ note: Int, style: NoteLabelStyle = .letter, octave: Bool = true) -> String {
        let pc = ((note % 12) + 12) % 12
        let base = style == .solfege ? solfege[pc] : letters[pc]
        return octave ? base + String(note / 12 - 1) : base
    }

    /// Dosya adından kök nota tahmini: "piano_C4.wav", "bass-F#2.mp3", "kick 36.wav"
    public static func guessRootNote(fromFileName name: String) -> Int? {
        var base = name
        if let dot = base.lastIndex(of: "."), base.distance(from: dot, to: base.endIndex) <= 6 {
            base = String(base[..<dot])
        }
        let chars = Array(base)
        // Harf + (#|b)? + oktav (-1...9), önünde harf olmamalı, ardında rakam olmamalı
        var i = chars.count - 1
        while i >= 0 {
            let c = chars[i]
            if "CDEFGABcdefgab".contains(c) {
                let prevIsLetter = i > 0 && chars[i - 1].isLetter
                if !prevIsLetter {
                    var j = i + 1
                    var acc = 0
                    if j < chars.count, chars[j] == "#" { acc = 1; j += 1 }
                    else if j < chars.count, chars[j] == "b" { acc = -1; j += 1 }
                    var neg = false
                    if j < chars.count, chars[j] == "-" { neg = true; j += 1 }
                    if j < chars.count, let d = chars[j].wholeNumberValue, !(j + 1 < chars.count && chars[j + 1].isNumber) {
                        let letter = String(c).uppercased()
                        guard let pc = letters.firstIndex(of: letter) else { i -= 1; continue }
                        let octave = neg ? -d : d
                        let n = (octave + 1) * 12 + pc + acc
                        if (0...127).contains(n) { return n }
                    }
                }
            }
            i -= 1
        }
        // sonda 2-3 haneli MIDI numarası
        var digits = ""
        for ch in chars.reversed() {
            if ch.isNumber { digits.insert(ch, at: digits.startIndex) } else { break }
        }
        if (2...3).contains(digits.count), let n = Int(digits), n <= 127,
           chars.count == digits.count || !(chars[chars.count - digits.count - 1].isNumber) {
            return n
        }
        return nil
    }

    /// Kayıtların başındaki sessizliği bul (saniye)
    public static func detectStart(_ data: SampleData) -> Double {
        var peak: Float = 0
        for i in 0..<data.frames { peak = max(peak, abs(data[i])) }
        let th = max(0.02, peak * 0.08)
        for i in 0..<data.frames where abs(data[i]) > th {
            return max(0, Double(i) / data.sampleRate - 0.01)
        }
        return 0
    }
}
