import GameController
import GamepadMapping

/// Reads the system's Home Button Overrides setting for this app and opens it in Settings.
///
/// The setting is the user's: there is no API that adds an app to the list. An app can
/// read whether it is on it, and send the user to the right Settings screen.
///
/// Being on the list is half of it. The app also has to claim the button, which
/// ``claimHomeButton(on:)`` does:
///
///     controller.physicalInputProfile.buttons[GCInputButtonHome]?.preferredSystemGestureState = .disabled
///
/// tvOS has no such setting, and ``status`` is ``HomeButtonOverrideStatus/unsupported`` there.
@MainActor
public final class HomeButtonOverride {
    public static let shared = HomeButtonOverride()

    /// `GCControllerHomeButtonSettingsManager`, held untyped because a stored property
    /// cannot carry its availability.
    private var storedManager: Any?

    public init() {}

    /// Whether this OS has the setting at all.
    public nonisolated static var isSupported: Bool {
        #if os(tvOS)
        return false
        #else
        if #available(iOS 27.0, macOS 27.0, visionOS 27.0, *) { return true }
        return false
        #endif
    }

    /// The setting as it is now. Reads the system each time.
    public var status: HomeButtonOverrideStatus {
        #if os(tvOS)
        return .unsupported
        #else
        guard #available(iOS 27.0, macOS 27.0, visionOS 27.0, *) else { return .unsupported }
        // The system refuses the read with no controller connected.
        guard !GCController.controllers().isEmpty else { return .unavailable }
        guard let action = try? manager.controllerHomeButtonInAppAction.action else { return .unavailable }
        switch action {
        case .unavailable: return .unavailable
        case .systemDefault: return .notEnabled
        case .defer: return .enabled
        // macOS adds a case the iOS SDK does not declare, so this cannot be `@unknown`.
        default: return .unknown
        }
        #endif
    }

    /// Opens Settings on the Home Button Overrides screen. False when the OS has no such
    /// screen or the system refused, as it does with no controller connected.
    @discardableResult
    public func openSettings() -> Bool {
        #if os(tvOS)
        return false
        #else
        guard #available(iOS 27.0, macOS 27.0, visionOS 27.0, *) else { return false }
        do {
            try manager.openControllerHomeButtonSettings(for: .customizeInAppAction)
            return true
        } catch {
            return false
        }
        #endif
    }

    /// The status now, then again each time the user changes the setting. Ends at once
    /// where the OS has no setting.
    public func statusUpdates() -> AsyncStream<HomeButtonOverrideStatus> {
        AsyncStream { continuation in
            continuation.yield(status)
            #if os(tvOS)
            continuation.finish()
            #else
            guard #available(iOS 27.0, macOS 27.0, visionOS 27.0, *) else {
                continuation.finish()
                return
            }
            let updates = manager.settingsUpdates
            let task = Task { @MainActor [weak self] in
                for await _ in updates {
                    guard let self else { break }
                    continuation.yield(self.status)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
            #endif
        }
    }

    /// Whether any connected pad has a Home button.
    public nonisolated static var connectedPadHasHomeButton: Bool {
        GCController.controllers().contains { homeButton(of: $0) != nil }
    }

    /// Asks the system to leave `controller`'s Home button to the app. Takes effect only
    /// while ``status`` is ``HomeButtonOverrideStatus/enabled``, and is harmless otherwise.
    public nonisolated static func claimHomeButton(on controller: GCController) {
        guard let button = homeButton(of: controller), button.isBoundToSystemGesture else { return }
        button.preferredSystemGestureState = .disabled
    }

    private nonisolated static func homeButton(of controller: GCController) -> GCControllerButtonInput? {
        PhysicalProfileControllerRegistry.base(of: controller).physicalInputProfile.buttons[GCInputButtonHome]
    }

    #if !os(tvOS)
    @available(iOS 27.0, macOS 27.0, visionOS 27.0, *)
    private var manager: GCControllerHomeButtonSettingsManager {
        if let existing = storedManager as? GCControllerHomeButtonSettingsManager { return existing }
        let created = GCControllerHomeButtonSettingsManager()
        storedManager = created
        return created
    }
    #endif
}
