import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Speak2

final class CopyLastHotkeyTests: XCTestCase {

    private func combo(_ keycode: Int, _ flags: CGEventFlags, isModifier: Bool = false) -> CustomHotkeyCombo {
        CustomHotkeyCombo(
            triggerKeycode: Int64(keycode),
            triggerIsModifier: isModifier,
            requiredModifierFlags: flags.rawValue,
            displayName: "test"
        )
    }

    private func problem(
        _ candidate: CustomHotkeyCombo,
        dictation: HotkeyOption = .fnKey,
        dictationCombo: CustomHotkeyCombo? = nil
    ) -> String? {
        CopyLastHotkey.problem(with: candidate, dictationHotkey: dictation, dictationCombo: dictationCombo)
    }

    // MARK: - Validation

    func testDefaultComboWorksWithEveryDictationPreset() {
        for option in HotkeyOption.allCases where option != .custom {
            XCTAssertNil(problem(CopyLastHotkey.defaultCombo, dictation: option), option.rawValue)
        }
    }

    func testRejectsCombosThatWouldBreakTypingOrCommonShortcuts() {
        XCTAssertNotNil(problem(combo(kVK_RightOption, [], isModifier: true)))
        XCTAssertNotNil(problem(combo(kVK_ANSI_C, [])))
        XCTAssertNotNil(problem(combo(kVK_ANSI_C, .maskShift)))
        XCTAssertNotNil(problem(combo(kVK_ANSI_C, .maskCommand)))
    }

    func testAcceptsBareFunctionKeyAndCombinedModifiers() {
        XCTAssertNil(problem(combo(kVK_F6, [])))
        XCTAssertNil(problem(combo(kVK_ANSI_C, [.maskCommand, .maskShift])))
    }

    func testRejectsConflictWithDictationPresets() {
        XCTAssertNotNil(problem(combo(kVK_Space, [.maskControl, .maskAlternate]), dictation: .ctrlOptionSpace))
        XCTAssertNotNil(problem(
            combo(kVK_ANSI_C, [.maskControl, .maskAlternate, .maskCommand, .maskShift]),
            dictation: .hyperKey
        ))
    }

    func testRejectsConflictWithCustomDictationCombo() {
        let dictation = combo(kVK_ANSI_K, .maskControl)
        XCTAssertNotNil(problem(combo(kVK_ANSI_K, .maskControl), dictation: .custom, dictationCombo: dictation))
        // HotkeyManager ignores extra modifiers, so this triggers dictation too
        XCTAssertNotNil(problem(
            combo(kVK_ANSI_K, [.maskControl, .maskShift]), dictation: .custom, dictationCombo: dictation
        ))
        XCTAssertNil(problem(combo(kVK_ANSI_K, .maskAlternate), dictation: .custom, dictationCombo: dictation))
        XCTAssertNil(problem(combo(kVK_ANSI_J, .maskControl), dictation: .custom, dictationCombo: dictation))
    }

    func testCarbonModifiers() {
        XCTAssertEqual(CopyLastHotkey.carbonModifiers(from: 0), 0)
        XCTAssertEqual(
            CopyLastHotkey.carbonModifiers(from: CopyLastHotkey.defaultCombo.requiredModifierFlags),
            UInt32(controlKey | optionKey)
        )
        let shiftCmd: CGEventFlags = [.maskShift, .maskCommand]
        XCTAssertEqual(CopyLastHotkey.carbonModifiers(from: shiftCmd.rawValue), UInt32(shiftKey | cmdKey))
    }

    // MARK: - Persistence

    @MainActor
    func testSettingsSurviveRelaunch() throws {
        let suite = "CopyLastHotkeyTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let first = CopyLastHotkey(defaults: defaults)
        XCTAssertEqual(first.combo, CopyLastHotkey.defaultCombo)
        XCTAssertTrue(first.isEnabled)

        let custom = combo(kVK_ANSI_J, [.maskControl, .maskShift])
        first.setCombo(custom)
        first.setEnabled(false)

        let second = CopyLastHotkey(defaults: defaults)
        XCTAssertEqual(second.combo, custom)
        XCTAssertFalse(second.isEnabled)
    }

    // MARK: - Copying

    @MainActor
    func testCopiesNewestEntryAndRespectsDisabledHistory() {
        let key = TranscriptionHistoryState.historyEnabledKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }

        func entry(_ text: String) -> TranscriptionHistoryEntry {
            TranscriptionHistoryEntry(text: text, modelUsed: "test", language: .english, audioLength: nil)
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString("untouched", forType: .string)

        let history = TranscriptionHistoryState()
        UserDefaults.standard.set(true, forKey: key)
        XCTAssertFalse(history.copyLastToClipboard())
        XCTAssertEqual(pasteboard.string(forType: .string), "untouched")

        history.entries = [entry("новая"), entry("старая")]
        UserDefaults.standard.set(false, forKey: key)
        XCTAssertFalse(history.copyLastToClipboard())
        XCTAssertEqual(pasteboard.string(forType: .string), "untouched")

        UserDefaults.standard.set(true, forKey: key)
        XCTAssertTrue(history.copyLastToClipboard())
        XCTAssertEqual(pasteboard.string(forType: .string), "новая")
    }
}
