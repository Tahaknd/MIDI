import CoreMIDI
import Foundation

struct MIDIDestinationInfo: Identifiable, Hashable {
    let id: String    // MIDIUniqueID
    let name: String
}

/// CoreMIDI: sanal kaynak/hedef ("MIDI Klavye" adıyla diğer uygulamalarda görünür),
/// donanım çıkışları (USB, Bluetooth, ağ) ve tüm girişlerin dinlenmesi.
final class MIDIManager: ObservableObject {
    @Published private(set) var destinations: [MIDIDestinationInfo] = []
    @Published private(set) var sourceNames: [String] = []
    @Published private(set) var available = false

    /// Gelen kanal mesajları (ana iş parçacığında): status, data1, data2
    var onMessage: ((UInt8, UInt8, UInt8) -> Void)?
    var outputEnabled = false
    var destinationID = "all"

    private var client = MIDIClientRef()
    private var outPort = MIDIPortRef()
    private var inPort = MIDIPortRef()
    private var virtualSource = MIDIEndpointRef()
    private var virtualDestination = MIDIEndpointRef()

    init() {
        let name = "MIDI Klavye" as CFString
        let status = MIDIClientCreateWithBlock(name, &client) { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }
        guard status == noErr else { return }
        available = true
        MIDIOutputPortCreate(client, "Out" as CFString, &outPort)
        MIDIInputPortCreateWithBlock(client, "In" as CFString, &inPort) { [weak self] list, _ in
            self?.receive(list)
        }
        // Sanal uç noktalar (Info.plist'te UIBackgroundModes=audio gerektirir)
        MIDISourceCreate(client, name, &virtualSource)
        MIDIDestinationCreateWithBlock(client, name, &virtualDestination) { [weak self] list, _ in
            self?.receive(list)
        }
        // Wi-Fi üzerinden MIDI (Mac'teki Audio MIDI Setup > Network ile bağlanılabilir)
        let session = MIDINetworkSession.default()
        session.isEnabled = true
        session.connectionPolicy = .anyone
        refresh()
    }

    deinit {
        if client != 0 { MIDIClientDispose(client) }
    }

    func refresh() {
        guard available else { return }
        var dests: [MIDIDestinationInfo] = []
        for i in 0..<MIDIGetNumberOfDestinations() {
            let ep = MIDIGetDestination(i)
            if ep == virtualDestination { continue }
            dests.append(MIDIDestinationInfo(id: String(uniqueID(ep)), name: displayName(ep)))
        }
        destinations = dests

        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            if src == virtualSource { continue }
            MIDIPortDisconnectSource(inPort, src)
            MIDIPortConnectSource(inPort, src, nil)
            names.append(displayName(src))
        }
        sourceNames = names
    }

    // MARK: Gönderme

    func send(_ bytes: [UInt8]) {
        guard available, outputEnabled else { return }
        var packetList = MIDIPacketList()
        withUnsafeMutablePointer(to: &packetList) { list in
            let packet = MIDIPacketListInit(list)
            _ = MIDIPacketListAdd(list, MemoryLayout<MIDIPacketList>.size, packet, 0, bytes.count, bytes)
            MIDIReceived(virtualSource, list)
            for i in 0..<MIDIGetNumberOfDestinations() {
                let ep = MIDIGetDestination(i)
                if ep == virtualDestination { continue }
                if destinationID == "all" || String(uniqueID(ep)) == destinationID {
                    MIDISend(outPort, ep, list)
                }
            }
        }
    }

    func noteOn(_ note: Int, velocity: Float, channel: Int) {
        let v = UInt8(max(1, min(127, Int((velocity * 127).rounded()))))
        send([0x90 | UInt8((channel - 1) & 0x0F), UInt8(note & 0x7F), v])
    }

    func noteOff(_ note: Int, channel: Int) {
        send([0x80 | UInt8((channel - 1) & 0x0F), UInt8(note & 0x7F), 0])
    }

    func controlChange(_ cc: UInt8, value: Int, channel: Int) {
        send([0xB0 | UInt8((channel - 1) & 0x0F), cc & 0x7F, UInt8(max(0, min(127, value)))])
    }

    /// -1...1
    func pitchBend(_ v: Float, channel: Int) {
        let value = Int(((v + 1) / 2 * 16383).rounded())
        let clamped = max(0, min(16383, value))
        send([0xE0 | UInt8((channel - 1) & 0x0F), UInt8(clamped & 0x7F), UInt8(clamped >> 7)])
    }

    // MARK: Alma

    private func receive(_ list: UnsafePointer<MIDIPacketList>) {
        var messages: [(UInt8, UInt8, UInt8)] = []
        var status: UInt8 = 0
        var data: [UInt8] = []
        for packet in list.unsafeSequence() {
            let length = min(Int(packet.pointee.length), 256)
            withUnsafeBytes(of: packet.pointee.data) { raw in
                for i in 0..<length {
                    let b = raw[i]
                    if b & 0x80 != 0 {
                        if b >= 0xF8 { continue }          // gerçek zamanlı mesajlar
                        status = b < 0xF0 ? b : 0           // sistem mesajlarını yok say
                        data.removeAll(keepingCapacity: true)
                        continue
                    }
                    guard status != 0 else { continue }
                    data.append(b)
                    let kind = status & 0xF0
                    let needed = (kind == 0xC0 || kind == 0xD0) ? 1 : 2
                    if data.count == needed {
                        messages.append((status, data[0], needed == 2 ? data[1] : 0))
                        data.removeAll(keepingCapacity: true)
                    }
                }
            }
        }
        guard !messages.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            for m in messages { self?.onMessage?(m.0, m.1, m.2) }
        }
    }

    // MARK: Yardımcılar

    private func displayName(_ obj: MIDIObjectRef) -> String {
        var param: Unmanaged<CFString>?
        if MIDIObjectGetStringProperty(obj, kMIDIPropertyDisplayName, &param) == noErr, let s = param?.takeRetainedValue() {
            return s as String
        }
        return "MIDI"
    }

    private func uniqueID(_ obj: MIDIObjectRef) -> Int32 {
        var v: Int32 = 0
        MIDIObjectGetIntegerProperty(obj, kMIDIPropertyUniqueID, &v)
        return v
    }
}
