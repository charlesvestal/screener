import UIKit
import XCTest
@testable import Screener

/// ⌥Tab → the Mac's ⌘Tab switcher (AppSwitcherChord).
final class AppSwitcherChordTests: XCTestCase {
    typealias E = AppSwitcherChord.Event

    private func down(_ u: UIKeyboardHIDUsage, _ f: UIKeyModifierFlags = []) -> E {
        E(down: true, usage: u, flags: f, characters: "")
    }

    private func up(_ u: UIKeyboardHIDUsage, _ f: UIKeyModifierFlags = []) -> E {
        E(down: false, usage: u, flags: f, characters: "")
    }

    func testOptionTabHoldsCommandUntilOptionIsReleased() {
        var c = AppSwitcherChord()
        XCTAssertEqual(c.map(down(.keyboardLeftAlt, .alternate)), [down(.keyboardLeftAlt, .alternate)])
        XCTAssertEqual(c.map(down(.keyboardTab, .alternate)), [
            up(.keyboardLeftAlt), down(.keyboardLeftGUI, .command), down(.keyboardTab, .command),
        ])
        XCTAssertEqual(c.map(up(.keyboardTab, .alternate)), [up(.keyboardTab, .command)])
        // A second Tab and ⇧Tab step through the switcher with ⌘.
        XCTAssertEqual(c.map(down(.keyboardTab, .alternate)), [down(.keyboardTab, .command)])
        XCTAssertEqual(c.map(down(.keyboardLeftShift, [.alternate, .shift])),
                       [down(.keyboardLeftShift, [.command, .shift])])
        XCTAssertEqual(c.map(up(.keyboardLeftAlt)), [up(.keyboardLeftGUI)])
        XCTAssertFalse(c.switching)
    }

    func testOtherOptionChordsAreUntouched() {
        var c = AppSwitcherChord()
        _ = c.map(down(.keyboardLeftAlt, .alternate))
        XCTAssertEqual(c.map(down(.keyboardLeftArrow, .alternate)), [down(.keyboardLeftArrow, .alternate)])
        XCTAssertEqual(c.map(down(.keyboardDeleteOrBackspace, .alternate)),
                       [down(.keyboardDeleteOrBackspace, .alternate)])
        XCTAssertEqual(c.map(up(.keyboardLeftAlt)), [up(.keyboardLeftAlt)])
        // Tab without ⌥ is a plain Tab.
        XCTAssertEqual(c.map(down(.keyboardTab)), [down(.keyboardTab)])
    }

    func testCommandOrControlWithOptionTabIsLeftAlone() {
        var c = AppSwitcherChord()
        _ = c.map(down(.keyboardLeftAlt, .alternate))
        XCTAssertEqual(c.map(down(.keyboardTab, [.alternate, .control])), [down(.keyboardTab, [.alternate, .control])])
        XCTAssertFalse(c.switching)
    }

    func testBothOptionKeysEndOnlyWhenTheLastIsReleased() {
        var c = AppSwitcherChord()
        _ = c.map(down(.keyboardLeftAlt, .alternate))
        _ = c.map(down(.keyboardRightAlt, .alternate))
        XCTAssertEqual(c.map(down(.keyboardTab, .alternate)), [
            up(.keyboardLeftAlt), up(.keyboardRightAlt), down(.keyboardLeftGUI, .command),
            down(.keyboardTab, .command),
        ])
        XCTAssertEqual(c.map(up(.keyboardRightAlt)), [])
        XCTAssertEqual(c.map(up(.keyboardLeftAlt)), [up(.keyboardLeftGUI)])
    }

    func testResetForgetsEverything() {
        var c = AppSwitcherChord()
        _ = c.map(down(.keyboardLeftAlt, .alternate))
        _ = c.map(down(.keyboardTab, .alternate))
        c.reset()
        XCTAssertEqual(c, AppSwitcherChord())
    }
}
