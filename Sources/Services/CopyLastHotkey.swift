import AppKit
import Carbon.HIToolbox

/// Global hotkey that copies the most recent transcription to the clipboard.
///
/// Uses a Carbon hotkey rather than `HotkeyManager`'s event tap: the key press is swallowed instead
/// of also reaching the frontmost app, and no Accessibility permission is needed.
@MainActor
final class CopyLastHotkey: ObservableObject {
    static let shared = CopyLastHotkey()

    /// Ctrl+Option+C
    nonisolated static let defaultCombo = CustomHotkeyCombo(
        triggerKeycode: Int64(kVK_ANSI_C),
        triggerIsModifier: false,
        requiredModifierFlags: CGEventFlags.maskControl.rawValue | CGEventFlags.maskAlternate.rawValue,
        displayName: "Ctrl + Option + C"
    )

    nonisolated static let comboKey = "copyLastHotkeyCombo"
    nonisolated static let enabledKey = "copyLastHotkeyEnabled"

    @Published private(set) var combo: CustomHotkeyCombo
    @Published private(set) var isEnabled: Bool
    /// True when macOS refused the combo, usually because another app already owns it.
    @Published private(set) var registrationFailed = false

    private let defaults: UserDefaults
    private var action: (() -> Void)?
    private var isSuspended = false
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        combo = defaults.data(forKey: Self.comboKey)
            .flatMap { try? JSONDecoder().decode(CustomHotkeyCombo.self, from: $0) } ?? Self.defaultCombo
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    func start(action: @escaping () -> Void) {
        self.action = action
        installHandlerIfNeeded()
        updateRegistration()
    }

    func setCombo(_ newCombo: CustomHotkeyCombo) {
        combo = newCombo
        if let data = try? JSONEncoder().encode(newCombo) {
            defaults.set(data, forKey: Self.comboKey)
        }
        updateRegistration()
    }

    /// Compares keys only: every `CustomHotkeyCombo` gets its own random `id`.
    var isDefaultCombo: Bool {
        combo.triggerKeycode == Self.defaultCombo.triggerKeycode
            && combo.requiredModifierFlags == Self.defaultCombo.requiredModifierFlags
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        defaults.set(enabled, forKey: Self.enabledKey)
        updateRegistration()
    }

    /// Release the hotkey while a new combo is being captured, so the press reaches the capture field.
    func setSuspended(_ suspended: Bool) {
        isSuspended = suspended
        updateRegistration()
    }

    // MARK: - Validation

    /// Why a combo can't be used for this hotkey, or nil if it can.
    nonisolated static func problem(
        with combo: CustomHotkeyCombo,
        dictationHotkey: HotkeyOption,
        dictationCombo: CustomHotkeyCombo?
    ) -> String? {
        if combo.triggerIsModifier {
            return "Add a regular key, for example Ctrl + Option + C."
        }

        let flags = CGEventFlags(rawValue: combo.requiredModifierFlags)
        if !functionKeycodes.contains(combo.triggerKeycode) {
            // Shift alone would swallow capital letters; Cmd alone would break Copy, Paste and the like.
            if flags.isDisjoint(with: [.maskControl, .maskAlternate, .maskCommand]) {
                return "Add Ctrl, Option or Cmd so the hotkey doesn't get in the way of typing."
            }
            if flags == .maskCommand {
                return "Cmd shortcuts are used by apps. Add Ctrl, Option or Shift."
            }
        }

        if conflicts(combo, dictationHotkey: dictationHotkey, dictationCombo: dictationCombo) {
            return "This would also trigger the dictation hotkey."
        }
        return nil
    }

    /// Mirrors how `HotkeyManager` matches keys: extra modifiers don't stop the dictation hotkey.
    private nonisolated static func conflicts(
        _ combo: CustomHotkeyCombo,
        dictationHotkey: HotkeyOption,
        dictationCombo: CustomHotkeyCombo?
    ) -> Bool {
        let flags = CGEventFlags(rawValue: combo.requiredModifierFlags)
        switch dictationHotkey {
        case .fnKey, .rightOption, .rightCommand:
            return false
        case .hyperKey:
            return flags.contains([.maskControl, .maskAlternate, .maskCommand, .maskShift])
        case .ctrlOptionSpace:
            return combo.triggerKeycode == Int64(kVK_Space) && flags.contains([.maskControl, .maskAlternate])
        case .custom:
            guard let dictationCombo, !dictationCombo.triggerIsModifier else { return false }
            return combo.triggerKeycode == dictationCombo.triggerKeycode
                && flags.contains(CGEventFlags(rawValue: dictationCombo.requiredModifierFlags))
        }
    }

    private nonisolated static let functionKeycodes: Set<Int64> = Set([
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8,
        kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15
    ].map { Int64($0) })

    nonisolated static func carbonModifiers(from rawFlags: UInt64) -> UInt32 {
        let flags = CGEventFlags(rawValue: rawFlags)
        var result = 0
        if flags.contains(.maskControl) { result |= controlKey }
        if flags.contains(.maskAlternate) { result |= optionKey }
        if flags.contains(.maskShift) { result |= shiftKey }
        if flags.contains(.maskCommand) { result |= cmdKey }
        return UInt32(result)
    }

    // MARK: - Carbon

    private func updateRegistration() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        registrationFailed = false
        guard action != nil, isEnabled, !isSuspended else { return }

        let id = EventHotKeyID(signature: OSType(0x5350_324C), id: 1)  // 'SP2L'
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(combo.triggerKeycode),
            Self.carbonModifiers(from: combo.requiredModifierFlags),
            id,
            GetEventDispatcherTarget(),
            0,
            &ref
        )
        if status == noErr {
            hotKeyRef = ref
        } else {
            registrationFailed = true
        }
    }

    private func installHandlerIfNeeded() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // This is the app's only Carbon hotkey, so there is no need to inspect the event's hotkey ID.
        // Carbon delivers these events on the main thread.
        InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, _, _ in
                MainActor.assumeIsolated { CopyLastHotkey.shared.handlePress() }
                return noErr
            },
            1,
            &spec,
            nil,
            &handlerRef
        )
    }

    private func handlePress() {
        // The dictation hotkey can be changed to a clashing one later; dictation wins then.
        guard Self.problem(
            with: combo,
            dictationHotkey: HotkeyOption.saved,
            dictationCombo: HotkeyOption.activeCustomCombo
        ) == nil else { return }
        action?()
    }
}
