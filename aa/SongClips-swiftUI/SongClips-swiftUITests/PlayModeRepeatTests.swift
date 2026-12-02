//
//  PlayModeRepeatTests.swift
//  SongClips-swiftUITests
//
//  Plays generated tone files through SongList's AVPlayer path, with a clip play mode set,
//  and checks the reported play position over a few seconds of real playback.
//  These tests run in the app (hosted), so SongList's 0.1 s timer drives the play modes.
//

import Foundation
import Testing

@testable import SongClips

/// One reading of SongList's published state.
struct Sample {
    let time: TimeInterval
    let clip: Int
    let playing: Bool
}

extension [Sample] {
    /// Times the position jumped backwards by more than half a second.
    var wraps: Int {
        zip(self, dropFirst()).filter { $1.time < $0.time - 0.5 }.count
    }
    var maxTime: TimeInterval { map(\.time).max() ?? 0 }
    var minTime: TimeInterval { map(\.time).min() ?? 0 }
    var summary: String {
        map { String(format: "%.2f/%d", $0.time, $0.clip) }.joined(separator: " ")
    }
}

/// Sets up test songs in SongList.shared, plays them, and puts things back afterwards.
@MainActor
final class PlaybackHarness {
    let songList = SongList.shared
    private var addedSongs: [Song] = []
    private let originalMode: ClipPlayMode
    private let originalSong: Song?

    init() {
        originalMode = songList.playMode
        originalSong = songList.currentSong
        songList.startUpdateTimer()
    }

    /// Add a song whose media is a generated tone file (or no media when `audio` is nil).
    func addSong(title: String, audio: URL?, clipDurations: [TimeInterval]) -> Song {
        let json = MockAudio.songJSON(title: title, url: audio, clipDurations: clipDurations)
        let song = songList.importSong(from: json, into: nil)
        if audio != nil { song.queryForMediaItem() }
        addedSongs.append(song)
        return song
    }

    /// Select `song`, set `mode`, start playing at the start of clip `clipIndex`.
    func start(_ song: Song, clip clipIndex: Int, mode: ClipPlayMode) async throws {
        songList.selectSong(song)
        songList.setPlayMode(mode)
        if song.url != nil {
            try await waitUntil("AVPlayer ready", timeout: 5) { self.songList.avPlayerCtl?.isReady == true }
        }
        songList.currentTime = try #require(song.clip(at: clipIndex)).startTime
        songList.play()
        try await waitUntil("playback to start", timeout: 3) { self.songList.playing }
    }

    /// Read SongList's published state every 50 ms for `seconds`.
    func record(for seconds: TimeInterval) async -> [Sample] {
        var samples: [Sample] = []
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            samples.append(
                Sample(time: songList.reportedTime, clip: songList.reportedClipIndex, playing: songList.playing))
            try? await Task.sleep(for: .milliseconds(50))
        }
        return samples
    }

    func waitUntil(_ what: String, timeout: TimeInterval, _ condition: () -> Bool) async throws {
        let end = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > end {
                Issue.record("Timed out waiting for \(what)")
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Stop playback, remove the test songs, restore the user's play mode and song.
    func tearDown() {
        songList.pause()
        for song in addedSongs {
            if let index = songList.songs.firstIndex(where: { $0 === song }) {
                songList.removeSong(at: index)
            }
        }
        songList.setPlayMode(originalMode == .none ? .repeat : originalMode)
        if let originalSong, songList.songs.contains(where: { $0 === originalSong }) {
            songList.selectSong(originalSong)
        }
    }
}

@Suite("Clip play mode: Repeat", .serialized)
@MainActor
struct PlayModeRepeatTests {
    /// 6 s of audio in three 2 s clips: 0–2, 2–4, 4–6.
    private static let clips: [TimeInterval] = [2, 2, 2]

    private func threeClipSong(_ harness: PlaybackHarness) throws -> Song {
        let audio = try MockAudio.makeToneFile(named: "repeat-6s", duration: 6, sections: 3)
        return harness.addSong(title: "Test Repeat 6s", audio: audio, clipDurations: Self.clips)
    }

    @Test("A middle clip repeats and never plays into the next clip")
    func middleClipRepeats() async throws {
        let harness = PlaybackHarness()
        defer { harness.tearDown() }
        let song = try threeClipSong(harness)

        try await harness.start(song, clip: 1, mode: .repeat)
        let samples = await harness.record(for: 5)

        #expect(samples.wraps >= 2, "expected the clip to restart at least twice: \(samples.summary)")
        #expect(samples.maxTime < 4.3, "played past the end of clip 2: \(samples.summary)")
        #expect(samples.minTime >= 1.9, "jumped before the start of clip 2: \(samples.summary)")
        #expect(samples.allSatisfy { $0.clip == 1 }, "left clip 2: \(samples.summary)")
    }

    /// The reported bug: the last clip ends where the media ends, and the player stopped
    /// before the timer ever saw the clip's end, so the clip never repeated.
    @Test("The last clip repeats before the media runs out")
    func lastClipRepeats() async throws {
        let harness = PlaybackHarness()
        defer { harness.tearDown() }
        let song = try threeClipSong(harness)
        let endsBefore = harness.songList.reachedEndCount

        try await harness.start(song, clip: 2, mode: .repeat)
        let samples = await harness.record(for: 5)

        #expect(samples.wraps >= 2, "expected the last clip to restart at least twice: \(samples.summary)")
        #expect(samples.maxTime < 6.0, "reached the end of the media: \(samples.summary)")
        #expect(samples.minTime >= 3.9, "jumped before the start of clip 3: \(samples.summary)")
        #expect(samples.allSatisfy { $0.clip == 2 }, "left clip 3: \(samples.summary)")
        #expect(samples.last?.playing == true, "playback stopped")
        #expect(
            harness.songList.reachedEndCount == endsBefore,
            "the media played to its end; the repeat should happen before that")
    }

    @Test("A song with a single clip loops the whole song")
    func singleClipSongLoops() async throws {
        let harness = PlaybackHarness()
        defer { harness.tearDown() }
        let audio = try MockAudio.makeToneFile(named: "repeat-2s", duration: 2)
        let song = harness.addSong(title: "Test Repeat 2s", audio: audio, clipDurations: [2])

        try await harness.start(song, clip: 0, mode: .repeat)
        let samples = await harness.record(for: 4.5)

        #expect(samples.wraps >= 2, "expected the song to restart at least twice: \(samples.summary)")
        #expect(samples.maxTime < 2.0, "reached the end of the media: \(samples.summary)")
        #expect(samples.last?.playing == true, "playback stopped")
    }

    /// What ClipListView does when a clip is tapped while another clip plays.
    @Test("Choosing another clip while playing repeats the chosen clip")
    func chosenClipRepeats() async throws {
        let harness = PlaybackHarness()
        defer { harness.tearDown() }
        let song = try threeClipSong(harness)

        try await harness.start(song, clip: 2, mode: .repeat)
        _ = await harness.record(for: 0.5)

        harness.songList.currentTime = try #require(song.clip(at: 0)).startTime
        harness.songList.play()
        let samples = await harness.record(for: 4.5)
        let settled = Array(samples.dropFirst(2))

        #expect(settled.wraps >= 1, "expected clip 1 to restart: \(samples.summary)")
        #expect(settled.maxTime < 2.3, "played past the end of clip 1: \(samples.summary)")
        #expect(settled.allSatisfy { $0.clip == 0 }, "left clip 1: \(samples.summary)")
    }

    @Test("Continue mode plays on into the next clip")
    func continueModeDoesNotRepeat() async throws {
        let harness = PlaybackHarness()
        defer { harness.tearDown() }
        let song = try threeClipSong(harness)

        try await harness.start(song, clip: 1, mode: .continue)
        let samples = await harness.record(for: 3)

        #expect(samples.wraps == 0, "jumped back in Continue mode: \(samples.summary)")
        #expect(samples.maxTime > 4.5, "did not play into clip 3: \(samples.summary)")
    }

    /// No media at all: SongList plays on a simulated clock. Fast, and does not depend on AVPlayer.
    @Test("Repeat works on the simulated clock of a song with no media")
    func repeatWithoutMedia() async throws {
        let harness = PlaybackHarness()
        defer { harness.tearDown() }
        let song = harness.addSong(title: "Test Repeat no media", audio: nil, clipDurations: [1, 1, 1])

        try await harness.start(song, clip: 1, mode: .repeat)
        let samples = await harness.record(for: 2.5)

        #expect(samples.wraps >= 2, "expected the clip to restart at least twice: \(samples.summary)")
        #expect(samples.maxTime < 2.3, "ran past the end of clip 2: \(samples.summary)")
        #expect(samples.allSatisfy { $0.clip == 1 }, "left clip 2: \(samples.summary)")
    }
}
