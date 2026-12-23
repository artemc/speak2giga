// Adapted from https://huggingface.co/beshkenadze/gigaam-v4-coreml, revision 8ded1b3015fec8f844c77d786e7b65c02c5709ce.
// Changed: long recordings are split at pauses (SpeechSegmenter) instead of every 30 s.
//
// MIT License
//
// Copyright (c) 2026 Aleksandr Beshkenadze
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

import Accelerate
import CoreML
import Foundation

/// GigaAM v4 RNN-T with punctuation, casing and numbers. Not thread-safe: use one call at a time.
final class GigaAMV4 {
    private struct Manifest: Decodable {
        struct Tensor: Decodable {
            let name: String
            let shape: [Int]
            let offset: Int
        }
        let tensors: [Tensor]
    }

    private struct Linear {
        let matrix: [Float]
        let bias: [Float]

        func callAsFunction(_ input: [Float]) -> [Float] {
            var output = bias
            let columns = Int32(input.count)
            cblas_sgemv(CblasRowMajor, CblasNoTrans, Int32(output.count), columns,
                        1, matrix, columns, input, 1, 1, &output, 1)
            return output
        }
    }

    private let encoder: MLModel
    private let vocabulary: [String]
    private let embedding: [Float]
    private let inputProjection, recurrentProjection, audioProjection, tokenProjection, outputProjection: Linear

    // Don't allow the Neural Engine: the port's author measured 8.31% WER with it against 6.48% on GPU.
    init(root: URL, units: MLComputeUnits = .cpuAndGPU) throws {
        let config = MLModelConfiguration()
        config.computeUnits = units
        encoder = try MLModel(contentsOf: root.appendingPathComponent("Encoder.mlmodelc"), configuration: config)
        let decoder = JSONDecoder()
        let manifest = try decoder.decode(Manifest.self, from: Data(contentsOf: root.appendingPathComponent("gigaam.json")))
        vocabulary = try decoder.decode([String].self, from: Data(contentsOf: root.appendingPathComponent("vocab.json")))
        let weights = try Data(contentsOf: root.appendingPathComponent("head.bin"))
        guard vocabulary.count == 1024, weights.count == 7_310_340 else { throw CocoaError(.fileReadCorruptFile) }
        func tensor(_ name: String, _ shape: [Int]) throws -> [Float] {
            let bytes = shape.reduce(1, *) * MemoryLayout<Float>.size
            guard let t = manifest.tensors.first(where: { $0.name == name }),
                  t.shape == shape, t.offset >= 0, t.offset % 4 == 0,
                  t.offset <= weights.count - bytes else { throw CocoaError(.fileReadCorruptFile) }
            return weights[t.offset..<(t.offset + bytes)].withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        }
        func linear(_ name: String, _ rows: Int, _ columns: Int) throws -> Linear {
            try Linear(matrix: tensor(name + "_w", [rows, columns]), bias: tensor(name + "_b", [rows]))
        }
        embedding = try tensor("embed", [1025, 320])
        inputProjection = try Linear(matrix: tensor("lstm_w_ih_0", [1280, 320]), bias: tensor("lstm_b_ih_0", [1280]))
        recurrentProjection = try Linear(matrix: tensor("lstm_w_hh_0", [1280, 320]), bias: tensor("lstm_b_hh_0", [1280]))
        audioProjection = try linear("joint_enc", 320, 768)
        tokenProjection = try linear("joint_pred", 320, 320)
        outputProjection = try linear("joint_out", 1025, 320)
    }

    /// Transcribe mono 16 kHz samples of any length.
    func transcribe(_ samples: [Float]) throws -> String {
        try SpeechSegmenter.segments(of: samples).map { range -> String in
            try Task.checkCancellation()
            return try autoreleasepool { try decode(Array(samples[range])) }
        }
        .filter { !$0.isEmpty }
        .joined(separator: " ")
    }

    private func decode(_ samples: [Float]) throws -> String {
        let mel = try GigaAMFrontend.features(samples)
        let features = try MLMultiArray(shape: [1, 64, 2999], dataType: .float32)
        let input = features.dataPointer.assumingMemoryBound(to: Float.self)
        input.initialize(repeating: 0, count: features.count)
        mel.values.withUnsafeBufferPointer { source in
            for band in 0..<64 {
                input.advanced(by: band * 2999).update(from: source.baseAddress! + band * mel.frames, count: mel.frames)
            }
        }
        let length = try MLMultiArray(shape: [1], dataType: .int32)
        length[0] = NSNumber(value: mel.frames)
        let out = try encoder.prediction(from: MLDictionaryFeatureProvider(dictionary: ["features": features, "length": length]))
        guard let encoded = out.featureValue(for: "encoded")?.multiArrayValue,
              encoded.dataType == .float32, encoded.shape == [1, 750, 768],
              let frames = out.featureValue(for: "encoded_len")?.multiArrayValue?[0].intValue,
              (1...750).contains(frames) else { throw CocoaError(.fileReadCorruptFile) }
        let stepT = encoded.strides[1].intValue, stepC = encoded.strides[2].intValue
        let ptr = encoded.dataPointer.assumingMemoryBound(to: Float.self)
        var hidden = [Float](repeating: 0, count: 320)
        var cell = hidden
        func sigmoid(_ x: Float) -> Float { 1 / (1 + exp(-x)) }
        func advance(_ x: [Float]) {
            let gates = zip(inputProjection(x), recurrentProjection(hidden)).map(+)
            for i in 0..<320 {
                cell[i] = sigmoid(gates[320+i]) * cell[i] + sigmoid(gates[i]) * tanh(gates[640+i])
                hidden[i] = sigmoid(gates[960+i]) * tanh(cell[i])
            }
        }
        advance(hidden)
        var prediction = tokenProjection(hidden)
        var text = ""
        for t in 0..<frames {
            try Task.checkCancellation()
            let audio = audioProjection((0..<768).map { ptr[t * stepT + $0 * stepC] })
            for _ in 0..<10 {
                let scores = outputProjection(zip(audio, prediction).map { max(0, $0 + $1) })
                guard let best = scores.max(), best.isFinite, let token = scores.firstIndex(of: best)
                else { throw CocoaError(.fileReadCorruptFile) }
                if token == 1024 { break }
                text += vocabulary[token]
                advance(Array(embedding[(token * 320)..<((token + 1) * 320)]))
                prediction = tokenProjection(hidden)
            }
        }
        return text.replacingOccurrences(of: "▁", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
