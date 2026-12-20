import GameController
import GamepadKit
import XCTest

final class KeyboardControllerMapTests: XCTestCase {
    func testProvenanceOverridesPreserveAliasesAndExplicitlyUnboundActions() {
        let base = KeyboardControllerMap.standard
        let overrides = ["buttonA": [GCKeyCode.keyJ.rawValue], "l2": []]
        let map = base.applying(overrides)
        XCTAssertEqual(map.keys(for: .buttonA), [.keyJ])
        XCTAssertEqual(map.keys(for: .buttonB), [.keyF, .escape])
        XCTAssertEqual(map.keys(for: .l2), [])
        XCTAssertEqual(map.overrides(relativeTo: base), overrides)
        XCTAssertEqual(base.applying([:]), base)
    }

    func testMovingKeyAndRestoringDefault() {
        let base = KeyboardControllerMap.console
        var map = base
        map.assign([.keyC], to: .buttonA, among: [.buttonA, .buttonB])
        XCTAssertEqual(map.keys(for: .buttonB), [])
        XCTAssertEqual(base.applying(map.overrides(relativeTo: base)), map)
        map.assign(base.keys(for: .buttonB), to: .buttonB, among: [.buttonA, .buttonB])
        XCTAssertEqual(map.keys(for: .buttonA), [])
    }

    func testAliasesAndShortcutKeyUp() {
        var state = KeyboardGamepadState()
        state.update(.spacebar, down: true, command: false, map: .standard)
        state.update(.returnOrEnter, down: true, command: false, map: .standard)
        state.update(.spacebar, down: false, command: false, map: .standard)
        XCTAssertEqual(state.pressed, [.buttonA])
        XCTAssertFalse(state.update(.keyS, down: true, command: true, map: .standard))
        XCTAssertFalse(state.update(.keyS, down: false, command: false, map: .standard))
        XCTAssertEqual(state.pressed, [.buttonA])
        state.reset()
        XCTAssertTrue(state.pressed.isEmpty)
    }

    func testConsolePersistence() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["start": [GCKeyCode.keyP.rawValue]], forKey: KeyboardControllerMap.defaultsKey)
        let map = KeyboardControllerMap.console.stored(in: defaults)
        var state = KeyboardGamepadState()
        state.update(.keyP, down: true, command: false, map: map)
        state.update(.keyI, down: true, command: false, map: map)
        XCTAssertEqual(state.pressed, [.start, .leftStickUp])
    }
}
