import SwiftUI

// Keep the destination alive while SwiftUI swaps the player and the drop targets.
@MainActor final class ShelfDropView: NSView {
    var onTarget: ((ShelfTarget?, Bool) -> Void)?
    var onDrop: ((ShelfTarget, [URL]) -> Bool)?
    var onPromises: (([NSFilePromiseReceiver]) -> Bool)?
    var canEnter: (() -> Bool)?
    var canShowAirDrop: (() -> Bool)?
    private var active = false
    private var offersFiles = false
    private var highlighted: ShelfTarget = .shelf

    init(content: NSView) {
        super.init(frame: content.frame)
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes([.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map {
            NSPasteboard.PasteboardType($0)
        })
    }

    required init?(coder: NSCoder) { nil }

    static func urls(on pasteboard: NSPasteboard) -> [URL] {
        let objects = pasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true])
        return objects?.compactMap { $0 as? URL }.filter(\.isFileURL) ?? []
    }

    // This rectangle matches the right-hand card, in the panel's bottom-up coordinates.
    static func airDropRect(width: CGFloat) -> CGRect {
        CGRect(x: width / 2 + 5, y: 16, width: max(0, width / 2 - 21),
               height: IslandLayout.shelfHeight - 22)
    }

    private func destination(at location: NSPoint) -> ShelfTarget {
        let point = convert(location, from: nil)
        if offersFiles, canShowAirDrop?() == true,
           Self.airDropRect(width: bounds.width).contains(point) { return .airDrop }
        return .shelf
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard !(sender.draggingSource is FileDragView),
              sender.draggingSourceOperationMask.contains(.copy),
              canEnter?() == true else { return [] }
        let board = sender.draggingPasteboard
        offersFiles = board.canReadObject(forClasses: [NSURL.self],
                                          options: [.urlReadingFileURLsOnly: true])
        guard offersFiles || board.canReadObject(forClasses: [NSFilePromiseReceiver.self], options: nil)
        else { return [] }
        active = true
        highlighted = .shelf
        onTarget?(highlighted, offersFiles)
        return .copy
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard active else { return [] }
        highlighted = destination(at: sender.draggingLocation)
        onTarget?(highlighted, offersFiles)
        return .copy
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool { active }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard active else { return false }
        defer { endDrag() }
        let board = sender.draggingPasteboard
        let urls = Self.urls(on: board)
        if !urls.isEmpty {
            // A fast drop during expansion must not open a target that never highlighted.
            let target = destination(at: sender.draggingLocation)
            return onDrop?(target == highlighted ? target : .shelf, urls) == true
        }
        let objects = board.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil)
        guard let receivers = objects as? [NSFilePromiseReceiver], !receivers.isEmpty else { return false }
        return onPromises?(receivers) == true
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) { endDrag() }
    override func draggingEnded(_ sender: any NSDraggingInfo) { endDrag() }

    private func endDrag() {
        guard active else { return }
        active = false
        offersFiles = false
        onTarget?(nil, false)
    }
}

struct FileDragSurface: NSViewRepresentable {
    let file: URL
    let shelf: FileShelf
    let thumbnail: CGImage?

    func makeNSView(context: Context) -> FileDragView { FileDragView() }

    func updateNSView(_ view: FileDragView, context: Context) {
        view.file = file
        view.shelf = shelf
        view.thumbnail = thumbnail
        view.toolTip = file.path
    }
}

// A real NSURL pasteboard writer allows dropping into Finder as well as other apps.
final class FileDragView: NSView, NSDraggingSource {
    var file: URL?
    weak var shelf: FileShelf?
    var thumbnail: CGImage?
    private var start: CGPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        start = event.locationInWindow
    }

    override func mouseUp(with event: NSEvent) {
        defer { start = nil }
        guard start != nil, let file, let shelf, bounds.contains(convert(event.locationInWindow, from: nil))
        else { return }
        if event.clickCount >= 2 { shelf.showPreview(file) }
        else { shelf.select(file, extending: event.modifierFlags.contains(.command)) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start, let file, let shelf else { return }
        let p = event.locationInWindow
        guard hypot(p.x - start.x, p.y - start.y) >= 4 else { return }
        self.start = nil
        let urls = shelf.dragItems(startingAt: file)
        guard !urls.isEmpty else { return }
        let point = convert(p, from: nil)
        let items = Self.makeItems(urls, at: point, primary: file, thumbnail: thumbnail)
        shelf.setDraggingOut(true)
        let session = beginDraggingSession(with: items, event: event, source: self)
        session.draggingFormation = .stack
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    static func makeItems(_ urls: [URL], at point: CGPoint, primary: URL,
                          thumbnail: CGImage?) -> [NSDraggingItem] {
        urls.map { url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let image: NSImage
            if url == primary, let thumbnail {
                image = NSImage(cgImage: thumbnail, size: .zero)
            } else {
                image = NSWorkspace.shared.icon(forFile: url.path)
            }
            let ratio = min(1, 54 / max(1, image.size.width, image.size.height))
            let size = NSSize(width: image.size.width * ratio, height: image.size.height * ratio)
            item.setDraggingFrame(NSRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                         width: size.width, height: size.height), contents: image)
            return item
        }
    }

    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint,
                         operation: NSDragOperation) {
        shelf?.setDraggingOut(false)
    }
}
