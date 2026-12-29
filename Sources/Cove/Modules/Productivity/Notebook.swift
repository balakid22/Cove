import Foundation
import Observation

struct ChecklistItem: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var completed = false
}

@Observable @MainActor final class Notebook {
    private struct Document: Codable {
        let text: String
        let items: [ChecklistItem]
    }

    private(set) var items: [ChecklistItem] = []
    var text = "" { didSet { if text != oldValue { changed() } } }
    private(set) var unsaved = false
    private(set) var problem: String?
    @ObservationIgnored private let url: URL
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var pending: Task<Void, Never>?

    init(file: URL? = nil) {
        url = file ?? URL.applicationSupportDirectory.appending(path: "Cove/Notebook.json")
    }

    func load() {
        guard !loaded else { return }
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: url))
                text = document.text
                items = document.items
            }
            loaded = true
            problem = nil
        } catch {
            problem = "Couldn’t open the notebook. The original is unchanged."
        }
    }

    var editable: Bool { loaded }

    @discardableResult func add(_ title: String) -> Bool {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard loaded, !cleaned.isEmpty else { return false }
        items.insert(ChecklistItem(id: UUID(), title: cleaned), at: 0)
        changed()
        return true
    }

    func toggle(_ item: ChecklistItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].completed.toggle()
        changed()
    }

    func remove(_ item: ChecklistItem) {
        items.removeAll { $0.id == item.id }
        changed()
    }

    private func changed() {
        guard loaded else { return }
        unsaved = true
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            self?.save()
        }
    }

    func save() {
        pending?.cancel()
        pending = nil
        guard loaded, unsaved else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let data = try JSONEncoder().encode(Document(text: text, items: items))
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            unsaved = false
            problem = nil
        } catch {
            problem = "Couldn’t save to this Mac. Retry before quitting."
        }
    }
}
