import GameController
@testable import GamepadKit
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
        map.assign([.keyC], to: .buttonA)
        XCTAssertEqual(map.keys(for: .buttonB), [])
        XCTAssertEqual(base.applying(map.overrides(relativeTo: base)), map)
        map.assign(base.keys(for: .buttonB), to: .buttonB)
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
        defaults.set(["start": [GCKeyCode.keyP.rawValue]], forKey: KeyboardControllerMap.console.storageKey)
        let map = KeyboardControllerMap.console.stored(in: defaults)
        var state = KeyboardGamepadState()
        state.update(.keyP, down: true, command: false, map: map)
        state.update(.keyI, down: true, command: false, map: map)
        XCTAssertEqual(state.pressed, [.start, .leftStickUp])
    }

    func testSparseMapRoundTripsMissingActionsAsUnbound() {
        let sparse = KeyboardControllerMap(bindings: [.buttonA: [.keyR]])
        let base = KeyboardControllerMap.standard
        let overrides = sparse.overrides(relativeTo: base)
        XCTAssertEqual(overrides["buttonB"], [])
        let restored = base.applying(overrides)
        for action in KeyboardControllerAction.allCases {
            XCTAssertEqual(restored.keys(for: action), sparse.keys(for: action))
        }
    }

    func testResettingConsoleDoesNotEraseStandardBindings() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let standard = KeyboardControllerMap.standard
        let console = KeyboardControllerMap.console
        defaults.set(["buttonA": [GCKeyCode.keyR.rawValue]], forKey: standard.storageKey)
        defaults.set(["buttonA": [GCKeyCode.keyP.rawValue]], forKey: console.storageKey)
        XCTAssertEqual(console.stored(in: defaults).keys(for: .buttonA), [.keyP])
        defaults.removeObject(forKey: console.storageKey)
        XCTAssertEqual(standard.stored(in: defaults).keys(for: .buttonA), [.keyR])
        XCTAssertEqual(console.stored(in: defaults), console)
    }

    func testRebindingAlsoClearsHiddenActions() {
        var map = KeyboardControllerMap.standard
        map.assign([.keyW], to: .buttonA)
        var state = KeyboardGamepadState()
        state.update(.keyW, down: true, command: false, map: map)
        XCTAssertEqual(state.pressed, [.buttonA])
        state.reset()
        XCTAssertFalse(state.update(.keyW, down: false, command: false, map: map))
    }

    #if !os(tvOS)
    func testCaptureForwardsOnlyReleasesOfPreviouslyHeldKeys() {
        var capture = KeyboardCaptureState()
        XCTAssertEqual(capture.update(.keyW, down: false, command: false), .forwardRelease)
        XCTAssertEqual(capture.update(.keyS, down: true, command: true), .consume)
        XCTAssertEqual(capture.update(.keyS, down: false, command: false), .consume)
        XCTAssertEqual(capture.update(.keyX, down: true, command: false), .consume)
        XCTAssertEqual(capture.update(.keyY, down: true, command: false), .consume)
        XCTAssertEqual(capture.update(.keyX, down: false, command: false), .consume)
        XCTAssertEqual(capture.update(.keyY, down: false, command: false), .bind(.keyX))
    }
    #endif
}
