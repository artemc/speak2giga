import XCTest
@testable import Speak2

final class Speak2ImportTests: XCTestCase {
    private var root: URL!
    private var source: URL { root.appendingPathComponent("Speak2") }
    private var destination: URL { root.appendingPathComponent("Speak2Giga") }
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("import-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        suite = "Speak2ImportTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try FileManager.default.removeItem(at: root)
    }

    private func write(_ text: String, to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: folder.appendingPathComponent("transcription_history.json"))
    }

    private func history(in folder: URL) throws -> String {
        try String(contentsOf: folder.appendingPathComponent("transcription_history.json"), encoding: .utf8)
    }

    private func runImport(settings: [String: Any] = [:]) {
        Speak2Import.run(from: source, settings: settings, to: destination, defaults: defaults)
    }

    func testCopiesHistoryAndLeavesOriginal() throws {
        try write("old", to: source)
        runImport()
        XCTAssertEqual(try history(in: destination), "old")
        XCTAssertEqual(try history(in: source), "old")
    }

    func testNeverOverwritesExistingData() throws {
        try write("old", to: source)
        try write("mine", to: destination)
        defaults.set("rightOption", forKey: "hotkeyOption")
        runImport(settings: ["hotkeyOption": "fn"])
        XCTAssertEqual(try history(in: destination), "mine")
        XCTAssertEqual(defaults.string(forKey: "hotkeyOption"), "rightOption")
    }

    func testCopiesSettingsButNotModelPaths() {
        runImport(settings: [
            "hotkeyOption": "rightOption",
            "modelStorageLocation": "/Volumes/X",
            "whisperModelPath_whisper-base.en": "/Volumes/X/base",
            "transcriptionModel": "whisper-large-v3"
        ])
        XCTAssertEqual(defaults.string(forKey: "hotkeyOption"), "rightOption")
        XCTAssertNil(defaults.persistentDomain(forName: suite)?["modelStorageLocation"])
        XCTAssertNil(defaults.persistentDomain(forName: suite)?["whisperModelPath_whisper-base.en"])
        XCTAssertNil(defaults.persistentDomain(forName: suite)?["transcriptionModel"])
    }

    func testRunsOnlyOnce() throws {
        runImport()
        try write("later", to: source)
        runImport()
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    func testWorksWithoutSpeak2() throws {
        try FileManager.default.removeItem(at: source)
        runImport()
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    }
}
