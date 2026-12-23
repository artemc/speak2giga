import CryptoKit
import XCTest
@testable import Speak2

final class SpeechSegmenterTests: XCTestCase {
    private let second = 16_000

    private func noise(_ seconds: Double) -> [Float] {
        (0..<Int(seconds * 16_000)).map { $0.isMultiple(of: 2) ? 0.5 : -0.5 }
    }

    /// Segments must cover the recording without gaps or overlaps, and fit the model.
    private func assertValid(_ segments: [Range<Int>], count: Int, line: UInt = #line) {
        XCTAssertEqual(segments.first?.lowerBound, 0, line: line)
        XCTAssertEqual(segments.last?.upperBound, count, line: line)
        for (a, b) in zip(segments, segments.dropFirst()) {
            XCTAssertEqual(a.upperBound, b.lowerBound, line: line)
        }
        for segment in segments {
            XCTAssertLessThanOrEqual(segment.count, SpeechSegmenter.maxChunk, line: line)
        }
    }

    func testEmptyAndShortRecordings() {
        XCTAssertEqual(SpeechSegmenter.segments(of: []), [])
        XCTAssertEqual(SpeechSegmenter.segments(of: noise(3)), [0..<(3 * second)])
    }

    func testExactlyThirtySecondsIsOneSegment() {
        XCTAssertEqual(SpeechSegmenter.segments(of: noise(30)), [0..<(30 * second)])
    }

    func testCutsInsideThePause() {
        var samples = noise(45)
        let pause = (24 * second)..<(24 * second + second / 2)
        for i in pause { samples[i] = 0 }
        let segments = SpeechSegmenter.segments(of: samples)
        XCTAssertEqual(segments.count, 2)
        XCTAssertTrue(pause.contains(segments[0].upperBound))
        assertValid(segments, count: samples.count)
    }

    func testSpeechWithoutPausesAndSilenceStillFit() {
        for samples in [noise(95), [Float](repeating: 0, count: 95 * second)] {
            let segments = SpeechSegmenter.segments(of: samples)
            XCTAssertGreaterThanOrEqual(segments.count, 4)
            assertValid(segments, count: samples.count)
        }
    }

    func testLastSegmentIsNeverTiny() {
        let samples = noise(30.05)
        let segments = SpeechSegmenter.segments(of: samples)
        assertValid(segments, count: samples.count)
        XCTAssertGreaterThanOrEqual(segments.last?.count ?? 0, second)
    }
}

final class GigaAMModelStoreTests: XCTestCase {
    private var root: URL!
    private var target: URL { root.appendingPathComponent("gigaam-v4") }

    private let contents = ["Encoder.mlmodelc/weights/weight.bin": Data("weights".utf8), "head.bin": Data("head".utf8)]
    private var files: [GigaAMModelStore.File] {
        contents.sorted { $0.key < $1.key }.map { path, data in
            GigaAMModelStore.File(
                path: path,
                size: Int64(data.count),
                sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            )
        }
    }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("gigaam-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func fetch(replacing replacements: [String: Data] = [:]) -> GigaAMModelStore.Fetch {
        let served = contents.merging(replacements) { $1 }
        return { url, _ in
            guard let data = served.first(where: { url.path.hasSuffix($0.key) })?.value else {
                throw URLError(.badURL)
            }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try data.write(to: file)
            return file
        }
    }

    private func leftovers() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.path)
    }

    func testDownloadInstallsVerifiedFiles() async throws {
        XCTAssertFalse(GigaAMModelStore.isComplete(at: target, files: files))
        try await GigaAMModelStore.download(to: target, files: files, fetch: fetch()) { _ in }
        XCTAssertTrue(GigaAMModelStore.isComplete(at: target, files: files))
        XCTAssertEqual(try leftovers(), ["gigaam-v4"])
    }

    func testDamagedFileInstallsNothing() async throws {
        // Same size, different contents: only the checksum can tell
        let damaged = fetch(replacing: ["head.bin": Data("HEAD".utf8)])
        do {
            try await GigaAMModelStore.download(to: target, files: files, fetch: damaged) { _ in }
            XCTFail("A damaged file must be rejected")
        } catch {}
        XCTAssertEqual(try leftovers(), [])
    }

    func testInterruptedDownloadCanBeRetried() async throws {
        let working = fetch()
        do {
            try await GigaAMModelStore.download(to: target, files: files, fetch: { url, progress in
                if url.path.hasSuffix("head.bin") { throw URLError(.networkConnectionLost) }
                return try await working(url, progress)
            }) { _ in }
            XCTFail("The network error must reach the caller")
        } catch {}
        XCTAssertFalse(GigaAMModelStore.isComplete(at: target, files: files))

        try await GigaAMModelStore.download(to: target, files: files, fetch: working) { _ in }
        XCTAssertTrue(GigaAMModelStore.isComplete(at: target, files: files))
    }

    func testMissingOrTruncatedFileIsIncomplete() async throws {
        try await GigaAMModelStore.download(to: target, files: files, fetch: fetch()) { _ in }
        let head = target.appendingPathComponent("head.bin")
        try Data("he".utf8).write(to: head)
        XCTAssertFalse(GigaAMModelStore.isComplete(at: target, files: files))
        try FileManager.default.removeItem(at: head)
        XCTAssertFalse(GigaAMModelStore.isComplete(at: target, files: files))
    }
}

/// Downloads the real model and transcribes Sber's own sample recordings. Runs only when
/// GIGAAM_SAMPLES points to them (see .github/workflows/gigaam-model.yml).
final class GigaAMModelTests: XCTestCase {
    func testTranscribesSampleRecordings() async throws {
        guard let samples = ProcessInfo.processInfo.environment["GIGAAM_SAMPLES"] else {
            throw XCTSkip("GIGAAM_SAMPLES is not set")
        }
        let folder = URL(fileURLWithPath: samples)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("gigaam-model-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }

        // CPU only: CI machines have no real GPU. The port's author measured the same accuracy on it.
        let engine = GigaAMTranscriber(directory: root.appendingPathComponent("gigaam-v4"), units: .cpuOnly)
        try await engine.loadModel { _ in }

        let short = try await engine.transcribe(audioURL: folder.appendingPathComponent("example.wav"))
        print("GIGAAM short: \(short)")
        let expected = "ничьих не требуя похвал счастлив уж я надеждой сладкой что дева с трепетом любви посмотрит "
            + "может быть украдкой на песни грешные мои у лукоморья дуб зеленый"
        XCTAssertLessThanOrEqual(wordErrors(short, expected), 2)

        // 71 s: goes through SpeechSegmenter
        let long = try await engine.transcribe(audioURL: folder.appendingPathComponent("long_example.wav"))
        print("GIGAAM long: \(long)")
        XCTAssertGreaterThan(words(long).count, 60)
        await engine.unloadModel()
    }

    private func words(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "ё", with: "е")
            .components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
    }

    private func wordErrors(_ actual: String, _ expected: String) -> Int {
        let a = words(actual), b = words(expected)
        var row = Array(0...b.count)
        for i in a.indices {
            var next = [i + 1]
            for j in b.indices {
                next.append(min(row[j + 1] + 1, next[j] + 1, row[j] + (a[i] == b[j] ? 0 : 1)))
            }
            row = next
        }
        return row[b.count]
    }
}
