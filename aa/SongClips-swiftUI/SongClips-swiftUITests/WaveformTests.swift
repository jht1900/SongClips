//
//  WaveformTests.swift
//  SongClips-swiftUITests
//
//  Analyzes generated tone files and checks the volume graph levels.
//

import Foundation
import Testing

@testable import SongClips

@MainActor
struct WaveformTests {
    @Test func steadyToneIsFlat() async throws {
        let url = try MockAudio.makeToneFile(named: "waveform-flat", duration: 4)
        let waveform = try await Waveform.analyze(url: url)

        #expect(abs(waveform.duration - 4) < 0.05)
        #expect(waveform.levels.count == Int(4 * Waveform.binsPerSecond))
        #expect(waveform.levels.allSatisfy { $0 > 0.95 && $0 <= 1 })
        #expect(waveform.source == url.absoluteString)
    }

    @Test func rampGetsLouder() async throws {
        let url = try MockAudio.makeToneFile(named: "waveform-ramp", duration: 4, rampUp: true)
        let waveform = try await Waveform.analyze(url: url)
        let levels = waveform.levels
        let quarter = levels.count / 4
        let firstQuarter = levels.prefix(quarter).reduce(0, +) / Float(quarter)
        let lastQuarter = levels.suffix(quarter).reduce(0, +) / Float(quarter)

        #expect(firstQuarter < lastQuarter * 0.5)
        #expect(levels.max() == 1)
        #expect(waveform.level(from: 3.9, to: 4) > waveform.level(from: 0, to: 0.1))
    }

    @Test func saveAndReadBack() throws {
        let waveform = Waveform(source: "file:///test.caf", duration: 2.5, levels: [0, 0.25, 0.5, 1])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("waveform-test.plist")
        try waveform.write(to: file)
        #expect(Waveform.read(from: file) == waveform)
    }

    @Test func levelOverRange() {
        let waveform = Waveform(source: "", duration: 4, levels: [0.1, 0.9, 0.2, 0.4])
        #expect(waveform.level(from: 0, to: 0.5) == 0.1)
        #expect(waveform.level(from: 0, to: 2) == 0.9)
        #expect(waveform.level(from: 3.5, to: 10) == 0.4)
    }
}
