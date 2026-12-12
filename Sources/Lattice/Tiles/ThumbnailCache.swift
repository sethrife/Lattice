import AppKit
import Observation
import QuickLookThumbnailing

/// Quick Look thumbnails for file tiles (the first page of a PDF or Word file),
/// kept in memory by path and modification date, so a replaced file gets a new one.
@Observable
final class ThumbnailCache {
    private(set) var images: [String: NSImage] = [:]
    @ObservationIgnored private var requested: Set<String> = []

    private static func key(_ url: URL) -> String? {
        guard let date = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate else { return nil }
        return "\(url.path)|\(date.timeIntervalSince1970)"
    }

    func image(for url: URL) -> NSImage? {
        Self.key(url).flatMap { images[$0] }
    }

    /// Makes a thumbnail once. Files Quick Look can't draw keep their file-type icon.
    func request(_ url: URL, side: CGFloat) {
        guard let key = Self.key(url), requested.insert(key).inserted else { return }
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        Task {
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: scale, representationTypes: .thumbnail)
            guard let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage else { return }
            images[key] = image
        }
    }

    /// Self-test: waits for a thumbnail.
    func waitForImage(_ url: URL, side: CGFloat) async -> NSImage? {
        request(url, side: side)
        for _ in 0..<50 {
            if let image = image(for: url) { return image }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return nil
    }
}
