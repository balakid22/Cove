import AppKit
import Testing
@testable import Cove

@MainActor private final class SharingSpy: AirDropSharing {
    private(set) var batches: [[URL]] = []
    var finish: (@MainActor (String?) -> Void)?
    func present(_ files: [URL], completion: @escaping @MainActor (String?) -> Void) {
        batches.append(files)
        finish = completion
    }
}

private struct ShelfFixtures {
    let folder: URL
    let files: [URL]

    init() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CoveFixture-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        folder = directory
        files = ["Cove.png", "Brief.txt", "Sketches", "Notes.md"].map {
            directory.appendingPathComponent($0, isDirectory: $0 == "Sketches")
        }
        let preview = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Docs/PlayerExpanded.png")
        try FileManager.default.copyItem(at: preview, to: files[0])
        try "Cove sample document".write(to: files[1], atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: files[2], withIntermediateDirectories: false)
        try "# Shelf\n\nRemember to pack the camera.".write(to: files[3], atomically: true, encoding: .utf8)
    }

    func clean() { try? FileManager.default.removeItem(at: folder) }
}

@Test @MainActor func fileSelectionDragAndRemoval() throws {
    _ = NSApplication.shared
    let fixtures = try ShelfFixtures()
    defer { fixtures.clean() }
    let shelf = FileShelf()
    let urls = fixtures.files
    let web = try #require(URL(string: "https://example.org"))
    #expect(!shelf.add([web]))
    #expect(shelf.add(urls + [urls[1], web]))
    #expect(shelf.files == urls)
    #expect(shelf.shareItems == urls)
    shelf.select(urls[0], extending: false)
    #expect(shelf.previewItem == urls[0])
    shelf.select(urls[2], extending: true)
    #expect(shelf.previewItem == nil)
    let selected = [urls[0], urls[2]]
    #expect(shelf.shareItems == selected)
    #expect(shelf.dragItems(startingAt: urls[0]) == selected)
    #expect(shelf.dragItems(startingAt: urls[1]) == [urls[1]])
    let items = FileDragView.makeItems(selected, at: .zero, primary: urls[0], thumbnail: nil)
    #expect(items.count == 2)
    let outgoing = NSPasteboard.withUniqueName()
    defer { outgoing.releaseGlobally() }
    let writers = items.compactMap { $0.item as? NSPasteboardWriting }
    #expect(outgoing.writeObjects(writers))
    #expect(ShelfDropView.urls(on: outgoing) == selected)
    shelf.remove(urls[0])
    #expect(shelf.shareItems == [urls[2]])
    shelf.clear()
    #expect(shelf.files.isEmpty)
    #expect(shelf.selection.isEmpty)
    shelf.shutdown()
    #expect(urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    #expect(try String(contentsOf: urls[1], encoding: .utf8) == "Cove sample document")
}

@Test @MainActor func promisedFileOwnership() throws {
    let fixtures = try ShelfFixtures()
    defer { fixtures.clean() }
    let temp = PromisedFiles()
    let dir = try temp.makeDirectory()
    defer { temp.cleanup() }
    let delivered = dir.appendingPathComponent("Attachment.txt")
    try Data("Attachment".utf8).write(to: delivered)
    #expect(temp.claim(fixtures.files[1], in: dir) == nil)
    temp.release(fixtures.files[1])
    #expect(FileManager.default.fileExists(atPath: fixtures.files[1].path))
    let accepted = try #require(temp.claim(delivered, in: dir))
    #expect(temp.hasFiles)
    temp.release(accepted)
    #expect(!FileManager.default.fileExists(atPath: delivered.path))
    #expect(!temp.hasFiles)
    temp.cleanup()
    #expect(!FileManager.default.fileExists(atPath: dir.path))
}

@Test @MainActor func promisedFilesRejectLinksAndReplacedDirectories() throws {
    let fixtures = try ShelfFixtures()
    defer { fixtures.clean() }
    let manager = FileManager.default
    let temp = PromisedFiles()
    let dir = try temp.makeDirectory()
    defer { try? manager.removeItem(at: dir) }
    let link = dir.appendingPathComponent("Linked.txt")
    try manager.createSymbolicLink(at: link, withDestinationURL: fixtures.files[1])
    #expect(temp.claim(link, in: dir) == nil)
    let delivered = dir.appendingPathComponent("Brief.txt")
    try Data("Attachment".utf8).write(to: delivered)
    let accepted = try #require(temp.claim(delivered, in: dir))
    try manager.removeItem(at: dir)
    try manager.createSymbolicLink(at: dir, withDestinationURL: fixtures.folder)
    #expect(temp.claim(delivered, in: dir) == nil)
    temp.release(accepted)
    temp.cleanup()
    #expect(try String(contentsOf: fixtures.files[1], encoding: .utf8) == "Cove sample document")
}

@Test @MainActor func unavailableAndCancelledSharesPreserveFiles() throws {
    _ = NSApplication.shared
    let fixtures = try ShelfFixtures()
    defer { fixtures.clean() }
    let service = SharingSpy()
    let shelf = FileShelf(airDrop: service)
    let missing = fixtures.folder.appendingPathComponent("Gone.jpg")
    let urls = fixtures.files
    shelf.add(urls + [missing])
    #expect(!shelf.share(shelf.shareItems))
    #expect(shelf.notice != nil)
    #expect(service.batches.isEmpty)
    shelf.select(urls[0], extending: false)
    #expect(shelf.share(shelf.shareItems))
    #expect(shelf.busy)
    #expect(!shelf.share(shelf.shareItems))
    shelf.clear()
    #expect(shelf.files.count == 5)
    service.finish?(nil)
    #expect(!shelf.busy)
    #expect(shelf.notice == nil)
    #expect(shelf.share(shelf.shareItems))
    service.finish?("Unavailable")
    #expect(shelf.notice == "Unavailable")
    #expect(shelf.files == urls + [missing])
}

@Test @MainActor func quickLookImageThumbnail() async throws {
    _ = NSApplication.shared
    let fixtures = try ShelfFixtures()
    defer { fixtures.clean() }
    let image = await ShelfThumbnail.make(for: fixtures.files[0])
    #expect(image != nil)
    #expect((image?.width ?? 0) > 0)
}

// Feed AppKit's actual destination methods a private pasteboard, without
// intercepting the user's mouse or touching the system clipboard.
@MainActor private final class DragFixture: NSObject, NSDraggingInfo {
    var draggingDestinationWindow: NSWindow?
    var draggingSourceOperationMask: NSDragOperation = .copy
    var draggingLocation: CGPoint = .zero
    var draggedImageLocation: CGPoint = .zero
    nonisolated var draggedImage: NSImage? { nil }
    let draggingPasteboard = NSPasteboard.withUniqueName()
    var draggingSource: Any?
    let draggingSequenceNumber = 1
    var draggingFormation: NSDraggingFormation = .default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight { .none }
    func resetSpringLoading() {}
    func slideDraggedImage(to screenPoint: NSPoint) {}
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions = [], for view: NSView?,
                                classes classArray: [AnyClass],
                                searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
}

@Test(arguments: Preferences.Form.allCases) @MainActor func shelfDragLifecycle(form: Preferences.Form) async throws {
    _ = NSApplication.shared
    let fixtures = try ShelfFixtures()
    defer { fixtures.clean() }
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let spy = SharingSpy()
    let shelf = FileShelf(airDrop: spy)
    let store = SettingsStore(defaults: defaults)
    store.values.form = form
    let prefix = form == .island ? "Island" : ""
    let island = IslandController(settings: store, shelf: shelf, openSettings: {})
    let screen = try #require(NSScreen.screens.first)
    island.position(on: screen)
    let view = try #require(island.panel.contentView as? ShelfDropView)
    let sender = DragFixture()
    sender.draggingDestinationWindow = island.panel
    let board = sender.draggingPasteboard
    defer { board.releaseGlobally() }
    #expect(view.registeredDraggedTypes.contains(.fileURL))
    board.setString("Hello", forType: .string)
    #expect(view.draggingEntered(sender).isEmpty)
    board.clearContents()
    #expect(board.writeObjects(fixtures.files as [NSURL]))
    sender.draggingSourceOperationMask = .move
    #expect(view.draggingEntered(sender).isEmpty)
    sender.draggingSourceOperationMask = .copy
    #expect(view.draggingEntered(sender) == .copy)
    #expect(island.state.target == .shelf)
    #expect(island.state.expanded)
    island.hoverChanged(false)
    try await waitForUI { !island.isAnimating }
    #expect(island.state.expanded)
    #expect(island.panel.frame.height == island.state.headerHeight + IslandLayout.shelfHeight)
    let gap: CGFloat = form == .island ? screen.safeAreaInsets.top + store.values.topGap : 0
    let expectedTop: CGFloat = screen.frame.maxY - gap
    #expect(island.panel.frame.maxY == expectedTop)
    let zone = ShelfDropView.airDropRect(width: view.bounds.width)
    sender.draggingLocation = CGPoint(x: zone.midX, y: zone.midY)
    #expect(view.draggingUpdated(sender) == .copy)
    #expect(island.state.target == .airDrop)
    try recordIfRequested(view, as: prefix + "DropTargets")
    view.draggingExited(sender)
    #expect(!island.state.showingShelf)
    #expect(shelf.files.isEmpty)
    #expect(spy.batches.isEmpty)
    island.togglePin()
    island.showSection(.shelf)
    try recordIfRequested(view, as: prefix + "ShelfEmpty")
    sender.draggingLocation = CGPoint(x: 45, y: 70)
    #expect(view.draggingEntered(sender) == .copy)
    #expect(view.prepareForDragOperation(sender))
    #expect(view.performDragOperation(sender))
    view.draggingEnded(sender)
    #expect(island.state.section == .shelf)
    #expect(shelf.files.count == 4)
    #expect(spy.batches.isEmpty)
    shelf.select(fixtures.files[0], extending: false)
    func descendants(_ root: NSView) -> [NSView] {
        root.subviews.flatMap { [$0] + descendants($0) }
    }
    try await waitForUI {
        !island.isAnimating && descendants(view).compactMap { $0 as? FileDragView }.count == 4
    }
    try recordIfRequested(view, as: prefix + "Shelf")
    let cells = descendants(view).compactMap { $0 as? FileDragView }
    #expect(cells.count == 4)
    if let first = cells.first {
        let frame = first.convert(first.bounds, to: view)
        #expect(frame.width == 100)
        #expect(frame.height == 109)
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let hit = view.hitTest(center)
        let reachesDragSource = hit === first
        #expect(reachesDragSource)
        let removeHit = view.hitTest(CGPoint(x: frame.maxX - 12, y: frame.maxY - 12))
        let separateRemoveButton = removeHit !== first && removeHit != nil
        #expect(separateRemoveButton)
    }
    let item = fixtures.files[1]
    board.clearContents()
    #expect(board.writeObjects([item as NSURL]))
    sender.draggingLocation = CGPoint(x: zone.midX, y: zone.midY)
    #expect(view.draggingEntered(sender) == .copy)
    #expect(view.draggingUpdated(sender) == .copy)
    #expect(view.performDragOperation(sender))
    try await waitForUI { !spy.batches.isEmpty }
    #expect(spy.batches == [[item]])
    #expect(island.state.pinned)
    spy.finish?(nil)
    shelf.setDraggingOut(true)
    island.hoverChanged(false)
    island.togglePin()
    try await Task.sleep(for: .milliseconds(220))
    #expect(island.state.expanded)
    shelf.setDraggingOut(false)
    island.hoverChanged(false)
    try await waitForUI { !island.state.expanded }
    #expect(!island.state.expanded)
    shelf.shutdown()
}

private final class PromisedText: NSObject, NSFilePromiseProviderDelegate {
    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider,
                             fileNameForType fileType: String) -> String { "Attachment.txt" }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
                             completionHandler: @escaping (Error?) -> Void) {
        do {
            try Data("Promised text".utf8).write(to: url, options: .withoutOverwriting)
            completionHandler(nil)
        } catch { completionHandler(error) }
    }
}

@Test @MainActor func nativePromiseRouting() throws {
    _ = NSApplication.shared
    let source = PromisedText()
    let sender = DragFixture()
    let board = sender.draggingPasteboard
    let provider = NSFilePromiseProvider(fileType: "public.plain-text", delegate: source)
    defer {
        withExtendedLifetime((provider, source)) {}
        board.releaseGlobally()
    }
    try #require(board.writeObjects([provider]))
    let destination = ShelfDropView(content: NSView())
    destination.canEnter = { true }
    // AppKit only permits fulfillment inside an active, system-managed drag.
    // Verify routing here and exercise ownership separately with local fixtures.
    var count = 0
    destination.onPromises = { promises in
        count = promises.count
        return true
    }
    #expect(destination.draggingEntered(sender) == .copy)
    #expect(destination.performDragOperation(sender))
    #expect(count == 1)
}
