//
//  MockAudio.swift
//  SongClips-swiftUI
//
//  Writes short tone files for tests, previews and the simulator, so they need no Music library,
//  network or checked-in media.
//

import AVFoundation
import Foundation

enum MockAudio {
    /// Write a mono PCM file of `duration` seconds to the temporary folder.
    /// The file is split into `sections` equal parts, each a different pitch,
    /// so a person listening to a test run can hear which clip is playing.
    /// With `rampUp`, the volume rises from a tenth to full over the file, for the volume graph.
    static func makeToneFile(
        named name: String,
        duration: TimeInterval,
        sections: Int = 1,
        rampUp: Bool = false,
        sampleRate: Double = 44_100
    ) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).caf")
        try? FileManager.default.removeItem(at: url)

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let format = file.processingFormat

        let totalFrames = AVAudioFrameCount(duration * sampleRate)
        let chunk: AVAudioFrameCount = 4096
        let sectionFrames = max(Double(totalFrames) / Double(max(sections, 1)), 1)
        var written: AVAudioFrameCount = 0

        while written < totalFrames {
            let count = min(chunk, totalFrames - written)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
                let samples = buffer.floatChannelData?[0]
            else { throw MockAudioError.bufferFailed }
            buffer.frameLength = count
            for i in 0..<Int(count) {
                let frame = Int(written) + i
                let section = min(Int(Double(frame) / sectionFrames), max(sections, 1) - 1)
                let frequency = 440.0 * pow(1.5, Double(section))
                let gain = rampUp ? 0.1 + 0.9 * Double(frame) / Double(totalFrames) : 1
                samples[i] = Float(0.2 * gain * sin(2 * .pi * frequency * Double(frame) / sampleRate))
            }
            try file.write(from: buffer)
            written += count
        }
        return url
    }

    /// SongClips JSON for a song at `url` (nil means no media: a simulated clock)
    /// with clips of the given durations.
    static func songJSON(title: String, url: URL?, clipDurations: [TimeInterval]) -> String {
        var dict: [String: Any] = [
            "title": title,
            "duration": clipDurations.reduce(0, +),
            "clip_list": clipDurations.enumerated().map { index, duration in
                ["title": "Clip \(index + 1)", "duration": duration]
            },
        ]
        if let url {
            dict["source_url"] = url.absoluteString
            // Treated as a stream: Song uses source_url directly as its URL.
            dict["source_stream"] = true
        }
        let data = try! JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
}

enum MockAudioError: Error {
    case bufferFailed
}
