import SwiftUI

final class IslandPanel: NSPanel {
    var inputHeight: CGFloat = 0
    var typingEnded: (() -> Void)?
    var handleGesture: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { inputHeight > 0 }
    override var canBecomeMain: Bool { false }
    var editing: Bool {
        isKeyWindow && (firstResponder is NSText || firstResponder is NSTextField || firstResponder is NSDatePicker)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel || event.type == .swipe,
           handleGesture?(event) == true { return }
        if event.type == .leftMouseDown, canBecomeKey,
           event.locationInWindow.y < inputHeight, !isKeyWindow {
            makeKey()
        }
        if event.type == .keyDown, event.keyCode == 53, isKeyWindow {
            finishTyping()
            return
        }
        super.sendEvent(event)
    }

    // Menu-bar agents have no Edit menu to route the usual text shortcuts.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if let text = firstResponder as? NSTextView, flags == .command || flags == [.command, .shift] {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "a": text.selectAll(nil)
            case "c": text.copy(nil)
            case "x": text.cut(nil)
            case "v": text.pasteAsPlainText(nil)
            case "z":
                if flags.contains(.shift) { text.undoManager?.redo() } else { text.undoManager?.undo() }
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    func finishTyping() {
        guard isKeyWindow else { return }
        makeFirstResponder(nil)
        resignKey()
    }

    override func resignKey() {
        super.resignKey()
        typingEnded?()
    }

    // Top-center deliberately overlaps the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        isReleasedWhenClosed = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
        isExcludedFromWindowsMenu = true
    }
}

final class IslandHost: NSHostingView<IslandView> {
    var hover: ((Bool) -> Void)?
    var move: ((CGPoint) -> Void)?

    func installTracking() {
        sizingOptions = []
        safeAreaRegions = []
        addTrackingArea(NSTrackingArea(rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag],
            owner: self))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) {
        mouseMoved(with: event)
        hover?(true)
    }
    override func mouseMoved(with event: NSEvent) { move?(event.locationInWindow) }
    override func mouseExited(with event: NSEvent) { hover?(false) }
}
