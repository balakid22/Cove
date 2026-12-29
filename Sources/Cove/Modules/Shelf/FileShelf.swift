import AppKit
import Observation

enum ShelfTarget {
    case shelf, airDrop
}

@MainActor @Observable
final class FileShelf {
    private(set) var files: [URL] = []
    private(set) var selection: Set<URL> = []
    private(set) var notice: String?
    private(set) var sharing = false
    private(set) var choosing = false
    private(set) var receiving = false
    private(set) var draggingOut = false
    @ObservationIgnored var interactionChanged: (() -> Void)?
    @ObservationIgnored private let airDrop: any AirDropSharing
    @ObservationIgnored private let preview = FilePreview()
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private let temporary = PromisedFiles()

    init(airDrop: any AirDropSharing = NativeAirDrop()) {
        self.airDrop = airDrop
    }

    var busy: Bool { sharing || choosing || draggingOut }
    var hasTemporaryFiles: Bool { temporary.pending || temporary.hasFiles }
    var selectedFiles: [URL] { files.filter(selection.contains) }
    var shareItems: [URL] { selection.isEmpty ? files : selectedFiles }
    var previewItem: URL? {
        if selection.count == 1 { return selection.first }
        return files.count == 1 ? files.first : nil
    }

    // Order is stable for multi-item operations. A second drop brings existing files forward.
    @discardableResult
    func add(_ urls: [URL]) -> Bool {
        var seen = Set<URL>()
        let incoming = urls.filter(\.isFileURL).map(\.standardizedFileURL)
            .filter { seen.insert($0).inserted }
        guard !incoming.isEmpty else { return false }
        files = incoming + files.filter { !seen.contains($0) }
        selection.removeAll()
        notice = nil
        return true
    }

    func select(_ url: URL, extending: Bool) {
        guard files.contains(url) else { return }
        if extending {
            if !selection.insert(url).inserted { selection.remove(url) }
        } else {
            selection = selection == [url] ? [] : [url]
        }
        notice = nil
    }

    func deselectAll() {
        selection.removeAll()
    }

    func remove(_ url: URL) {
        guard !busy, files.contains(url) else { return }
        preview.close(ifShowing: url)
        files.removeAll { $0 == url }
        selection.remove(url)
        temporary.release(url)
        notice = nil
    }

    func clear() {
        guard !busy else { return }
        preview.close()
        for url in files { temporary.release(url) }
        files.removeAll()
        selection.removeAll()
        notice = nil
    }

    func shutdown() {
        preview.close()
        temporary.cleanup()
    }

    func chooseFiles() {
        guard !busy else { return }
        choosing = true
        interactionChanged?()
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.allowsMultipleSelection = true
        picker.prompt = "Add to Shelf"
        NSApp.activate(ignoringOtherApps: true)
        picker.begin { [weak self] response in
            guard let self else { return }
            if response == .OK { self.add(picker.urls) }
            self.choosing = false
            self.interactionChanged?()
        }
    }

    func showPreview(_ url: URL) {
        guard files.contains(url), readable([url]) else { return }
        preview.show(url)
    }

    func dragItems(startingAt item: URL) -> [URL] {
        guard files.contains(item), !busy else { return [] }
        let urls = selection.contains(item) ? selectedFiles : [item]
        return readable(urls) ? urls : []
    }

    func setDraggingOut(_ active: Bool) {
        draggingOut = active
        interactionChanged?()
    }

    @discardableResult
    func share(_ urls: [URL]) -> Bool {
        guard !busy, !urls.isEmpty, readable(urls) else { return false }
        sharing = true
        notice = nil
        interactionChanged?()
        airDrop.present(urls) { [weak self] error in
            guard let self else { return }
            self.sharing = false
            if let error { self.message(error) }
            self.interactionChanged?()
        }
        return true
    }

    func receive(_ receivers: [NSFilePromiseReceiver]) -> Bool {
        guard !receivers.isEmpty else { return false }
        do {
            try temporary.receive(receivers) { [weak self] file in
                guard let self else { return }
                self.receiving = self.temporary.pending
                if let file { self.add([file]) }
                else { self.message("Couldn’t receive a file. Try dragging it from Finder.") }
            }
            receiving = temporary.pending
            return true
        } catch {
            message("Couldn’t create a temporary folder.")
            return false
        }
    }

    private func readable(_ urls: [URL]) -> Bool {
        if let missing = urls.first(where: { !$0.isFileURL || !FileManager.default.isReadableFile(atPath: $0.path) }) {
            message("Unavailable • \(missing.lastPathComponent)")
            return false
        }
        return true
    }

    private func message(_ text: String) {
        noticeTask?.cancel()
        notice = text
        noticeTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            self?.notice = nil
        }
    }
}

// Only file promises need local storage. Every receiving directory is freshly
// created by Cove. Existing user files are never added to the ownership map.
@MainActor final class PromisedFiles {
    private let manager = FileManager.default
    private struct DirectoryID: Equatable {
        let device: dev_t
        let inode: ino_t

        init?(_ folder: URL) {
            var info = stat()
            guard lstat(folder.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else { return nil }
            device = info.st_dev
            inode = info.st_ino
        }
    }
    private var directories: [URL: DirectoryID] = [:]
    private var owned: [URL: URL] = [:]
    private var transfers: [UUID: NSFilePromiseReceiver] = [:]
    private let queue = OperationQueue()
    var pending: Bool { !transfers.isEmpty }
    var hasFiles: Bool { !owned.isEmpty }

    func makeDirectory() throws -> URL {
        let folder = manager.temporaryDirectory.appendingPathComponent("Cove-\(UUID())", isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        guard let id = DirectoryID(folder) else { throw CocoaError(.fileWriteUnknown) }
        directories[folder] = id
        return folder
    }

    private func owns(_ folder: URL) -> Bool {
        guard let original = directories[folder] else { return false }
        return DirectoryID(folder) == original
    }

    func receive(_ receivers: [NSFilePromiseReceiver],
                 onFile: @escaping @MainActor (URL?) -> Void) throws {
        let folder = try makeDirectory()
        for receiver in receivers {
            let id = UUID()
            transfers[id] = receiver
            receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) {
                [weak self] url, error in
                let ok = error == nil
                Task { @MainActor in
                    guard let self, self.directories[folder] != nil else { return }
                    self.transfers[id] = nil
                    onFile(ok ? self.claim(url, in: folder) : nil)
                }
            }
        }
    }

    func claim(_ url: URL, in folder: URL) -> URL? {
        guard owns(folder), url.isFileURL else { return nil }
        let file = url.standardizedFileURL
        guard file.deletingLastPathComponent().resolvingSymlinksInPath().path == folder.resolvingSymlinksInPath().path,
              let type = try? manager.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType,
              type == .typeRegular || type == .typeDirectory else { return nil }
        owned[file] = folder
        return file
    }

    func release(_ url: URL) {
        guard let directory = owned.removeValue(forKey: url), owns(directory) else { return }
        // Only delete a direct child of the generated temporary directory.
        let child = directory.appendingPathComponent(url.lastPathComponent)
        try? manager.removeItem(at: child)
    }

    func cleanup() {
        queue.cancelAllOperations()
        transfers.removeAll()
        for directory in directories.keys where owns(directory) { try? manager.removeItem(at: directory) }
        directories.removeAll()
        owned.removeAll()
    }
}
