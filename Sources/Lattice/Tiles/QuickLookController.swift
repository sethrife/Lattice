import AppKit
import Quartz

/// The Quick Look panel for file tiles. The app delegate hands it control
/// (`acceptsPreviewPanelControl`), and this supplies the files.
final class QuickLookController: NSObject {
    static let shared = QuickLookController()
    private(set) var urls: [URL] = []

    var isVisible: Bool { QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible }

    /// Shows these files, or closes the panel when it already shows them.
    func toggle(_ urls: [URL]) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible, urls == self.urls {
            panel.orderOut(nil)
            return
        }
        self.urls = urls
        if panel.isVisible { panel.reloadData() } else { panel.makeKeyAndOrderFront(nil) }
    }

    func close() {
        if isVisible { QLPreviewPanel.shared().orderOut(nil) }
    }
}

extension QuickLookController: @preconcurrency QLPreviewPanelDataSource {
    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { urls.count }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        urls[index] as NSURL
    }
}
