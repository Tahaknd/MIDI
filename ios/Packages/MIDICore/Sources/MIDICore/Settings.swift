import Foundation

public enum InstrumentRef: Codable, Hashable, Sendable {
    case synth(SynthPresetID)
    case sample(UUID)
}

public enum VelocityMode: String, Codable, CaseIterable, Sendable {
    case position   // tuşun neresine basıldığı
    case touchSize  // parmağın temas alanı (sert vuruş = geniş temas)
    case fixed
}

public enum PlayMode: String, Codable, Sendable, CaseIterable {
    case soundpad, pads, keys
}

/// Kalıcı ayarlar. Yeni alan eklenirse eski kayıtlar varsayılan değerle açılır.
public struct AppSettings: Codable, Equatable, Sendable {
    public var instrument: InstrumentRef = .synth(.piano)
    public var octave = 4
    public var volume: Float = 0.8
    public var labels: NoteLabelStyle = .letter
    public var keyWidth: Double = 56
    public var rows = 1
    public var showWheels = true
    public var velocityMode: VelocityMode = .position
    public var haptics = true
    public var bendRange = 2

    public var midiOut = false
    public var midiDestination = "all"   // "all" veya MIDIUniqueID
    public var midiChannel = 1
    public var drumsOnChannel10 = true
    public var localSound = true
    public var midiIn = true

    public var pads: [Pad] = PadBank.defaults()
    public var padStyle: PadStyle = .rubber
    public var padLayout: PadLayout = .fourByFour
    public var padBank = 0
    public var repeatOn = false
    public var repeatBpm = 120
    public var repeatDivision = 4      // vuruş başına tekrar: 1=1/4, 2=1/8, 3=1/8T, 4=1/16, 6=1/16T, 8=1/32
    public var mode: PlayMode = .soundpad
    public var kitID = "boombap"
    public var tempo: Double = 90
    public var metronome = false

    public init() {}

    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ v: inout T) { if let x = try? c.decodeIfPresent(T.self, forKey: k) { v = x } }
        get(.instrument, &instrument); get(.octave, &octave); get(.volume, &volume); get(.labels, &labels)
        get(.keyWidth, &keyWidth); get(.rows, &rows); get(.showWheels, &showWheels); get(.velocityMode, &velocityMode)
        get(.haptics, &haptics); get(.bendRange, &bendRange)
        get(.midiOut, &midiOut); get(.midiDestination, &midiDestination); get(.midiChannel, &midiChannel)
        get(.drumsOnChannel10, &drumsOnChannel10); get(.localSound, &localSound); get(.midiIn, &midiIn)
        get(.pads, &pads); get(.padStyle, &padStyle); get(.padLayout, &padLayout); get(.padBank, &padBank)
        get(.repeatOn, &repeatOn); get(.repeatBpm, &repeatBpm); get(.repeatDivision, &repeatDivision); get(.mode, &mode)
        get(.kitID, &kitID); get(.tempo, &tempo); get(.metronome, &metronome)
        tempo = min(max(tempo, 40), 240)
        if pads.count != PadBank.total {
            let def = PadBank.defaults()
            pads = Array((pads + def.dropFirst(pads.count)).prefix(PadBank.total))
        }
        octave = min(max(octave, 0), 8)
        padBank = min(max(padBank, 0), 3)
        midiChannel = min(max(midiChannel, 1), 16)
    }

    static let storageKey = "settings.v1"

    public static func load(from defaults: UserDefaults = .standard) -> AppSettings {
        guard let data = defaults.data(forKey: storageKey),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return s
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: AppSettings.storageKey) }
    }

    /// Note repeat aralığı (saniye)
    public var repeatInterval: Double {
        60.0 / Double(max(40, min(240, repeatBpm))) / Double(max(1, repeatDivision))
    }
}
