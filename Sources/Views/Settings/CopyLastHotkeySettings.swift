import SwiftUI

/// Settings for the global "copy last transcription" hotkey.
struct CopyLastHotkeySettings: View {
    @ObservedObject private var hotkey = CopyLastHotkey.shared
    @AppStorage(TranscriptionHistoryState.historyEnabledKey) private var historyEnabled: Bool = true

    /// Owned by the parent so that only one key capture runs at a time.
    @Binding var isCapturing: Bool
    let dictationHotkey: HotkeyOption
    let dictationCombo: CustomHotkeyCombo?
    let onBeginCapture: () -> Void

    @State private var rejection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Copy last transcription with a hotkey", isOn: Binding(
                get: { hotkey.isEnabled },
                set: { enabled in
                    // The capture field disappears with the toggle, so don't leave hotkeys suspended
                    if isCapturing { endCapture() }
                    hotkey.setEnabled(enabled)
                }
            ))

            Text("Copies your most recent transcription from any app. Useful when the text was dictated with no text field in focus.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if hotkey.isEnabled {
                Divider()

                if isCapturing {
                    captureField
                } else {
                    HStack {
                        Text(hotkey.combo.displayName)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        if !hotkey.isDefaultCombo {
                            Button("Reset") {
                                rejection = nil
                                hotkey.setCombo(CopyLastHotkey.defaultCombo)
                            }
                        }
                        Button("Change...") {
                            rejection = nil
                            onBeginCapture()
                            isCapturing = true
                            postCapturing(true)
                        }
                    }
                    .buttonStyle(.bordered)
                }

                if let warning {
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private var captureField: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.accentColor, lineWidth: 1)

                KeyCaptureView(isCapturing: true, onCapture: capture, onCancel: endCapture)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Text("Press a combo (Esc to cancel)...")
                    .foregroundStyle(.secondary)
                    .font(.system(.body, design: .monospaced))
            }
            .frame(height: 28)

            Button("Cancel", action: endCapture)
                .buttonStyle(.bordered)
        }
    }

    private var warning: String? {
        if let rejection { return rejection }
        if !historyEnabled { return "History is turned off, so there is nothing to copy." }
        if hotkey.registrationFailed { return "macOS didn't accept this hotkey. Another app may be using it." }
        return CopyLastHotkey.problem(
            with: hotkey.combo,
            dictationHotkey: dictationHotkey,
            dictationCombo: dictationCombo
        )
    }

    private func capture(_ captured: CapturedCombo) {
        let combo = CustomHotkeyCombo(
            triggerKeycode: captured.triggerKeycode,
            triggerIsModifier: captured.triggerIsModifier,
            requiredModifierFlags: captured.requiredModifierFlags,
            displayName: captured.displayName
        )
        rejection = CopyLastHotkey.problem(
            with: combo,
            dictationHotkey: dictationHotkey,
            dictationCombo: dictationCombo
        )
        if rejection == nil {
            hotkey.setCombo(combo)
        }
        endCapture()
    }

    private func endCapture() {
        isCapturing = false
        postCapturing(false)
    }

    private func postCapturing(_ capturing: Bool) {
        NotificationCenter.default.post(
            name: .hotkeyCaptureModeChanged,
            object: nil,
            userInfo: ["capturing": capturing]
        )
    }
}
