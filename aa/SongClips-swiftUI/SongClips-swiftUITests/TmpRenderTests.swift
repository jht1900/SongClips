import SwiftUI
import Testing
@testable import SongClips
@MainActor struct TmpRenderTests {
    @Test func render() async throws {
        let url = try MockAudio.makeToneFile(named: "tmp-render", duration: 12, sections: 3, rampUp: true)
        let w = try await Waveform.analyze(url: url)
        let view = VStack(spacing: 16) {
            WaveformView(waveform: w, range: 0...12, playhead: 0.4, clipStarts: [0, 4, 8])
            WaveformView(waveform: w, range: 4...8, playhead: 0.25, clipStarts: [0, 4, 8])
        }.padding().frame(width: 390).background(Color.controlBar.opacity(0.7))
        let r = ImageRenderer(content: view); r.scale = 2
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("wave.png")
        let data = try #require(r.uiImage?.pngData())
        try data.write(to: out)
        print("WAVEPNG \(out.path)")
    }
}
