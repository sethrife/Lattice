import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The parts of a web page Lattice uses for a new link: its title and icon candidates.
public enum PageMeta {
    /// The `<title>` (entities decoded, whitespace collapsed) and icon URLs in the
    /// order to try: apple-touch-icon, other icons, then `/favicon.ico`.
    public static func parse(html: String, baseURL: URL) -> (title: String?, icons: [URL]) {
        var title: String?
        if let match = html.firstMatch(of: #/(?is)<title[^>]*>(.*?)</title>/#) {
            let cleaned = decodeEntities(String(match.1))
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            title = cleaned.isEmpty ? nil : cleaned
        }
        var touch: [URL] = []
        var icons: [URL] = []
        for tag in html.matches(of: #/(?is)<link\b[^>]*>/#) {
            let text = String(tag.0)
            guard let rel = attribute("rel", in: text)?.lowercased(), rel.contains("icon"),
                  let href = attribute("href", in: text),
                  let url = URL(string: decodeEntities(href), relativeTo: baseURL)?.absoluteURL else { continue }
            if rel.contains("apple-touch-icon") { touch.append(url) } else { icons.append(url) }
        }
        var result = touch + icons
        if let fallback = URL(string: "/favicon.ico", relativeTo: baseURL)?.absoluteURL, !result.contains(fallback) {
            result.append(fallback)
        }
        return (title, result)
    }

    static func attribute(_ name: String, in tag: String) -> String? {
        let pattern = try! Regex<(Substring, Substring?, Substring?, Substring?)>(
            #"(?i)\b"# + name + #"\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#)
        guard let match = tag.firstMatch(of: pattern) else { return nil }
        return (match.1 ?? match.2 ?? match.3).map(String.init)
    }

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "#39": "'", "nbsp": " ", "ndash": "–", "mdash": "—"]
        return text.replacing(#/&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+|#39);/#) { match in
            let name = String(match.1)
            if let value = named[name] { return value }
            let scalar = name.hasPrefix("#x") ? UInt32(name.dropFirst(2), radix: 16)
                : name.hasPrefix("#") ? UInt32(name.dropFirst()) : nil
            return scalar.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? String(match.0)
        }
    }
}

/// Fetches a link's page title and favicon (spec §6), caching icons as
/// 64 px PNGs in `.lattice/favicons/<host>.png`. Every request times out after 5 s.
public actor FaviconService {
    public let cacheDirectory: URL
    private let session: URLSession
    static let side = 64

    public init(cacheDirectory: URL) {
        self.cacheDirectory = cacheDirectory
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 5
        session = URLSession(configuration: config)
    }

    nonisolated public func cacheURL(host: String) -> URL {
        cacheDirectory.appending(path: "\(host).png")
    }

    /// The page's title, and its icon as PNG data (also saved to the cache).
    public func fetch(_ url: URL) async -> (title: String?, icon: Data?) {
        var title: String?
        var candidates: [URL] = []
        if let (data, response) = try? await session.data(from: url),
           (response as? HTTPURLResponse)?.statusCode ?? 200 < 400 {
            let html = String(decoding: data.prefix(512 * 1024), as: UTF8.self)
            (title, candidates) = PageMeta.parse(html: html, baseURL: response.url ?? url)
        } else if let fallback = URL(string: "/favicon.ico", relativeTo: url)?.absoluteURL {
            candidates = [fallback]
        }
        for candidate in candidates.prefix(4) {
            guard let (data, response) = try? await session.data(from: candidate),
                  (response as? HTTPURLResponse)?.statusCode ?? 200 < 400,
                  let png = Self.resizedPNG(data) else { continue }
            if let host = url.host() {
                try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
                try? png.write(to: cacheURL(host: host), options: .atomic)
            }
            return (title, png)
        }
        return (title, nil)
    }

    /// Any image format ImageIO reads (PNG, ICO, JPEG, GIF…) as a PNG at most 64 px wide.
    static func resizedPNG(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: side,
              ] as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
