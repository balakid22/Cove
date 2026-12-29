import AppKit
import QuickLookUI
import QuickLookThumbnailing

@MainActor
protocol AirDropSharing {
    func present(_ files: [URL], completion: @escaping @MainActor (String?) -> Void)
}

@MainActor
final class NativeAirDrop: NSObject, AirDropSharing, NSSharingServiceDelegate {
    private(set) var cancelled = false
    private var service: NSSharingService?
    private var completion: (@MainActor (String?) -> Void)?

    func present(_ files: [URL], completion: @escaping @MainActor (String?) -> Void) {
        cancelled = false
        guard service == nil, !files.isEmpty,
              let sharing = NSSharingService(named: .sendViaAirDrop),
              sharing.canPerform(withItems: files) else {
            completion("AirDrop is unavailable for these files.")
            return
        }
        self.completion = completion
        service = sharing
        sharing.delegate = self
        NSApp.activate(ignoringOtherApps: true)
        sharing.perform(withItems: files)
    }

    func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        finish(nil)
    }

    func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any],
                        error: any Error) {
        cancelled = (error as NSError).code == NSUserCancelledError
        finish(cancelled ? nil : "AirDrop couldn’t share these files.")
    }

    private func finish(_ message: String?) {
        service?.delegate = nil
        service = nil
        let callback = completion
        completion = nil
        callback?(message)
    }
}

@MainActor final class FilePreview: NSObject, NSWindowDelegate {
    private var panel: NSPanel?
    private var item: URL?

    func show(_ url: URL) {
        let window = panel ?? makePanel()
        guard let preview = window.contentView as? QLPreviewView else { return }
        panel = window
        item = url
        window.title = url.lastPathComponent
        preview.previewItem = url as NSURL
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makePanel() -> NSPanel {
        let frame = NSRect(x: 0, y: 0, width: 660, height: 460)
        let window = NSPanel(contentRect: frame, styleMask: [.titled, .closable, .resizable],
                             backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 300, height: 220)
        window.collectionBehavior = [.moveToActiveSpace]
        window.delegate = self
        let view = QLPreviewView(frame: frame, style: .normal)
        view?.autostarts = false
        view?.shouldCloseWithWindow = true
        window.contentView = view
        window.center()
        return window
    }

    func close(ifShowing url: URL? = nil) {
        if url == nil || url == item { panel?.close() }
    }

    func windowWillClose(_ notification: Notification) {
        panel = nil
        item = nil
    }
}

enum ShelfThumbnail {
    static func make(for url: URL) async -> CGImage? {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 80, height: 64),
                                                   scale: 2, representationTypes: .all)
        let result = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        return result?.cgImage
    }
}
