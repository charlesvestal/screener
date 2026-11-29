// Turns a scroll gesture into Apple's precise-scroll messages (AppleScroll).
//
// The sequence follows what Apple's viewer sends, and what OpenScreens /
// rootshell-vnc (MIT) send: gesture began, a scroll sample with phase began,
// changed samples, a final sample with phase ended (or cancelled), gesture
// ended; then, after a flick, momentum samples (began, changed…, ended) with
// no scroll phase. Samples with a scroll phase are followed by a
// gesture-scroll record, which makes AppKit lock the scroll to the view under
// the pointer.
//
// Deltas come in as host points (Double, sign as CGEvent: positive scrolls up
// / left). Fractions of a point are carried to the next sample rather than
// dropped, and the coarse wheel-unit field is accumulated across the gesture,
// so a slow scroll neither vanishes nor rounds every sample up to a whole
// line (line-based scrollers such as Terminal read the coarse field).
import Foundation

struct PreciseScroll: Equatable, Sendable {
    private(set) var inGesture = false
    private(set) var inMomentum = false
    private var pointRemainderX = 0.0
    private var pointRemainderY = 0.0
    private var unitRemainderX: Int64 = 0
    private var unitRemainderY: Int64 = 0

    /// Starts a gesture (ending any momentum first).
    mutating func begin(x: Int, y: Int) -> [Data] {
        var out = endMomentum(x: x, y: y)
        if inGesture { out += end(x: x, y: y) }
        inGesture = true
        resetAccumulators()
        out.append(AppleScroll.gesture(.began, x: x, y: y))
        out += sample(dx: 0, dy: 0, phase: .began, momentum: .none, x: x, y: y)
        return out
    }

    /// A move of the fingers; starts the gesture if it hasn't been.
    mutating func change(dx: Double, dy: Double, x: Int, y: Int) -> [Data] {
        var out: [Data] = inGesture ? [] : begin(x: x, y: y)
        out += sample(dx: dx, dy: dy, phase: .changed, momentum: .none, x: x, y: y)
        return out
    }

    /// The fingers lifted (or the gesture was cancelled). No-op outside a gesture.
    mutating func end(x: Int, y: Int, cancelled: Bool = false) -> [Data] {
        guard inGesture else { return [] }
        var out = sample(dx: 0, dy: 0, phase: cancelled ? .cancelled : .ended, momentum: .none, x: x, y: y)
        out.append(AppleScroll.gesture(.ended, x: x, y: y))
        inGesture = false
        resetAccumulators()
        return out
    }

    /// One step of momentum after the fingers lifted; the first one begins it.
    mutating func momentum(dx: Double, dy: Double, x: Int, y: Int) -> [Data] {
        var out: [Data] = []
        if inGesture { out += end(x: x, y: y) }
        if !inMomentum {
            inMomentum = true
            resetAccumulators()
            out += sample(dx: 0, dy: 0, phase: .none, momentum: .began, x: x, y: y)
        }
        out += sample(dx: dx, dy: dy, phase: .none, momentum: .changed, x: x, y: y)
        return out
    }

    /// Momentum finished or was interrupted. No-op when none is running.
    mutating func endMomentum(x: Int, y: Int) -> [Data] {
        guard inMomentum else { return [] }
        let out = sample(dx: 0, dy: 0, phase: .none, momentum: .ended, x: x, y: y)
        inMomentum = false
        resetAccumulators()
        return out
    }

    // MARK: -

    private mutating func sample(dx: Double, dy: Double, phase: AppleScroll.Phase,
                                 momentum: AppleScroll.Momentum, x: Int, y: Int) -> [Data] {
        let px = Self.whole(dx, remainder: &pointRemainderX)
        let py = Self.whole(dy, remainder: &pointRemainderY)
        // Plain changed samples that moved nothing are not worth a message.
        if px == 0, py == 0, phase == .changed || (phase == .none && momentum == .changed) { return [] }
        let cx = Self.wheelUnits(px, remainder: &unitRemainderX)
        let cy = Self.wheelUnits(py, remainder: &unitRemainderY)
        var out = [AppleScroll.scroll(pointDX: px, pointDY: py, coarseDX: cx, coarseDY: cy,
                                      phase: phase, momentum: momentum, x: x, y: y)]
        if phase != .none {
            out.append(AppleScroll.gestureScroll(pointDX: px, pointDY: py, phase: phase, x: x, y: y))
        }
        return out
    }

    private mutating func resetAccumulators() {
        pointRemainderX = 0; pointRemainderY = 0
        unitRemainderX = 0; unitRemainderY = 0
    }

    /// Whole points of `delta` plus what was left over, toward zero.
    private static func whole(_ delta: Double, remainder: inout Double) -> Int32 {
        guard delta.isFinite else { return 0 }
        remainder += delta
        let w = remainder.rounded(.towardZero)
        remainder -= w
        return Int32(clamping: Int(max(-1_000_000, min(1_000_000, w))))
    }

    /// Whole wheel units reached by the points so far, toward zero.
    private static func wheelUnits(_ points: Int32, remainder: inout Int64) -> Int16 {
        remainder += Int64(points)
        let units = remainder / Int64(AppleScroll.pointsPerWheelUnit)
        remainder -= units * Int64(AppleScroll.pointsPerWheelUnit)
        return Int16(clamping: units)
    }
}
