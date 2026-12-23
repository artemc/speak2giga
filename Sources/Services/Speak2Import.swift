import Foundation

/// On first launch, copies history, dictionary and settings from the original Speak2.
/// Speak2's own data is only read, never changed.
enum Speak2Import {
    static let doneKey = "didImportSpeak2Data"
    static let sourceBundleID = "com.zachswift.speak2"

    private static let files = ["transcription_history.json", "personal_dictionary.json"]

    /// Left out on purpose: model paths and the selected model (deleting a model here would break
    /// Speak2), and migration flags. API keys stay in Speak2's Keychain item.
    static let settingsKeys = [
        "hotkeyOption", "hotkeyToggleMode", "customHotkeyCombos", "activeCustomComboId", "holdReleaseDelayMs",
        "clipboardRestoreDelayMs", "liveTranscriptionEnabled",
        "historyEnabled", "historyRetentionMinutes",
        TranscriptionLanguagePreference.key,
        AudioInputPreference.userDefaultsKey, AudioInputPreference.keepWarmKey,
        "refinementMode", "ollamaEnabled", "ollamaURL", "ollamaModel", "ollamaPrompt",
        "externalAPIFormat", "openAIBaseURL", "openAIModel",
        MLXRefiner.exampleUser1Key, MLXRefiner.exampleAssistant1Key,
        MLXRefiner.exampleUser2Key, MLXRefiner.exampleAssistant2Key
    ]

    /// Only the installed app imports; tests and bare development binaries don't touch user data.
    static func runIfNeeded() {
        guard Bundle.main.bundleIdentifier == AppInfo.bundleID else { return }
        run(
            from: AppInfo.supportDirectory.deletingLastPathComponent().appendingPathComponent("Speak2"),
            settings: UserDefaults.standard.persistentDomain(forName: sourceBundleID) ?? [:],
            to: AppInfo.supportDirectory,
            defaults: .standard
        )
    }

    static func run(from source: URL, settings: [String: Any], to destination: URL, defaults: UserDefaults) {
        guard !defaults.bool(forKey: doneKey) else { return }
        defaults.set(true, forKey: doneKey)

        for key in settingsKeys where defaults.object(forKey: key) == nil {
            if let value = settings[key] { defaults.set(value, forKey: key) }
        }

        let manager = FileManager.default
        for file in files {
            let from = source.appendingPathComponent(file)
            let to = destination.appendingPathComponent(file)
            guard manager.fileExists(atPath: from.path), !manager.fileExists(atPath: to.path) else { continue }
            do {
                try manager.createDirectory(at: destination, withIntermediateDirectories: true)
                try manager.copyItem(at: from, to: to)
            } catch {
                print("Failed to import \(file) from Speak2: \(error)")
            }
        }
    }
}
