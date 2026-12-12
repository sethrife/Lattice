import Foundation
import Testing
@testable import LatticeKit

@Test func parsesTitleAndIconsInOrder() {
    let html = """
        <html><head>
        <TITLE>
          Team   Wiki &amp; Docs &#8212; Home
        </TITLE>
        <link rel="stylesheet" href="/site.css">
        <link rel="shortcut icon" href="/static/icon.png">
        <link href='https://cdn.example/touch.png' rel='apple-touch-icon'>
        <link rel=icon href=fav.svg>
        </head></html>
        """
    let meta = PageMeta.parse(html: html, baseURL: URL(string: "https://wiki.example/space/page")!)
    #expect(meta.title == "Team Wiki & Docs — Home")
    #expect(meta.icons.map(\.absoluteString) == [
        "https://cdn.example/touch.png",
        "https://wiki.example/static/icon.png",
        "https://wiki.example/space/fav.svg",
        "https://wiki.example/favicon.ico",
    ])
}

@Test func noTitleStillOffersFaviconIco() {
    let meta = PageMeta.parse(html: "<p>hi</p><title>  </title>", baseURL: URL(string: "http://x.example:8080/a")!)
    #expect(meta.title == nil)
    #expect(meta.icons.map(\.absoluteString) == ["http://x.example:8080/favicon.ico"])
}

@Test func resizesImagesToPNG() throws {
    // A 1×1 GIF.
    let gif = Data(base64Encoded: "R0lGODlhAQABAIAAAP///wAAACH5BAEAAAAALAAAAAABAAEAAAICRAEAOw==")!
    let png = try #require(FaviconService.resizedPNG(gif))
    #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    #expect(FaviconService.resizedPNG(Data("not an image".utf8)) == nil)
}
