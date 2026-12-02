//
//  MockSongs.swift
//  SongClips-swiftUI
//
//  Sample songs for Xcode previews and the simulator, which have no Music library.
//  In mock mode songs and settings live in their own folder and defaults suite,
//  so the user's own songs are never read or changed.
//

import SwiftUI
import UIKit

enum MockMode {
    /// Launch argument that turns on mock mode in the simulator: `-mockSongs YES`.
    static let launchArgument = "mockSongs"

    static let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"

    /// True in Xcode previews, and in the simulator when launched with `-mockSongs YES`.
    /// Never true on a device, so the shared scheme's launch argument is safe there.
    static let isEnabled: Bool = {
        if isPreview { return true }
        #if targetEnvironment(simulator)
            return UserDefaults.standard.bool(forKey: launchArgument)
        #else
            return false
        #endif
    }()
}

enum MockSongs {
    private static var installed = false

    /// Replace the song list with fresh sample songs. Runs once per launch.
    static func install() {
        guard MockMode.isEnabled, !installed else { return }
        installed = true
        appLog.info("Mock mode: installing sample songs")

        // Start each launch from the same state.
        try? FileManager.default.removeItem(at: Storage.rootURL)
        AppDefaults.store.removePersistentDomain(forName: AppDefaults.mockSuiteName)

        let songList = SongList.shared
        addToneSong(to: songList)
        addSong(
            to: songList, title: "Morning Practice", artist: "Practice Room", album: "Etudes",
            clips: [
                ("Warm up\nLong tones, slow and even.", 15),
                ("Scales\nTwo octaves, quarter = 80.", 20),
                ("Etude bars 1-8\nWatch the crescendo into bar 5.", 25),
                ("Etude bars 9-16", 20),
                ("Cool down", 15),
            ],
            imageClips: [0, 2])
        addSong(
            to: songList, title: "Long Form Lecture", artist: "Guest Speaker", album: "Talks",
            clips: (1...12).map { ("Section \($0)\nNotes for section \($0) of the talk.", 30) },
            imageClips: [])

        // Load the songs back the way the app does at launch, then start publishing the time.
        songList.resumeFromDisk()
        songList.startUpdateTimer()
        if MockMode.isPreview {
            // Previews should show the controls, not start playing and hide them.
            Navigator.shared.autoPlayDone = true
        }
    }

    /// A song that plays a generated tone through AVPlayer, a different pitch for each clip.
    private static func addToneSong(to songList: SongList) {
        let durations: [TimeInterval] = [6, 6, 6, 6]
        let audio: URL
        do {
            audio = try MockAudio.makeToneFile(
                named: "mock-tones", duration: durations.reduce(0, +), sections: durations.count, rampUp: true)
        } catch {
            appLog.error("Mock tone file failed: \(error.localizedDescription, privacy: .public)")
            return
        }
        let song = songList.importSong(
            from: MockAudio.songJSON(title: "Tone Study", url: audio, clipDurations: durations), into: nil)
        let notes = ["A 440 Hz", "E 660 Hz", "B 990 Hz", "F# 1485 Hz"]
        for (index, clip) in song.clips.enumerated() {
            clip.notation = "Clip \(index + 1)\n\(notes[index])"
        }
        finish(song, artist: "SongClips", album: "Test Tones", imageClips: Array(song.clips.indices))
    }

    /// A song with no media. It plays on SongList's simulated clock.
    private static func addSong(
        to songList: SongList, title: String, artist: String, album: String,
        clips: [(notes: String, duration: TimeInterval)], imageClips: [Int]
    ) {
        let json = MockAudio.songJSON(title: title, url: nil, clipDurations: clips.map(\.duration))
        let song = songList.importSong(from: json, into: nil)
        for (clip, source) in zip(song.clips, clips) {
            clip.notation = source.notes
        }
        finish(song, artist: artist, album: album, imageClips: imageClips)
    }

    private static func finish(_ song: Song, artist: String, album: String, imageClips: [Int]) {
        song.initDeferred = false
        song.label = song.title
        song.artist = artist
        song.albumTitle = album
        for index in imageClips {
            song.clip(at: index)?.saveNewImage(clipImage(index))
        }
        song.saveToDisk()
    }

    /// A colored card with the clip number, standing in for a clip's photo.
    private static func clipImage(_ index: Int) -> UIImage {
        let size = CGSize(width: 400, height: 300)
        let color = UIColor(hue: CGFloat(index % 6) / 6, saturation: 0.5, brightness: 0.9, alpha: 1)
        return UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let text = "\(index + 1)" as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 160),
                .foregroundColor: UIColor.white,
            ]
            let textSize = text.size(withAttributes: attributes)
            text.draw(
                at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2),
                withAttributes: attributes)
        }
    }

    /// A song whose media is not in the Music library, for previewing MissingMediaView.
    static var missingSong: Song {
        let song = Song()
        song.title = "Lost Song"
        song.albumTitle = "Missing Album"
        song.artist = "Unknown Artist"
        song.sourceRef = AppConfig.webSite
        return song
    }
}

/// Wraps a screen for an Xcode preview: installs the sample songs first,
/// and selects sample song `song` (0: tones on AVPlayer, 1-2: no media).
struct MockPreview<Content: View>: View {
    private let content: Content

    init(song: Int = 0, @ViewBuilder content: () -> Content) {
        MockSongs.install()
        let songList = SongList.shared
        if songList.songs.indices.contains(song) {
            songList.selectSong(songList.song(at: song))
        }
        self.content = content()
    }

    var body: some View { content }
}
