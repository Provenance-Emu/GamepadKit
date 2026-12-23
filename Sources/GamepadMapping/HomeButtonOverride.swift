import Foundation

/// Whether the system hands a controller's Home button to the app.
///
/// iOS 27 added Settings > General > Game Controller > Home Button Overrides: a list of
/// apps that receive Home button presses. For every other app the press opens the Game
/// Overlay (or Games) and never reaches the app, whatever the app asks for. Only the
/// user can add an app to the list.
@frozen public enum HomeButtonOverrideStatus: Equatable, Sendable {
    /// The OS has no such setting (before iOS 27, and every tvOS): nothing to ask for.
    case unsupported
    /// The setting could not be read. The system only answers while a controller is
    /// connected and the app is allowed to read settings.
    case unavailable
    /// The app is on the list: Home reaches it once it disables the system gesture.
    case enabled
    /// The app is not on the list: the system keeps the Home button.
    case notEnabled
    /// A value this version does not know. Treated as nothing to ask for.
    case unknown

    /// Whether asking the user to change the setting could help.
    public var needsUserAction: Bool { self == .notEnabled }
}

/// Decides when an app asks the user to add it to Home Button Overrides.
///
/// The ask is only useful when the setting exists and is off, and a connected pad has a
/// Home button. It is not repeated within ``retryInterval`` of the last ask, and never
/// after the user chose not to be asked again.
public struct HomeButtonOverridePromptPolicy: Equatable, Sendable {
    /// How long "Not Now" holds.
    public var retryInterval: TimeInterval

    public init(retryInterval: TimeInterval = 14 * 24 * 60 * 60) {
        self.retryInterval = retryInterval
    }

    public func shouldPrompt(status: HomeButtonOverrideStatus, padHasHomeButton: Bool,
                             neverAsk: Bool, lastPrompt: Date?, now: Date = Date()) -> Bool {
        guard status.needsUserAction, padHasHomeButton, !neverAsk else { return false }
        guard let lastPrompt else { return true }
        // A clock set backwards must not silence the prompt for good.
        return now < lastPrompt || now.timeIntervalSince(lastPrompt) >= retryInterval
    }
}

/// Where the prompt keeps what the user answered.
public struct HomeButtonOverridePromptStore: @unchecked Sendable {
    public static let neverAskKey = "GamepadKit.homeButtonOverride.neverAsk"
    public static let lastPromptKey = "GamepadKit.homeButtonOverride.lastPrompt"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var neverAsk: Bool {
        get { defaults.bool(forKey: Self.neverAskKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.neverAskKey) }
    }

    public var lastPrompt: Date? {
        get { defaults.object(forKey: Self.lastPromptKey) as? Date }
        nonmutating set { defaults.set(newValue, forKey: Self.lastPromptKey) }
    }

    /// Forgets both answers, so the prompt can appear again.
    public func reset() {
        defaults.removeObject(forKey: Self.neverAskKey)
        defaults.removeObject(forKey: Self.lastPromptKey)
    }
}
