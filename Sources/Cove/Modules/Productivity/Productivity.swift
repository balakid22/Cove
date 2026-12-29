import Foundation

@MainActor final class Productivity {
    let planner: Planner
    let notebook: Notebook
    let clipboard: ClipboardHistory

    init(planner: Planner = Planner(), notebook: Notebook = Notebook(),
         clipboard: ClipboardHistory = ClipboardHistory()) {
        self.planner = planner
        self.notebook = notebook
        self.clipboard = clipboard
    }

    func shutdown() {
        notebook.save()
        clipboard.pause()
        clipboard.clear()
    }
}
