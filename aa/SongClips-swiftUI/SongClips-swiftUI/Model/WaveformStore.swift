//
//  WaveformStore.swift
//  SongClips-swiftUI
//
//  Finds, analyzes and caches each song's Waveform. Saved as waveform.plist in the song's
//  folder (not in song.plist, whose keys must not change), so a song is analyzed once.
//

import Foundation
import Observation

@Observable
final class WaveformStore {
    static let shared = WaveformStore()

    private static let fileName = "waveform.plist"

    private var waveforms: [UUID: Waveform] = [:]
    /// Sources that could not be read, as "songID|url".
    private var failed: Set<String> = []
    @ObservationIgnored private var loading: [UUID: Task<Void, Never>] = [:]

    /// The media file whose audio can be read: a local file or a Music library item.
    /// Streams and protected (DRM or cloud-only) Music library items have none.
    static func sourceURL(for song: Song) -> URL? {
        if let url = song.url { return url.isFileURL ? url : nil }
        return song.mediaItem?.assetURL
    }

    /// True if the song has media that can be graphed (it may still be loading).
    func isAvailable(for song: Song) -> Bool {
        guard let url = Self.sourceURL(for: song) else { return false }
        return !failed.contains(key(song, url))
    }

    /// The song's waveform if ready. Otherwise starts loading it, and observers update when it is ready.
    func waveform(for song: Song) -> Waveform? {
        guard let url = Self.sourceURL(for: song) else { return nil }
        if let waveform = waveforms[song.id], waveform.source == url.absoluteString {
            return waveform
        }
        load(song, url: url)
        return nil
    }

    private func key(_ song: Song, _ url: URL) -> String {
        "\(song.id)|\(url.absoluteString)"
    }

    private func load(_ song: Song, url: URL) {
        let songID = song.id
        guard loading[songID] == nil, !failed.contains(key(song, url)) else { return }
        let failKey = key(song, url)
        let file = song.directoryURL.appendingPathComponent(Self.fileName)
        loading[songID] = Task {
            defer { loading[songID] = nil }
            if let saved = Waveform.read(from: file), saved.source == url.absoluteString {
                waveforms[songID] = saved
                return
            }
            do {
                let waveform = try await Waveform.analyze(url: url)
                waveforms[songID] = waveform
                do {
                    try waveform.write(to: file)
                } catch {
                    appLog.error("Waveform save failed: \(error.localizedDescription, privacy: .public)")
                }
            } catch is CancellationError {
            } catch {
                appLog.error("Waveform analyze failed: \(String(describing: error), privacy: .public)")
                failed.insert(failKey)
            }
        }
    }
}
