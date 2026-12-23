import CryptoKit
import Foundation

/// Downloads the GigaAM v4 Core ML model and checks what is on disk.
enum GigaAMModelStore {
    struct File: Equatable {
        let path: String
        let size: Int64
        let sha256: String
    }

    /// Fetches a URL to a local file the caller then owns, reporting bytes received so far.
    typealias Fetch = (URL, @escaping @Sendable (Int64) -> Void) async throws -> URL

    static let folderName = "gigaam-v4"

    /// Pinned, so an upstream change can't silently replace the model.
    private static let baseURL = URL(string:
        "https://huggingface.co/beshkenadze/gigaam-v4-coreml/resolve/8ded1b3015fec8f844c77d786e7b65c02c5709ce/")!

    static let files = [
        File(path: "Encoder.mlmodelc/analytics/coremldata.bin", size: 243,
             sha256: "7b54566185a722ee76ccd9014380bf9e181e65dbaab9e5d2628b34eac613275b"),
        File(path: "Encoder.mlmodelc/coremldata.bin", size: 424,
             sha256: "c7bd111de5f0198c10a4e4d07ffd628525d5eb73a3cc1f81d87afcb1a9871acb"),
        File(path: "Encoder.mlmodelc/metadata.json", size: 2_821,
             sha256: "7e5dd12c7f5f2c26c0b7806c0e6b636028e060eeeb58e8b8180d808fc53031ae"),
        File(path: "Encoder.mlmodelc/model.mil", size: 581_628,
             sha256: "a487f432a0f26cf6e0cda226b9f6aa697fb213d2c3bae46f5815b2b493e6c9a3"),
        File(path: "Encoder.mlmodelc/weights/weight.bin", size: 474_612_480,
             sha256: "a35eb28f36577cf35f534f7107010e2eb1b9cd2a78c7907542a3cbb088fbe65f"),
        File(path: "head.bin", size: 7_310_340,
             sha256: "0779e66f23c81d33e11fdf46804650956e14e290746319c76a36229f88e2244d"),
        File(path: "gigaam.json", size: 1_240,
             sha256: "6f701a6b177970363cd5d69bea92beba3bda815fcfa467868a3ca742fe0d146b"),
        File(path: "vocab.json", size: 9_038,
             sha256: "378b4f20614bff4a70560d1b2b434a78a4d2e38dca24b4a80d8765149acf061d"),
        File(path: "LICENSE", size: 1_061,
             sha256: "d02ed0afc408cb4ed5eb34b233096ad8c3db8b6751cd9385276a6725dbf92925"),
    ]

    /// True when every file is there with the right size. Contents are verified on download.
    static func isComplete(at directory: URL, files: [File] = GigaAMModelStore.files) -> Bool {
        files.allSatisfy { file in
            let path = directory.appendingPathComponent(file.path).path
            let attributes = try? FileManager.default.attributesOfItem(atPath: path)
            return (attributes?[.size] as? NSNumber)?.int64Value == file.size
        }
    }

    /// Download into a temporary sibling folder, verify, then move into place in one step, so an
    /// interrupted download never looks like an installed model.
    static func download(
        to directory: URL,
        files: [File] = GigaAMModelStore.files,
        fetch: Fetch = GigaAMFileDownload.fetch,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let manager = FileManager.default
        let staging = directory.deletingLastPathComponent()
            .appendingPathComponent(".\(directory.lastPathComponent)-\(UUID().uuidString)")
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: staging) }

        let total = Double(files.reduce(0) { $0 + $1.size })
        var finished: Int64 = 0

        for file in files {
            try Task.checkCancellation()
            let base = finished
            let temporary = try await fetch(baseURL.appendingPathComponent(file.path)) { received in
                progress(min(1, Double(base + received) / total))
            }
            defer { try? manager.removeItem(at: temporary) }

            guard try sha256(of: temporary) == file.sha256 else {
                throw TranscriptionEngineError.downloadFailed("\(file.path) is damaged. Try again.")
            }
            let destination = staging.appendingPathComponent(file.path)
            try manager.createDirectory(
                at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            try manager.moveItem(at: temporary, to: destination)
            finished += file.size
            progress(Double(finished) / total)
        }

        if manager.fileExists(atPath: directory.path) {
            try manager.removeItem(at: directory)
        }
        try manager.moveItem(at: staging, to: directory)
    }

    /// Move the model when the user picks another storage folder.
    static func move(from source: URL, toStorageLocation location: URL) throws {
        let destination = location.appendingPathComponent(folderName)
        guard !isComplete(at: destination) else { return }
        try FileManager.default.createDirectory(at: location, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: source, to: destination)
    }

    /// Reads in chunks: the encoder weights are 475 MB.
    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while try autoreleasepool(invoking: {
            guard let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty else { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// One file download with progress. `URLSession`'s async download API doesn't report progress.
private final class GigaAMFileDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onBytes: @Sendable (Int64) -> Void
    // Session callbacks arrive on the session's serial queue, so this needs no lock.
    private var result: Result<URL, Error>?
    private var continuation: CheckedContinuation<URL, Error>?

    private init(onBytes: @escaping @Sendable (Int64) -> Void) {
        self.onBytes = onBytes
    }

    static func fetch(_ url: URL, onBytes: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let delegate = GigaAMFileDownload(onBytes: onBytes)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.continuation = continuation  // set before resume(), so before any callback
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        onBytes(totalBytesWritten)
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL
    ) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            result = .failure(TranscriptionEngineError.downloadFailed("The server answered with status \(status)."))
            return
        }
        // `location` is deleted when this method returns
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("gigaam-\(UUID().uuidString)")
        result = Result {
            try FileManager.default.moveItem(at: location, to: kept)
            return kept
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let outcome: Result<URL, Error> = error.map { .failure($0) } ?? result
            ?? .failure(TranscriptionEngineError.downloadFailed("The download ended without a file."))
        continuation?.resume(with: outcome)
        continuation = nil
    }
}
