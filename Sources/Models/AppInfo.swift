import Foundation

/// Name and locations that set this fork apart from the original Speak2, so both can be installed.
/// The Swift module and target are still called `Speak2`, to keep merges from upstream simple.
enum AppInfo {
    static let name = "Speak2Giga"
    static let bundleID = "io.github.artemc.speak2giga"

    static var supportDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent(name)
    }
}
