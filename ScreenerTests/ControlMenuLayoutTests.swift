import XCTest
@testable import Screener

/// The control menu's sections and tiles (ControlMenuLayout) and the
/// collapsed pill's idle look (PillAppearance).
final class ControlMenuLayoutTests: XCTestCase {
    typealias L = ControlMenuLayout

    private func all(switchMac: Bool) -> [L.Tile] {
        L.Section.allCases.flatMap { L.tiles($0, switchMac: switchMac) }
    }

    func testSectionsAreGroupedKeyboardShortcutsViewClipboardSession() {
        XCTAssertEqual(L.Section.allCases.map(\.title),
                       ["Keyboard", "Mac Shortcuts", "View", "Clipboard", "Session"])
        XCTAssertEqual(L.tiles(.keyboard, switchMac: true), [.keyboard, .typePassword])
        XCTAssertEqual(L.tiles(.view, switchMac: true),
                       [.display, .touchMode, .findCursor])
        XCTAssertEqual(L.tiles(.clipboard, switchMac: true),
                       [.getClipboard, .sendClipboard, .autoClipboard])
        XCTAssertEqual(L.tiles(.session, switchMac: true),
                       [.mute, .switchMac, .more, .disconnect])
        // The shortcuts section is the ShortcutAction grid, no tiles.
        XCTAssertTrue(L.tiles(.shortcuts, switchMac: true).isEmpty)
    }

    func testEveryTileAppearsOnceAndDisconnectIsLast() {
        let tiles = all(switchMac: true)
        for t in tiles { XCTAssertEqual(tiles.filter { $0 == t }.count, 1, "\(t)") }
        XCTAssertEqual(tiles.count, 12)
        XCTAssertEqual(tiles.last, .disconnect)
        // No section needs more than one row.
        for s in L.Section.allCases {
            XCTAssertLessThanOrEqual(L.tiles(s, switchMac: true).count, L.columns)
        }
    }

    func testSwitchMacOnlyWhenOffered() {
        let tiles = all(switchMac: false)
        XCTAssertFalse(tiles.contains(.switchMac))
        XCTAssertTrue(tiles.contains(.disconnect))
    }

    func testRarelyNeededItemsLiveUnderMore() {
        XCTAssertEqual(L.MoreItem.allCases, [.stats, .gestureHelp, .shareLog])
        XCTAssertTrue(all(switchMac: false).contains(.more))
    }

    func testIdlePillStaysFindable() {
        XCTAssertGreaterThanOrEqual(PillAppearance.idleOpacity, 0.5)
        XCTAssertLessThan(PillAppearance.idleOpacity, 1)
        XCTAssertGreaterThan(PillAppearance.ringOpacity, 0)
        XCTAssertGreaterThan(PillAppearance.shadowOpacity, 0)
    }
}
