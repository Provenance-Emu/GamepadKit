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
    @State private var input: GCKeyboardInput?
    @State private var previous: GCKeyboardValueChangedHandler?
    @State private var connected = GCKeyboard.coalesced?.keyboardInput != nil
    @Environment(\.scenePhase) private var phase

    public init(base: KeyboardControllerMap = .standard,
                actions: [KeyboardControllerAction] = KeyboardControllerAction.allCases,
                label: @escaping (KeyboardControllerAction) -> String = { $0.displayName },
                current: KeyboardControllerMap? = nil,
                save: @escaping (KeyboardControllerMap.Overrides) -> Void = {
                    UserDefaults.standard.set($0, forKey: KeyboardControllerMap.defaultsKey)
                }) {
        self.base = base
        self.actions = actions
        self.label = label
        self.save = save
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
                Text("Select an action and press a key. Assigning a key moves it from its previous action. Delete restores the default. Select the same row to cancel.")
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
                finish(restore: false)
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
        input = keyboard
        previous = keyboard.keyChangedHandler
        let request = token
        keyboard.keyChangedHandler = { @Sendable keyboard, _, key, down in
            guard down, keyboard.button(forKeyCode: .leftGUI)?.isPressed != true,
                  keyboard.button(forKeyCode: .rightGUI)?.isPressed != true else { return }
            DispatchQueue.main.async {
                guard token == request, capture == action else { return }
                finish()
                let keys = key == .deleteOrBackspace ? base.keys(for: action) : [key]
                map.assign(keys, to: action, among: actions)
                save(map.overrides(relativeTo: base))
            }
        }
    }

    private func finish(restore: Bool = true) {
        token = UUID()
        if restore, let input, input === GCKeyboard.coalesced?.keyboardInput {
            input.keyChangedHandler = previous
        }
        input = nil
        previous = nil
        capture = nil
    }
}
#endif
