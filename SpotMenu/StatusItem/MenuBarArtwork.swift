import AppKit
import SwiftUI

/// The album art in the menu bar item. A song's artwork replaces the previous
/// one once it has downloaded, so the item never shows a placeholder.
@MainActor
final class MenuBarArtwork {
    private(set) var image: Image?

    /// One session, so the artwork download reuses the warm-up's connection.
    private let session = URLSession(configuration: .default)
    private var url: URL?
    private var warmedUpFor: URL?

    /// Downloads the artwork when the song changes; posts
    /// `contentModelDidUpdate` once `image` holds it.
    func update(for model: PlaybackModel) {
        guard let url = model.imageURL else {
            self.url = nil
            image = model.image
            return
        }
        if model.isPlaying, url != warmedUpFor, Self.secondsLeft(in: model) <= 5 {
            warmedUpFor = url
            warmUp(url)
        }
        guard url != self.url else { return }
        self.url = url
        Task {
            let data = try? await session.data(from: Self.small(url)).0
            guard url == self.url else { return }
            image = data.flatMap(NSImage.init(data:)).map(Image.init(nsImage:))
            NotificationCenter.default.post(name: .contentModelDidUpdate, object: nil)
        }
    }

    /// Opens a connection to the artwork server before the song ends, so the
    /// next song's artwork takes one round trip instead of a new connection.
    private func warmUp(_ url: URL) {
        var request = URLRequest(
            url: Self.small(url), cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "HEAD"
        session.dataTask(with: request).resume()
    }

    private static func secondsLeft(in model: PlaybackModel) -> TimeInterval {
        model.totalTime - model.currentTime
            - Date().timeIntervalSince(model.currentTimeDate)
    }

    /// Spotify serves each album cover at 640, 300 and 64 pixels, under the
    /// same name with a different prefix. 64 covers the largest size (32 pt at 2x).
    private static func small(_ url: URL) -> URL {
        let large = "ab67616d0000b273"
        let small = "ab67616d00004851"
        let name = url.lastPathComponent
        guard url.host == "i.scdn.co", name.hasPrefix(large) else { return url }
        return url.deletingLastPathComponent()
            .appendingPathComponent(small + name.dropFirst(large.count))
    }
}
