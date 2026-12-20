#if !os(tvOS)
import Combine
import GameController
import SwiftUI

/// A keyboard mapping list for a host navigation stack. The host can supply
/// its own persistence layer and rebuild its controller after edits.
public struct KeyboardMappingEditor: View {
    private let base: KeyboardControllerMap
    private let actions: [KeyboardControllerAction]
    private let label: (KeyboardControllerAction) -> String
    private let save: (KeyboardControllerMap.Overrides) -> Void
    @State private var map: KeyboardControllerMap
    @State private var capture: KeyboardControllerAction?
    @State private var token = UUID()
    @State private var session: KeyboardCaptureSession?
    @State private var connected = GCKeyboard.coalesced?.keyboardInput != nil
    @Environment(\.scenePhase) private var phase

    public init(base: KeyboardControllerMap = .standard,
                actions: [KeyboardControllerAction] = KeyboardControllerAction.allCases,
                label: @escaping (KeyboardControllerAction) -> String = { $0.displayName },
                current: KeyboardControllerMap? = nil,
                save: ((KeyboardControllerMap.Overrides) -> Void)? = nil) {
        self.base = base
        self.actions = actions
        self.label = label
        self.save = save ?? { UserDefaults.standard.set($0, forKey: base.storageKey) }
        _map = State(initialValue: current ?? base.stored())
    }

    public var body: some View {
        List {
            Section {
                if !connected { Text("Connect a keyboard to change bindings.") }
                ForEach(actions, id: \.rawValue) { action in
                    Button {
                        if capture == action { finish() } else { begin(action) }
                    } label: {
                        HStack {
                            Text(label(action))
                            Spacer()
                            Text(capture == action ? "Press a key…" : names(action))
                                .foregroundStyle(capture == action ? Color.accentColor : Color.secondary)
                        }
                    }
                    .disabled(!connected)
                }
            } footer: {
                Text("Select an action, then press and release a key. Assigning a key moves it from its previous action. Delete restores the default. Select the same row to cancel.")
            }
            Button("Reset All to Defaults", role: .destructive) {
                finish()
                map = base
                save([:])
            }
        }
        .navigationTitle("Keyboard Mapping")
        .onDisappear { finish() }
        .onChange(of: phase) { _, phase in if phase != .active { finish() } }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidDisconnect)
            .merge(with: NotificationCenter.default.publisher(for: .GCKeyboardDidConnect))
            .receive(on: DispatchQueue.main)) { _ in
                // The host may already have installed a replacement handler.
                finish()
                connected = GCKeyboard.coalesced?.keyboardInput != nil
            }
    }

    private func names(_ action: KeyboardControllerAction) -> String {
        let keys = map.keys(for: action)
        return keys.isEmpty ? "Unassigned" : keys.map { key in
            let button = GCKeyboard.coalesced?.keyboardInput?.button(forKeyCode: key)
            return button?.localizedName ?? button?.aliases.sorted().first ?? "Key \(key.rawValue)"
        }.joined(separator: ", ")
    }

    private func begin(_ action: KeyboardControllerAction) {
        finish()
        guard let keyboard = GCKeyboard.coalesced?.keyboardInput else { return }
        capture = action
        let request = token
        session = KeyboardCaptureSession(input: keyboard) { key in
            guard token == request, capture == action, session?.installed == true else { return }
            finish()
            let keys = key == .deleteOrBackspace ? base.keys(for: action) : [key]
            map.assign(keys, to: action)
            save(map.overrides(relativeTo: base))
        }
    }

    private func finish() {
        token = UUID()
        session?.finish()
        session = nil
        capture = nil
    }
}

/// Consume complete key pairs. Only releases of keys held before capture
/// belong to gameplay. Wait for overlapping presses to end before restoring it.
struct KeyboardCaptureState {
    enum Event: Equatable {
        case consume
        case forwardRelease
        case bind(GCKeyCode)
    }

    private var captured: Set<GCKeyCode> = []
    private var candidate: GCKeyCode?

    mutating func update(_ key: GCKeyCode, down: Bool, command: Bool) -> Event {
        if down {
            if captured.insert(key).inserted, !command, key != .leftGUI, key != .rightGUI, candidate == nil {
                candidate = key
            }
            return .consume
        }
        guard captured.remove(key) != nil else { return .forwardRelease }
        guard captured.isEmpty, let candidate else { return .consume }
        self.candidate = nil
        return .bind(candidate)
    }
}

/// A Swift closure read back through Objective-C need not have stable identity.
/// Keep a weak reference to an object retained only by the installed callback.
/// Replacing the callback drops that reference, even on the same keyboard.
private final class KeyboardCaptureSession {
    private final class Handler {
        var state = KeyboardCaptureState()
        let previous: GCKeyboardValueChangedHandler?
        init(previous: GCKeyboardValueChangedHandler?) { self.previous = previous }
    }

    private weak var input: GCKeyboardInput?
    private weak var handler: Handler?
    var installed: Bool { handler != nil }

    init(input: GCKeyboardInput, receive: @escaping @MainActor @Sendable (GCKeyCode) -> Void) {
        self.input = input
        let handler = Handler(previous: input.keyChangedHandler)
        self.handler = handler
        input.keyChangedHandler = { keyboard, button, key, down in
            let command = keyboard.button(forKeyCode: .leftGUI)?.isPressed == true
                || keyboard.button(forKeyCode: .rightGUI)?.isPressed == true
            switch handler.state.update(key, down: down, command: command) {
            case .consume: break
            case .forwardRelease: handler.previous?(keyboard, button, key, false)
            case .bind(let captured): DispatchQueue.main.async { receive(captured) }
            }
        }
    }

    func finish() {
        guard let input, let handler else { return }
        input.keyChangedHandler = handler.previous
        self.handler = nil
    }
}
#endif
