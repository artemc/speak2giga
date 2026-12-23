import Foundation

/// Splits long recordings into chunks GigaAM can take (at most 30 s), cutting at the quietest
/// moment near the end of each chunk so that words aren't cut in half.
enum SpeechSegmenter {
    static let maxChunk = 480_000       // 30 s at 16 kHz
    static let searchStart = 320_000    // look for a pause from 20 s on
    private static let minTail = 16_000 // never leave less than 1 s for the last chunk
    private static let frame = 320      // 20 ms
    private static let pauseFrames = 10 // judge loudness over 200 ms

    static func segments(of samples: [Float]) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var start = 0
        while samples.count - start > maxChunk {
            let upper = min(start + maxChunk, samples.count - minTail)
            let cut = quietestPoint(in: samples, from: start + searchStart, to: upper)
            result.append(start..<cut)
            start = cut
        }
        if start < samples.count { result.append(start..<samples.count) }
        return result
    }

    /// Middle of the quietest 200 ms in the range. Ties go to the latest one, for longer chunks.
    private static func quietestPoint(in samples: [Float], from lower: Int, to upper: Int) -> Int {
        let energies = stride(from: lower, through: upper - frame, by: frame).map { start in
            samples[start..<(start + frame)].reduce(Float(0)) { $0 + $1 * $1 }
        }
        guard energies.count >= pauseFrames else { return upper }

        var best = 0
        var bestEnergy = Float.infinity
        for index in 0...(energies.count - pauseFrames) {
            let energy = energies[index..<(index + pauseFrames)].reduce(0, +)
            if energy <= bestEnergy {
                bestEnergy = energy
                best = index
            }
        }
        return lower + (best + pauseFrames / 2) * frame
    }
}
