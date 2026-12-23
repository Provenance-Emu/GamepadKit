#if canImport(UIKit) && !os(tvOS) && !os(watchOS)
import GameController
import GamepadMapping
import UIKit

/// Asks the user to add the app to Home Button Overrides, and takes them to the setting.
///
/// Start one at launch:
///
///     HomeButtonOverridePrompter.shared.start()
///
/// It asks when a pad with a Home button is connected, the setting exists and the app is
/// not on the list. "Not Now" holds for two weeks, "Don't Ask Again" for good. Before
/// iOS 27 it does nothing.
@MainActor
public final class HomeButtonOverridePrompter {
    /// The alert's wording. `%@` in ``message`` is the app's name.
    public struct Strings: Sendable {
        public var title = "Use the Controller Home Button"
        public var message = "iOS keeps your controller's Home button for the Game Overlay. To use it in %@, add %@ to Home Button Overrides in Settings > General > Game Controller."
        public var openSettings = "Open Settings"
        public var notNow = "Not Now"
        public var neverAsk = "Don't Ask Again"

        public init() {}
    }

    public static let shared = HomeButtonOverridePrompter()

    public var strings = Strings()
    public var policy = HomeButtonOverridePromptPolicy()
    public var store = HomeButtonOverridePromptStore()
    /// Return false to hold the prompt back, for example while a game is running. It is
    /// tried again when the app next becomes active or a pad connects.
    public var canPrompt: @MainActor () -> Bool = { true }
    /// The view controller that presents the alert. Defaults to the topmost one of the
    /// active scene's key window.
    public var presenter: @MainActor () -> UIViewController? = { HomeButtonOverridePrompter.topViewController() }

    private let override: HomeButtonOverride
    private var appName = ""
    private var observers: [NSObjectProtocol] = []
    private var isPresenting = false

    public init(override: HomeButtonOverride = .shared) {
        self.override = override
    }

    /// Begins watching for the moment to ask. Safe to call more than once. `appName`
    /// defaults to the bundle's display name, which is how Settings lists the app.
    public func start(appName: String? = nil) {
        let info = Bundle.main.infoDictionary
        self.appName = appName ?? info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String ?? "this app"
        guard HomeButtonOverride.isSupported, observers.isEmpty else { return }
        let center = NotificationCenter.default
        for name in [Notification.Name.GCControllerDidConnect, UIApplication.didBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.promptSoon() }
            })
        }
        promptSoon()
    }

    /// Asks now if the policy allows it. Returns whether the alert was shown.
    @discardableResult
    public func promptIfNeeded() -> Bool {
        guard !isPresenting, UIApplication.shared.applicationState == .active, canPrompt() else { return false }
        guard policy.shouldPrompt(status: override.status,
                                  padHasHomeButton: HomeButtonOverride.connectedPadHasHomeButton,
                                  neverAsk: store.neverAsk, lastPrompt: store.lastPrompt),
              let presenter = presenter(), presenter.presentedViewController == nil else { return false }
        isPresenting = true
        store.lastPrompt = Date()
        presenter.present(makeAlert(), animated: true)
        return true
    }

    /// The alert on its own, for an app that presents it itself (a settings row, say).
    public func makeAlert() -> UIAlertController {
        let message = strings.message.replacingOccurrences(of: "%@", with: appName)
        let alert = UIAlertController(title: strings.title, message: message, preferredStyle: .alert)
        let open = UIAlertAction(title: strings.openSettings, style: .default) { [weak self] _ in
            self?.isPresenting = false
            self?.override.openSettings()
        }
        alert.addAction(open)
        alert.addAction(UIAlertAction(title: strings.notNow, style: .cancel) { [weak self] _ in
            self?.isPresenting = false
        })
        alert.addAction(UIAlertAction(title: strings.neverAsk, style: .destructive) { [weak self] _ in
            self?.isPresenting = false
            self?.store.neverAsk = true
        })
        alert.preferredAction = open
        return alert
    }

    /// A pad that has just connected has not always published its buttons, and a launch
    /// alert must not race the app's first screen.
    private func promptSoon() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            self?.promptIfNeeded()
        }
    }

    public static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = (scene?.keyWindow ?? scene?.windows.first { $0.isKeyWindow })?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
#endif
