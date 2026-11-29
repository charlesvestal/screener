import XCTest
@testable import Screener

/// AppleScroll byte layouts (checked against rootshell-vnc's MessageWriter
/// tests, MIT) and the PreciseScroll gesture sequences.
final class PreciseScrollTests: XCTestCase {

    // MARK: wire layouts

    func testGestureEnvelope() {
        XCTAssertEqual(AppleScroll.gesture(.began, x: 0x1234, y: 0x5678).hex,
                       "1700000c00010001000000031234" + "5678")
        XCTAssertEqual(AppleScroll.gesture(.ended, x: 0x1234, y: 0x5678).hex,
                       "1700000c00010002000000031234" + "5678")
    }

    func testScrollSample() {
        let m = AppleScroll.scroll(pointDX: 25, pointDY: -3, coarseDX: 2, coarseDY: -1,
                                   phase: .changed, momentum: .none, x: 0x1234, y: 0x5678)
        XCTAssertEqual(m.count, 58)
        XCTAssertEqual(m.hex, [
            "17000036", "0001000b",
            "0002", "ffff", "0000",                  // coarse wheel units
            "00028000", "ffffb334", "00000000",      // 16.16: 25 / 10, -3 / 10 (toward zero)
            "00000019", "fffffffd", "00000000",      // points
            "00000002", "00000000",                  // phase changed, no momentum
            "00000001", "00000006",                  // count 1, continuous | inverted
            "1234", "5678",
        ].joined())
    }

    func testMomentumSampleValues() {
        let m = AppleScroll.scroll(pointDX: 0, pointDY: 0, coarseDX: 0, coarseDY: 0,
                                   phase: .none, momentum: .ended, x: 1, y: 2)
        XCTAssertEqual(Self.u32(m, at: 38), 0)
        XCTAssertEqual(Self.u32(m, at: 42), 3)        // momentum ended is the value 3, not a bit
    }

    func testGestureScrollRecord() {
        let m = AppleScroll.gestureScroll(pointDX: 3, pointDY: -2, phase: .changed, x: 0xabcd, y: 0x1234)
        XCTAssertEqual(m.hex, [
            "17000020", "00010008",
            "40400000", "c0000000", "00000000",      // 3.0, -2.0, 0
            "00000001", "00000002", "e01c0000",      // natural, changed, mask
            "abcd", "1234",
        ].joined())
    }

    // MARK: gesture sequences

    func testGestureSequence() {
        var s = PreciseScroll()
        var out = s.begin(x: 10, y: 20)
        out += s.change(dx: 0, dy: 15, x: 10, y: 20)
        out += s.end(x: 10, y: 20)
        XCTAssertEqual(out.map(Self.describe), [
            "gesture began",
            "scroll began 0", "gscroll began",
            "scroll changed 15", "gscroll changed",
            "scroll ended 0", "gscroll ended",
            "gesture ended",
        ])
        XCTAssertFalse(s.inGesture)
    }

    func testChangeOutsideAGestureBeginsOne() {
        var s = PreciseScroll()
        let out = s.change(dx: 0, dy: -4, x: 0, y: 0)
        XCTAssertEqual(out.map(Self.describe), ["gesture began", "scroll began 0", "gscroll began",
                                                "scroll changed -4", "gscroll changed"])
        XCTAssertTrue(s.inGesture)
    }

    func testFractionsCarryToTheNextSample() {
        var s = PreciseScroll()
        _ = s.begin(x: 0, y: 0)
        XCTAssertEqual(s.change(dx: 0, dy: 0.4, x: 0, y: 0), [])
        XCTAssertEqual(s.change(dx: 0, dy: 0.4, x: 0, y: 0), [])
        XCTAssertEqual(s.change(dx: 0, dy: 0.4, x: 0, y: 0).map(Self.describe),
                       ["scroll changed 1", "gscroll changed"])
        XCTAssertEqual(s.change(dx: 0, dy: -0.7, x: 0, y: 0), [])  // 0.2 - 0.7 = -0.5
        XCTAssertEqual(s.change(dx: 0, dy: -0.6, x: 0, y: 0).map(Self.describe),
                       ["scroll changed -1", "gscroll changed"])
    }

    func testCoarseUnitsAccumulateAcrossTheGesture() {
        var s = PreciseScroll()
        _ = s.begin(x: 0, y: 0)
        let coarse = (0..<4).map { _ in Self.coarseDY(s.change(dx: 0, dy: 3, x: 0, y: 0)[0]) }
        XCTAssertEqual(coarse, [0, 0, 0, 1])          // 3, 6, 9, 12 points: one unit at 10
    }

    func testHorizontalScrolling() {
        var s = PreciseScroll()
        _ = s.begin(x: 0, y: 0)
        let m = s.change(dx: -12, dy: 0, x: 0, y: 0)[0]
        XCTAssertEqual(Int32(bitPattern: Self.u32(m, at: 26)), -12)
        XCTAssertEqual(Int16(bitPattern: Self.u16(m, at: 8)), -1)
    }

    func testMomentumAfterTheGesture() {
        var s = PreciseScroll()
        _ = s.begin(x: 0, y: 0)
        var out = s.momentum(dx: 0, dy: 5, x: 0, y: 0)   // ends the open gesture first
        out += s.momentum(dx: 0, dy: 0.2, x: 0, y: 0)    // nothing whole moved: no message
        out += s.endMomentum(x: 0, y: 0)
        XCTAssertEqual(out.map(Self.describe), [
            "scroll ended 0", "gscroll ended", "gesture ended",
            "momentum began 0", "momentum changed 5",
            "momentum ended 0",
        ])
        XCTAssertEqual(s.endMomentum(x: 0, y: 0), [])
    }

    func testANewGestureEndsMomentum() {
        var s = PreciseScroll()
        _ = s.momentum(dx: 0, dy: 5, x: 0, y: 0)
        let out = s.begin(x: 0, y: 0)
        XCTAssertEqual(out.map(Self.describe).prefix(2), ["momentum ended 0", "gesture began"])
        XCTAssertFalse(s.inMomentum)
    }

    func testCancelledGesture() {
        var s = PreciseScroll()
        _ = s.begin(x: 0, y: 0)
        XCTAssertEqual(s.end(x: 0, y: 0, cancelled: true).map(Self.describe),
                       ["scroll cancelled 0", "gscroll cancelled", "gesture ended"])
        XCTAssertEqual(s.end(x: 0, y: 0), [])
    }

    func testPreferenceDefaultsOnAndCanBeTurnedOff() throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "PreciseScrollTests"))
        d.removePersistentDomain(forName: "PreciseScrollTests")
        XCTAssertTrue(InputPreferences.load(d).preciseScroll)
        d.set(false, forKey: InputPreferences.preciseScrollKey)
        XCTAssertFalse(InputPreferences.load(d).preciseScroll)
        d.removePersistentDomain(forName: "PreciseScrollTests")
    }

    // MARK: pointer lock

    /// Under pointer lock a trackpad scroll comes from UIKit (precise) and
    /// from GCMouse; GCMouse's copy is dropped for half a second after
    /// UIKit's, and a wheel mouse (GCMouse only) is unaffected.
    @MainActor
    func testGCMouseScrollStandsAsideForATrackpadScroll() {
        var t: TimeInterval = 100
        let view = RemoteInputView(frame: CGRect(x: 0, y: 0, width: 100, height: 100),
                                   repeatSchedule: FakeRepeatClock().schedule)
        view.now = { t }
        view.preferences.preciseScroll = true
        XCTAssertFalse(view.gcScrollShadowed)            // wheel mouse: never seen a trackpad
        view.noteTrackpadScroll()
        t += 0.3
        XCTAssertTrue(view.gcScrollShadowed)
        t += 0.3
        XCTAssertFalse(view.gcScrollShadowed)
        view.noteTrackpadScroll()
        view.preferences.preciseScroll = false
        XCTAssertFalse(view.gcScrollShadowed)            // old path: GCMouse has the scroll
    }

    // MARK: helpers

    private static func u16(_ d: Data, at i: Int) -> UInt16 {
        UInt16(d[d.startIndex + i]) << 8 | UInt16(d[d.startIndex + i + 1])
    }

    private static func u32(_ d: Data, at i: Int) -> UInt32 {
        UInt32(u16(d, at: i)) << 16 | UInt32(u16(d, at: i + 2))
    }

    private static func coarseDY(_ d: Data) -> Int16 { Int16(bitPattern: u16(d, at: 10)) }

    private static let phases: [UInt32: String] = [0: "none", 1: "began", 2: "changed", 4: "ended", 8: "cancelled"]
    private static let momenta: [UInt32: String] = [1: "began", 2: "changed", 3: "ended"]

    /// "gesture began", "scroll changed 15", "gscroll ended", "momentum changed 5".
    private static func describe(_ d: Data) -> String {
        switch (d.count, u16(d, at: 6)) {
        case (16, 1): return "gesture began"
        case (16, 2): return "gesture ended"
        case (36, 8): return "gscroll \(phases[u32(d, at: 24)] ?? "?")"
        case (58, 11):
            let dy = Int32(bitPattern: u32(d, at: 30))
            let momentum = u32(d, at: 42)
            if momentum != 0 { return "momentum \(momenta[momentum] ?? "?") \(dy)" }
            return "scroll \(phases[u32(d, at: 38)] ?? "?") \(dy)"
        default: return "unknown \(d.hex)"
        }
    }
}
