import CoreML
import FluidAudio
import Foundation
import os

private let gigaamLog = Logger(subsystem: AppInfo.bundleID, category: "gigaam")

/// Owns the model on its own actor, so a running pass never blocks `GigaAMTranscriber` from stopping
/// the microphone.
private actor GigaAMRecognizer {
    private let model: GigaAMV4

    init(directory: URL, units: MLComputeUnits) throws {
        model = try GigaAMV4(root: directory, units: units)
    }

    func transcribe(_ samples: [Float]) throws -> String {
        let start = CFAbsoluteTimeGetCurrent()
        let text = try model.transcribe(samples)
        let audio = String(format: "%.1f", Double(samples.count) / 16_000)
        let elapsed = String(format: "%.2f", CFAbsoluteTimeGetCurrent() - start)
        // Timings only, never the text
        gigaamLog.notice("\(audio, privacy: .public)s audio in \(elapsed, privacy: .public)s")
        return text
    }
}

/// Sber's GigaAM v4 for Russian. Follows the same capture and streaming flow as `ParakeetTranscriber`.
actor GigaAMTranscriber: TranscriptionEngine, StreamingTranscriptionEngine {
    /// Minimum audio samples before attempting transcription (0.3s at 16kHz)
    private let minTranscriptionSamples = 4800
    /// Maximum samples to send per live pass (5s at 16kHz)
    private let maxStreamingSamples = 80_000

    private let directory: URL
    private let units: MLComputeUnits
    private let capture: AudioCaptureService
    private var recognizer: GigaAMRecognizer?
    private var isLoading = false

    private var captureToken: AudioCaptureToken?
    private var audioBuffer: AudioSampleBuffer?
    private var streamingTask: Task<Void, Error>?
    private var _streamingTextUpdates: AsyncStream<StreamingTextUpdate>?
    private var streamContinuation: AsyncStream<StreamingTextUpdate>.Continuation?
    private let latestStreamingText = StreamingTextSnapshot()

    var isModelLoaded: Bool { recognizer != nil }

    init(directory: URL, units: MLComputeUnits = .cpuAndGPU, capture: AudioCaptureService = .shared) {
        self.directory = directory
        self.units = units
        self.capture = capture
    }

    func loadModel(progressHandler: @escaping (Double) -> Void) async throws {
        guard !isLoading && recognizer == nil else { return }
        isLoading = true
        defer { isLoading = false }

        if !GigaAMModelStore.isComplete(at: directory) {
            let report = ProgressReporter(progressHandler)
            try await GigaAMModelStore.download(to: directory) { report.handler($0 * 0.98) }
        }
        progressHandler(0.99)  // the UI shows "Loading..." from here on
        recognizer = try GigaAMRecognizer(directory: directory, units: units)
        progressHandler(1.0)
    }

    func unloadModel() async {
        if let token = captureToken {
            await capture.stop(token)
            captureToken = nil
        }
        streamingTask?.cancel()
        let pendingTask = streamingTask
        streamingTask = nil
        _ = try? await pendingTask?.value
        resetStreamingState()
        recognizer = nil
    }

    /// GigaAM has no vocabulary biasing; the dictionary is applied afterwards by DictionaryProcessor.
    func transcribe(audioURL: URL, dictionaryHint: String? = nil) async throws -> String {
        try await transcribe(samples: AudioConverter().resampleAudioFile(path: audioURL.path))
    }

    private func transcribe(samples: [Float]) async throws -> String {
        guard let recognizer else { throw TranscriptionEngineError.modelNotLoaded }
        return try await recognizer.transcribe(samples)
    }

    // MARK: - StreamingTranscriptionEngine

    var streamingTextUpdates: AsyncStream<StreamingTextUpdate> {
        _streamingTextUpdates ?? AsyncStream { $0.finish() }
    }

    func startStreaming(
        dictionaryHint: String?,
        liveUpdates: Bool,
        onMicrophoneLive: (@Sendable () -> Void)?
    ) async throws {
        guard let recognizer else { throw TranscriptionEngineError.modelNotLoaded }
        latestStreamingText.reset()

        let (stream, continuation) = AsyncStream<StreamingTextUpdate>.makeStream()
        _streamingTextUpdates = stream
        streamContinuation = continuation

        let buffer = AudioSampleBuffer()
        audioBuffer = buffer

        let token: AudioCaptureToken
        do {
            token = try await capture.start(
                onSamples: { samples in buffer.append(samples) },
                onMicrophoneLive: onMicrophoneLive
            )
        } catch AudioCaptureError.superseded {
            // stopStreaming() ran before the microphone finished starting, and already cleaned up
            return
        } catch {
            resetStreamingState()
            throw error
        }

        // stopStreaming() may have run while capture was starting; then this capture has no owner
        guard audioBuffer === buffer else {
            await capture.stop(token)
            return
        }
        captureToken = token

        guard liveUpdates else { return }

        let snapshot = latestStreamingText
        let minSamples = minTranscriptionSamples
        let maxSamples = maxStreamingSamples

        streamingTask = Task {
            var previousText = ""
            // The encoder always processes a full 30 s window, so a pass on 5 s of audio isn't cheap.
            // Wait at least as long as the last pass took, to leave the GPU idle half of the time.
            var pause = 0.5

            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(pause))
                let samples = buffer.suffix(maxSamples)
                guard samples.count >= minSamples else { continue }

                do {
                    let start = CFAbsoluteTimeGetCurrent()
                    let text = try await recognizer.transcribe(samples)
                    pause = max(0.5, CFAbsoluteTimeGetCurrent() - start)
                    guard !text.isEmpty else { continue }  // don't flicker the overlay

                    let diff = diffWords(previous: previousText, current: text)
                    previousText = text
                    snapshot.update(confirmed: diff.confirmed, unconfirmed: diff.unconfirmed)
                    continuation.yield(StreamingTextUpdate(
                        confirmedText: diff.confirmed,
                        unconfirmedText: diff.unconfirmed
                    ))
                } catch is CancellationError {
                    return
                } catch {
                    gigaamLog.error("Live pass failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    func stopStreaming() async throws -> String {
        var captureReport: AudioCaptureSessionReport?
        if let token = captureToken {
            captureReport = await capture.stop(token)
        }
        captureToken = nil

        streamingTask?.cancel()
        let task = streamingTask
        streamingTask = nil
        try? await task?.value

        let samples = audioBuffer?.snapshot() ?? []
        resetStreamingState()

        guard samples.count >= minTranscriptionSamples else {
            if let failure = captureReport?.failure {
                throw TranscriptionEngineError.noAudioCaptured(failure.localizedDescription)
            }
            return ""  // a tap too short to contain speech
        }
        if let report = captureReport, !report.heardAudio {
            throw TranscriptionEngineError.noAudioCaptured(
                "'\(report.inputDeviceName)' delivered only silence. Choose a different microphone in Settings → General → Microphone."
            )
        }

        DebugRecordingStore.saveIfEnabled(samples, engine: "gigaam")

        do {
            let text = try await transcribe(samples: samples)
            if !text.isEmpty { return text }
        } catch {
            let fallback = fallbackTextFromLivePasses()
            if !fallback.isEmpty { return fallback }
            throw error
        }
        return fallbackTextFromLivePasses()
    }

    private func fallbackTextFromLivePasses() -> String {
        let (confirmed, unconfirmed) = latestStreamingText.read()
        return [confirmed, unconfirmed].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func resetStreamingState() {
        streamContinuation?.finish()
        streamContinuation = nil
        _streamingTextUpdates = nil
        audioBuffer = nil
    }
}

/// Lets the protocol's non-Sendable progress closure be called from download callbacks. Callers only
/// hop to the main actor in it.
private struct ProgressReporter: @unchecked Sendable {
    let handler: (Double) -> Void
    init(_ handler: @escaping (Double) -> Void) { self.handler = handler }
}
