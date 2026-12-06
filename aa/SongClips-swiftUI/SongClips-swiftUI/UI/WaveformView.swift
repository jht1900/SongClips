//
//  WaveformView.swift
//  SongClips-swiftUI
//
//  A volume graph of part of a song, with ticks at clip boundaries
//  and a playback head line at the current position. Dragging on it moves the playback head.
//

import SwiftUI

struct WaveformView: View {
    /// nil while the song is still being analyzed: a flat line is drawn.
    let waveform: Waveform?
    /// The song times shown, left to right.
    let range: ClosedRange<TimeInterval>
    /// Position of the playback head within `range`, 0...1.
    let playhead: Double
    /// Song times where clips start.
    var clipStarts: [TimeInterval] = []
    /// Called while dragging with the position under the finger, 0...1, and `true` when the drag ends.
    var onScrub: ((Double, Bool) -> Void)?

    /// Width of one bar and the gap after it, in points.
    private let barWidth: CGFloat = 2
    private let barGap: CGFloat = 1

    var body: some View {
        Canvas { context, size in
            let span = range.upperBound - range.lowerBound
            guard span > 0, size.width > 0 else { return }
            let midY = size.height / 2

            func x(for time: TimeInterval) -> CGFloat {
                CGFloat((time - range.lowerBound) / span) * size.width
            }

            // Clip boundaries, drawn behind the bars.
            for start in clipStarts where start > range.lowerBound && start < range.upperBound {
                let tick = CGRect(x: x(for: start) - 0.5, y: 0, width: 1, height: size.height)
                context.fill(Path(tick), with: .color(.white.opacity(0.35)))
            }

            // Bars, mirrored above and below the middle.
            if let waveform {
                var bars = Path()
                let step = barWidth + barGap
                var left: CGFloat = 0
                while left < size.width {
                    let start = range.lowerBound + span * Double(left / size.width)
                    let end = range.lowerBound + span * Double((left + step) / size.width)
                    let level = CGFloat(waveform.level(from: start, to: end))
                    let height = max(level * size.height, 1)
                    bars.addRect(CGRect(x: left, y: midY - height / 2, width: barWidth, height: height))
                    left += step
                }
                context.fill(bars, with: .color(.white.opacity(0.75)))
            } else {
                let line = CGRect(x: 0, y: midY - 0.5, width: size.width, height: 1)
                context.fill(Path(line), with: .color(.white.opacity(0.35)))
            }

            // Playback head.
            let headX = CGFloat(min(max(playhead, 0), 1)) * size.width
            let head = CGRect(x: headX - 1, y: 0, width: 2, height: size.height)
            context.fill(Path(head), with: .color(.red))
        }
        .frame(height: 40)
        .contentShape(Rectangle())
        .overlay {
            if let onScrub {
                GeometryReader { geometry in
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { onScrub(position(of: $0.location, in: geometry.size), false) }
                                .onEnded { onScrub(position(of: $0.location, in: geometry.size), true) }
                        )
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func position(of point: CGPoint, in size: CGSize) -> Double {
        guard size.width > 0 else { return 0 }
        return min(max(Double(point.x / size.width), 0), 1)
    }
}

#Preview("Waveform") {
    @Previewable @State var head = 0.3
    let levels = (0..<400).map { i in Float(0.3 + 0.7 * abs(sin(Double(i) / 23))) }
    let waveform = Waveform(source: "preview", duration: 20, levels: levels)
    VStack(spacing: 20) {
        // Drag on this one to move its playback head.
        WaveformView(waveform: waveform, range: 0...20, playhead: head, clipStarts: [0, 5, 12]) { position, _ in
            head = position
        }
        WaveformView(waveform: waveform, range: 5...12, playhead: 0.6)
        WaveformView(waveform: nil, range: 0...20, playhead: 0.1)
        WaveformView(waveform: .placeholder(duration: 60), range: 0...60, playhead: 0.4)
    }
    .padding()
    .background(Color.controlBar)
}
