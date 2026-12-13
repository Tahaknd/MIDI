import XCTest
@testable import MIDICore

final class SequencerTests: XCTestCase {
    let sr = 48000.0

    func render(_ e: SynthEngine, seconds: Double) -> [Float] {
        let total = Int(seconds * sr)
        var out = [Float](repeating: 0, count: total)
        var l = [Float](repeating: 0, count: 256), r = l
        var pos = 0
        while pos < total {
            let n = min(256, total - pos)
            l.withUnsafeMutableBufferPointer { lp in r.withUnsafeMutableBufferPointer { rp in
                e.render(frames: n, left: lp.baseAddress!, right: rp.baseAddress!) } }
            for i in 0..<n { out[pos + i] = l[i] }
            pos += n
        }
        return out
    }

    func testKitsAreFull() {
        XCTAssertGreaterThanOrEqual(SoundKits.all.count, 6)
        for kit in SoundKits.all {
            XCTAssertEqual(kit.pads.count, 8)
            for col in kit.pads { XCTAssertEqual(col.count, 8) }
            for c in 0..<6 { for r in 0..<8 {
                guard case .loop(let loop) = kit.pad(column: c, row: r).action else { return XCTFail("loop bekleniyordu") }
                XCTAssertFalse(loop.notes.isEmpty, "\(kit.id) \(c),\(r) boş")
                XCTAssertTrue(loop.notes.allSatisfy { $0.step < loop.steps && (0...127).contains($0.note) })
            } }
        }
    }

    func testLoopsPlayInTimeAndStop() {
        let e = SynthEngine(sampleRate: sr)
        let kit = SoundKits.kit("house")
        e.sequencer.setTempo(bpm: kit.bpm)
        for c in 0..<6 {
            if case .loop(let l) = kit.pad(column: c, row: 0).action { e.sequencer.launch(track: c, loop: l) }
        }
        let out = render(e, seconds: 4)
        XCTAssertTrue(out.allSatisfy { $0.isFinite })
        XCTAssertGreaterThan(out.reduce(0) { max($0, abs($1)) }, 0.1)
        let st = e.sequencer.state
        XCTAssertTrue(st.running)
        XCTAssertEqual(st.playing.prefix(6).filter { $0 }.count, 6)
        // 124 BPM'de 4 sn ≈ 33 adım
        XCTAssertEqual(Double(st.step), 4 * 124 / 60 * 4, accuracy: 2)

        e.sequencer.launch(track: 0, loop: nil)
        _ = render(e, seconds: 2.5)
        XCTAssertFalse(e.sequencer.state.playing[0])
        e.sequencer.stopAll()
        _ = render(e, seconds: 3)
        XCTAssertFalse(e.sequencer.state.running)
        XCTAssertLessThan(render(e, seconds: 0.2).reduce(0) { max($0, abs($1)) }, 0.01)
    }
}
