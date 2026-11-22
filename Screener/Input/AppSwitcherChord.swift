// ⌥Tab → the Mac's ⌘Tab app switcher.
//
// iPadOS takes ⌘Tab before any app sees the Tab (measured on device: only
// ⌘'s own down/up arrive, and no private routing rule gets it back), so the
// Mac's switcher rides on ⌥Tab instead, with the same hold-and-tap feel:
//
//   ⌥↓          ⌥ goes to the Mac as usual (⌥-click, ⌥-arrows… unaffected)
//   Tab↓        ⌥ is released on the Mac, ⌘ held instead, then Tab: ⌘Tab
//   Tab / ⇧Tab / ` / arrows / Q / H …   sent with ⌘ in place of ⌥
//   ⌥↑ (last)   ⌘↑: the Mac switches to the selected app
//
// Only Tab starts it, and only with ⌥ alone (no ⌘ / ⌃ held): every other ⌥
// chord is untouched. It works on the hardware key stream before keyDown /
// keyUp (RemoteInputView), so key-ups, repeat and stuck-key recovery follow.
import UIKit

struct AppSwitcherChord: Equatable {
    struct Event: Equatable {
        var down: Bool
        var usage: UIKeyboardHIDUsage
        var flags: UIKeyModifierFlags
        var characters: String
    }

    /// ⌥ keys down (raw HID usages), as passed to the Mac.
    private(set) var optionKeys: Set<Int> = []
    /// ⌘ stands in for ⌥ on the Mac (the switcher is open).
    private(set) var switching = false

    private static let options: Set<UIKeyboardHIDUsage> = [.keyboardLeftAlt, .keyboardRightAlt]

    /// What to send for one hardware key event.
    mutating func map(_ e: Event) -> [Event] {
        if Self.options.contains(e.usage) {
            if e.down {
                optionKeys.insert(e.usage.rawValue)
                return switching ? [] : [e]               // ⌘ already stands in
            }
            optionKeys.remove(e.usage.rawValue)
            guard switching else { return [e] }
            guard optionKeys.isEmpty else { return [] }
            switching = false
            return [Event(down: false, usage: .keyboardLeftGUI, flags: [], characters: "")]
        }
        if !switching, e.down, e.usage == .keyboardTab, !optionKeys.isEmpty,
           e.flags.isDisjoint(with: [.command, .control]) {
            switching = true
            var out = optionKeys.sorted().compactMap(UIKeyboardHIDUsage.init(rawValue:)).map {
                Event(down: false, usage: $0, flags: [], characters: "")
            }
            out.append(Event(down: true, usage: .keyboardLeftGUI, flags: Self.swapped(e.flags), characters: ""))
            out.append(Self.rewritten(e))
            return out
        }
        return switching ? [Self.rewritten(e)] : [e]
    }

    /// Focus lost / keys released: start over.
    mutating func reset() { self = AppSwitcherChord() }

    private static func swapped(_ flags: UIKeyModifierFlags) -> UIKeyModifierFlags {
        var f = flags
        f.remove(.alternate)
        f.insert(.command)
        return f
    }

    private static func rewritten(_ e: Event) -> Event {
        var e = e
        e.flags = swapped(e.flags)
        return e
    }
}
