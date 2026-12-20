import Foundation
import GameController

/// A remappable action on the virtual keyboard-controller.
public enum KeyboardControllerAction: String, CaseIterable, Codable, Sendable {
    case dpadUp, dpadDown, dpadLeft, dpadRight
    case leftStickUp, leftStickDown, leftStickLeft, leftStickRight
    case rightStickUp, rightStickDown, rightStickLeft, rightStickRight
    case buttonA, buttonB, buttonX, buttonY
    case l1, l2, r1, r2, l3, r3
    case menu, options, select, start

    public var displayName: String {
        switch self {
        case .dpadUp: return "D-Pad Up"
        case .dpadDown: return "D-Pad Down"
        case .dpadLeft: return "D-Pad Left"
        case .dpadRight: return "D-Pad Right"
        case .leftStickUp: return "Left Stick Up"
        case .leftStickDown: return "Left Stick Down"
        case .leftStickLeft: return "Left Stick Left"
        case .leftStickRight: return "Left Stick Right"
        case .rightStickUp: return "Right Stick Up"
        case .rightStickDown: return "Right Stick Down"
        case .rightStickLeft: return "Right Stick Left"
        case .rightStickRight: return "Right Stick Right"
        case .buttonA: return "A"
        case .buttonB: return "B"
        case .buttonX: return "X"
        case .buttonY: return "Y"
        case .l1: return "L1"
        case .l2: return "L2"
        case .r1: return "R1"
        case .r2: return "R2"
        case .l3: return "L3"
        case .r3: return "R3"
        case .menu: return "Menu"
        case .options: return "Options"
        case .select: return "Select"
        case .start: return "Start"
        }
    }
}

/// A physical key layout. An explicit empty binding means unassigned.
public struct KeyboardControllerMap: Sendable, Equatable {
    private var bindings: [KeyboardControllerAction: [GCKeyCode]]

    /// Provenance’s original layout.
    public static let standard = KeyboardControllerMap(bindings: [
        .dpadUp: [.upArrow], .dpadDown: [.downArrow], .dpadLeft: [.leftArrow], .dpadRight: [.rightArrow],
        .leftStickUp: [.keyW], .leftStickDown: [.keyS], .leftStickLeft: [.keyA], .leftStickRight: [.keyD],
        .rightStickUp: [.equalSign, .keyO], .rightStickDown: [.hyphen, .keyL],
        .rightStickLeft: [.openBracket, .keyK], .rightStickRight: [.closeBracket, .semicolon],
        .buttonA: [.spacebar, .returnOrEnter], .buttonB: [.keyF, .escape],
        .buttonX: [.keyQ], .buttonY: [.keyE],
        .l1: [.tab, .capsLock], .l2: [.leftShift],
        .r1: [.keyR], .r2: [.keyV],
        .l3: [.keyX], .r3: [.keyC],
        .menu: [.graveAccentAndTilde], .options: [.one, .keyU],
        .select: [.slash], .start: [.rightShift]
    ])

    public let storageKey: String

    public init(bindings: [KeyboardControllerAction: [GCKeyCode]], storageKey: String = KeyboardControllerMap.defaultsKey) {
        self.storageKey = storageKey
        self.bindings = bindings
    }

    /// Shared Dreamcast and GameCube layout. Apps choose the actions they support.
    public static let console = KeyboardControllerMap(bindings: [
        .dpadUp: [.upArrow], .dpadDown: [.downArrow], .dpadLeft: [.leftArrow], .dpadRight: [.rightArrow],
        .leftStickUp: [.keyI], .leftStickDown: [.keyK], .leftStickLeft: [.keyJ], .leftStickRight: [.keyL],
        .rightStickUp: [.keyT], .rightStickDown: [.keyG], .rightStickLeft: [.keyR], .rightStickRight: [.keyH],
        .buttonA: [.keyX], .buttonB: [.keyC], .buttonX: [.keyS], .buttonY: [.keyD],
        .l2: [.keyF], .r2: [.keyV], .r1: [.keyZ], .start: [.returnOrEnter],
        .select: [.keyA], .menu: [.tab]
    ], storageKey: "keyboardControllerBindings.console")

    public typealias Overrides = [String: [Int]]
    public static let defaultsKey = "keyboardControllerBindings"

    public func applying(_ overrides: Overrides) -> Self {
        var map = self
        for (name, codes) in overrides {
            guard let action = KeyboardControllerAction(rawValue: name) else { continue }
            map.bindings[action] = codes.map { GCKeyCode(rawValue: $0) }
        }
        return map
    }

    public func overrides(relativeTo base: Self) -> Overrides {
        var result: Overrides = [:]
        for action in KeyboardControllerAction.allCases {
            let codes = keys(for: action)
            guard codes != base.keys(for: action) else { continue }
            result[action.rawValue] = codes.map(\.rawValue)
        }
        return result
    }

    public func stored(in defaults: UserDefaults = .standard) -> Self {
        applying(defaults.dictionary(forKey: storageKey) as? Overrides ?? [:])
    }

    public func keys(for action: KeyboardControllerAction) -> [GCKeyCode] {
        bindings[action] ?? []
    }

    public mutating func set(keys: [GCKeyCode], for action: KeyboardControllerAction) {
        bindings[action] = keys
    }

    /// Move a key instead of triggering two actions on the same press.
    public mutating func assign(_ keys: [GCKeyCode], to action: KeyboardControllerAction,
                                among actions: [KeyboardControllerAction]) {
        for other in actions where other != action {
            bindings[other]?.removeAll { keys.contains($0) }
        }
        bindings[action] = keys
    }
}

/// Keep one instance per keyboard. A shortcut stays suppressed until key-up,
/// even when Command is released first. Two aliases can hold one action down.
public struct KeyboardGamepadState: Sendable {
    private var held: Set<GCKeyCode> = []
    private var shortcuts: Set<GCKeyCode> = []
    public private(set) var pressed: Set<KeyboardControllerAction> = []

    public init() {}

    /// Returns false for a system shortcut, including its release.
    @discardableResult
    public mutating func update(_ key: GCKeyCode, down: Bool, command: Bool,
                                map: KeyboardControllerMap) -> Bool {
        if down {
            if shortcuts.contains(key) { return false }
            if command && !held.contains(key) {
                shortcuts.insert(key)
                return false
            }
            held.insert(key)
        } else {
            if shortcuts.remove(key) != nil { return false }
            held.remove(key)
        }
        pressed = Set(KeyboardControllerAction.allCases.filter { action in
            map.keys(for: action).contains(where: held.contains)
        })
        return true
    }

    public mutating func reset() { self = Self() }
}
