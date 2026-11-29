// Wire layouts from rootshell-vnc (MIT, Copyright (c) 2026 Rootshell LLC,
// Kit Knox): RFBProtocol/Types/AppleScrollEvent.swift,
// AppleGestureEvent.swift, AppleGestureScrollEvent.swift and
// Messages/MessageWriter.swift. See THIRD_PARTY_NOTICES.
//
// Apple's precise scrolling: the messages Apple's own viewer sends for a
// trackpad scroll, in place of RFB wheel-button clicks. A Mac receives them as
// a real trackpad gesture: point-exact deltas on both axes, scroll phases
// (which give rubber-banding at the end of a page) and momentum phases.
//
// All three are type-23 input events (version 1), big-endian:
//
//   gesture   (16 B): 17 00 | u16 12 | u16 1 | u16 kind (1 began, 2 ended)
//                     | u32 source (3 = touch) | u16 x | u16 y
//   scroll    (58 B): 17 00 | u16 54 | u16 1 | u16 11
//                     | i16 coarse dx, dy, dz | i32 16.16 dx, dy, dz
//                     | i32 point dx, dy, dz | u32 scroll phase
//                     | u32 momentum phase | u32 count | u32 flags | u16 x | u16 y
//   gesture-scroll (36 B): 17 00 | u16 32 | u16 1 | u16 8
//                     | f32 dx, dy, dz | u32 natural | u32 phase | u32 mask
//                     | u16 x | u16 y
//
// A gesture is: gesture began, scroll samples (the first with phase began,
// then changed, the last ended), gesture ended, then optionally momentum
// samples (scroll phase none, momentum began / changed / ended). Each sample
// with a scroll phase is followed by a gesture-scroll record carrying the same
// phase, which makes AppKit lock the gesture to the view under the pointer.
// Positive deltas scroll up / left (content moves down / right), as CGEvent.
// x / y are host canvas pixels, as for pointer events.
import Foundation

enum AppleScroll {
    static let inputEventVersion: UInt16 = 1
    static let scrollWheelSubtype: UInt16 = 11
    static let gestureScrollSubtype: UInt16 = 8
    /// Points per whole wheel unit (the coarse field), as measured from Mac
    /// trackpad CGEvents.
    static let pointsPerWheelUnit = 10

    enum GestureKind: UInt16 { case began = 1, ended = 2 }

    /// The scroll-phase bit field (CGEvent field 99).
    enum Phase: UInt32 { case none = 0, began = 1, changed = 2, ended = 4, cancelled = 8 }

    /// The momentum phase (CGEvent field 123): a value, not bits.
    enum Momentum: UInt32 { case none = 0, began = 1, changed = 2, ended = 3 }

    /// Flags: continuous (bit 1) | direction inverted from device (bit 2).
    static let continuousFlags: UInt32 = (1 << 1) | (1 << 2)
    /// The gesture mask Apple's viewer sends with gesture-scroll records.
    static let gestureMask: UInt32 = 0xe01c_0000
    /// NSEventSubtypeTouch.
    static let touchSource: UInt32 = 3

    static func gesture(_ kind: GestureKind, x: Int, y: Int) -> Data {
        var w = ByteWriter(capacity: 16)
        w.u8(ClientMessage.typeAppleInputEvent); w.u8(0); w.u16(12); w.u16(inputEventVersion)
        w.u16(kind.rawValue); w.u32(touchSource)
        w.u16(ClientMessage.clampU16(x)); w.u16(ClientMessage.clampU16(y))
        return w.data
    }

    /// One precise scroll sample of `pointDX` / `pointDY` host points, with
    /// `coarseDX` / `coarseDY` whole wheel units accumulated by the caller.
    static func scroll(pointDX: Int32, pointDY: Int32, coarseDX: Int16, coarseDY: Int16,
                       phase: Phase, momentum: Momentum, x: Int, y: Int) -> Data {
        var w = ByteWriter(capacity: 58)
        w.u8(ClientMessage.typeAppleInputEvent); w.u8(0); w.u16(54); w.u16(inputEventVersion)
        w.u16(scrollWheelSubtype)
        w.u16(UInt16(bitPattern: coarseDX)); w.u16(UInt16(bitPattern: coarseDY)); w.u16(0)
        w.u32(UInt32(bitPattern: fixed16_16(pointDX))); w.u32(UInt32(bitPattern: fixed16_16(pointDY))); w.u32(0)
        w.u32(UInt32(bitPattern: pointDX)); w.u32(UInt32(bitPattern: pointDY)); w.u32(0)
        w.u32(phase.rawValue); w.u32(momentum.rawValue); w.u32(1); w.u32(continuousFlags)
        w.u16(ClientMessage.clampU16(x)); w.u16(ClientMessage.clampU16(y))
        return w.data
    }

    static func gestureScroll(pointDX: Int32, pointDY: Int32, phase: Phase, x: Int, y: Int) -> Data {
        var w = ByteWriter(capacity: 36)
        w.u8(ClientMessage.typeAppleInputEvent); w.u8(0); w.u16(32); w.u16(inputEventVersion)
        w.u16(gestureScrollSubtype)
        w.f32(Float(pointDX)); w.f32(Float(pointDY)); w.f32(0)
        w.u32(1)                                  // natural scrolling
        w.u32(phase.rawValue); w.u32(gestureMask)
        w.u16(ClientMessage.clampU16(x)); w.u16(ClientMessage.clampU16(y))
        return w.data
    }

    /// Points as signed 16.16 wheel units (sign-preserving, toward zero).
    static func fixed16_16(_ points: Int32) -> Int32 {
        Int32(clamping: Int64(points) * 65_536 / Int64(pointsPerWheelUnit))
    }
}
