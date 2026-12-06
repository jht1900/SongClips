//
//  Waveform.swift
//  SongClips-swiftUI
//
//  The loudness of a song over time, for drawing a volume graph.
//  Decoded from the media file with AVAssetReader, separately from playback.
//

import AVFoundation
import Foundation

nonisolated struct Waveform: Codable, Equatable, Sendable {
    /// Where the levels were read from, so a replaced media file is analyzed again.
    let source: String
    /// Length of the media in seconds.
    let duration: TimeInterval
    /// RMS loudness of each equal slice of the media, scaled so the loudest is 1.
    let levels: [Float]

    /// Slices per second of media, and the most slices for one song.
    static let binsPerSecond = 20.0
    static let maxBins = 8_000
    /// Decoded sample rate. Low, because only loudness is needed.
    private static let sampleRate = 22_050.0

    enum AnalyzeError: Error {
        case noAudioTrack
        case readFailed(Error?)
    }

    /// Decode the audio at `url` and measure its loudness. Runs off the main actor.
    @concurrent
    static func analyze(url: URL) async throws -> Waveform {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw AnalyzeError.noAudioTrack
        }
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw AnalyzeError.noAudioTrack }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw AnalyzeError.readFailed(reader.error) }

        let binCount = min(max(Int(duration * binsPerSecond), 1), maxBins)
        let framesPerBin = max(Int(duration * sampleRate / Double(binCount)), 1)
        var levels: [Float] = []
        levels.reserveCapacity(binCount + 1)
        var sumSquares: Float = 0
        var count = 0
        var samples: [Float] = []

        while let buffer = output.copyNextSampleBuffer() {
            if Task.isCancelled {
                reader.cancelReading()
                throw CancellationError()
            }
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            let sampleCount = length / MemoryLayout<Float>.size
            if samples.count < sampleCount {
                samples = [Float](repeating: 0, count: sampleCount)
            }
            samples.withUnsafeMutableBytes { bytes in
                _ = CMBlockBufferCopyDataBytes(
                    block, atOffset: 0, dataLength: length, destination: bytes.baseAddress!)
            }
            for i in 0..<sampleCount {
                let s = samples[i]
                sumSquares += s * s
                count += 1
                if count == framesPerBin {
                    levels.append((sumSquares / Float(count)).squareRoot())
                    sumSquares = 0
                    count = 0
                }
            }
        }
        if reader.status == .failed { throw AnalyzeError.readFailed(reader.error) }
        // A short final slice is kept only if it holds a useful amount of audio.
        if count > framesPerBin / 4 {
            levels.append((sumSquares / Float(count)).squareRoot())
        }

        let loudest = levels.max() ?? 0
        if loudest > 0 {
            levels = levels.map { $0 / loudest }
        }
        return Waveform(source: url.absoluteString, duration: duration, levels: levels)
    }

    /// A stand-in for a song whose audio can't be read: a flat line with a peak every `interval` seconds,
    /// so the graph still shows where the playback head is in the song.
    static func placeholder(duration: TimeInterval, interval: TimeInterval = 10) -> Waveform {
        let duration = max(duration, 0.001)
        let binCount = min(max(Int(duration * binsPerSecond), 1), maxBins)
        var levels = [Float](repeating: 0.05, count: binCount)
        for time in stride(from: 0, to: duration, by: interval) {
            levels[min(Int(time / duration * Double(binCount)), binCount - 1)] = 1
        }
        return Waveform(source: "placeholder", duration: duration, levels: levels)
    }

    // MARK: Saving

    func write(to url: URL) throws {
        let data = try PropertyListEncoder().encode(self)
        try data.write(to: url, options: .atomic)
    }

    static func read(from url: URL) -> Waveform? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListDecoder().decode(Waveform.self, from: data)
    }

    // MARK: Drawing

    /// The loudest level between song times `start` and `end`.
    func level(from start: TimeInterval, to end: TimeInterval) -> Float {
        guard !levels.isEmpty, duration > 0 else { return 0 }
        let scale = Double(levels.count) / duration
        let first = min(max(Int(start * scale), 0), levels.count - 1)
        let last = min(max(Int(end * scale), first + 1), levels.count)
        return levels[first..<last].max() ?? 0
    }
}
