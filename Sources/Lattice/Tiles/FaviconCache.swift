import AppKit
import Observation
import LatticeKit

/// Favicons for link tiles: read from the vault's cache, else fetched once per launch.
@Observable
final class FaviconCache {
    private(set) var images: [String: NSImage] = [:]
    @ObservationIgnored private var service: FaviconService?
    @ObservationIgnored private var fetches = true
    @ObservationIgnored private var tried: Set<String> = []

    /// `fetches` is false in test runs, so snapshots never depend on the network.
    func open(cacheDirectory: URL, fetches: Bool) {
        service = FaviconService(cacheDirectory: cacheDirectory)
        self.fetches = fetches
        images = [:]
        tried = []
    }

    func image(for url: URL) -> NSImage? {
        url.host().flatMap { images[$0] }
    }

    /// Loads the cached icon for the URL's host, or fetches it. A failed fetch is retried on the next launch.
    func request(_ url: URL) {
        guard let host = url.host(), let service, tried.insert(host).inserted else { return }
        if let image = NSImage(contentsOf: service.cacheURL(host: host)) {
            images[host] = image
        } else if fetches {
            Task { _ = await fetch(url, host: host, service: service) }
        }
    }

    /// The page title for a new link; its favicon is cached on the way.
    func fetchTitle(_ url: URL) async -> String? {
        guard fetches, let service, let host = url.host() else { return nil }
        tried.insert(host)
        return await fetch(url, host: host, service: service)
    }

    private func fetch(_ url: URL, host: String, service: FaviconService) async -> String? {
        let result = await service.fetch(url)
        if let data = result.icon, let image = NSImage(data: data) { images[host] = image }
        return result.title
    }
}
