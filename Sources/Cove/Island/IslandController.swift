import SwiftUI

@MainActor
final class IslandController {
    let panel = IslandPanel()
    let state: IslandState
    private let settings: SettingsStore
    private let media: MediaCenter
    let shelf: FileShelf
    private var layout: IslandLayout?
    private var inside = false
    private var overControls = false
    private var scrubbing = false
    private var pending: Task<Void, Never>?
    private var display: NSScreen?
    private var displayLink: CADisplayLink?
    var isAnimating: Bool { displayLink != nil }
    private var expansion = Motion()
    private var activity = Motion()
    private var notice = Motion()
    private var queuedUpdate: CoveRelease?
    private var showingUpdate = false
    private var noticeTimeout: Task<Void, Never>?
    private let noticeDuration: Duration
    private let openSettings: () -> Void
    private var gesture = TrackpadGesture()
    private var presentationObservation: NSKeyValueObservation?
    private var presenting = false
    private(set) var hiddenForFullscreen = false

    init(settings: SettingsStore, media: MediaCenter = MediaCenter(), shelf: FileShelf = FileShelf(),
         productivity: Productivity = Productivity(),
         noticeDuration: Duration = .seconds(8),
         openSettings: @escaping () -> Void) {
        state = IslandState(productivity: productivity)
        self.settings = settings
        self.media = media
        self.shelf = shelf
        self.noticeDuration = noticeDuration
        self.openSettings = openSettings
        settings.updates.launchNotice = { [weak self] release in
            guard let self else { return }
            self.queuedUpdate = release
            if release == nil { self.dismissUpdate() }
            else { self.presentUpdateIfReady() }
        }
        applyModules(previous: nil)
        activity = Motion(value: playerTarget)
        let host = IslandHost(rootView: IslandView(settings: settings, state: state, media: media, shelf: shelf,
            showSection: { [weak self] in self?.showSection($0) },
            finishTyping: { [weak self] in self?.panel.finishTyping() },
            scrubChanged: { [weak self] in self?.scrubbingChanged($0) },
            activateCompact: { [weak self] in self?.activateCompact() },
            togglePin: { [weak self] in self?.togglePin() }, openSettings: openSettings,
            reviewUpdate: { [weak self] in self?.reviewUpdate() },
            dismissUpdate: { [weak self] in self?.dismissUpdate() }))
        host.installTracking()
        host.hover = { [weak self] in self?.hoverChanged($0) }
        host.move = { [weak self] in self?.pointerMoved($0) }
        panel.acceptsMouseMovedEvents = true
        panel.handleGesture = { [weak self] in self?.handleGesture($0) ?? false }
        panel.typingEnded = { [weak self] in
            guard let self else { return }
            self.state.productivity.notebook.save()
            if !self.inside { self.hoverChanged(false) }
        }
        let dropView = ShelfDropView(content: host)
        dropView.canEnter = { [weak self] in self?.canAcceptFiles == true }
        dropView.canShowAirDrop = { [weak self] in
            guard let self else { return false }
            return self.expansion.value >= 0.98 && self.state.showingShelf
        }
        dropView.onTarget = { [weak self] target, direct in self?.targetChanged(target, direct: direct) }
        dropView.onDrop = { [weak self] target, urls in self?.acceptDrop(target, urls: urls) ?? false }
        dropView.onPromises = { [weak self] receivers in
            guard let self, self.canAcceptFiles, self.shelf.receive(receivers) else { return false }
            self.showSection(.shelf)
            return true
        }
        panel.contentView = dropView
        shelf.interactionChanged = { [weak self] in
            guard let self else { return }
            self.pending?.cancel()
            if !self.shelf.busy { self.syncPointer() }
        }
        media.availabilityChanged = { [weak self] in
            guard let self else { return }
            if self.settings.values.form == .island, !self.state.expanded,
               self.layout != nil, self.activity.value != self.playerTarget {
                self.animate()
            } else {
                self.activity = Motion(value: self.playerTarget)
                self.render()
            }
            self.syncPointer()
        }
        settings.onChange = { [weak self] previous in
            guard let self else { return }
            let prefs = self.settings.values
            if previous.hidden != prefs.hidden { self.applyModules(previous: previous) }
            if previous.hideInFullscreen != prefs.hideInFullscreen, self.layout != nil {
                self.configureFullscreen()
            }
            self.gesture = TrackpadGesture()
            if previous.form != prefs.form {
                self.finish()
            } else {
                self.render()
            }
            self.syncPointer()
        }
    }

    private func applyModules(previous: Preferences?) {
        let prefs = settings.values
        if !prefs.isEnabled(.shelf) { state.target = nil }
        if previous == nil || !prefs.isEnabled(state.section) {
            panel.finishTyping()
            state.section = prefs.visibleSections.first ?? .player
            if state.expanded { loadNotebookIfNeeded() }
        }
        if !prefs.isEnabled(.player) { media.suspend() }
        else if previous?.isEnabled(.player) == false { media.start() }
        if !prefs.isEnabled(.clipboard) { state.productivity.clipboard.pause() }
        state.productivity.planner.setEnabled(prefs.isEnabled(.calendar), for: .calendar)
        state.productivity.planner.setEnabled(prefs.isEnabled(.reminders), for: .reminders)
    }

    private func loadNotebookIfNeeded() {
        if state.section == .notes || state.section == .reminders { state.productivity.notebook.load() }
    }

    func show() {
        guard let screen = NSScreen.screens.first(where: {
            CGDisplayIsBuiltin($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32 ?? 0) != 0
        }) ?? NSScreen.screens.first else {
            deferUpdate()
            layout = nil
            display = nil
            finish()
            presenting = false
            media.showWaveform(false)
            presentationObservation = nil
            panel.orderOut(nil)
            return
        }
        presenting = true
        position(on: screen)
    }

    // Observe AppKit's active presentation only when needed. No global event
    // tap, window enumeration, polling or Accessibility permission.
    private func configureFullscreen() {
        presentationObservation = nil
        let autoHide = settings.values.hideInFullscreen
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle,
                                    autoHide ? .fullScreenNone : .fullScreenAuxiliary]
        if autoHide {
            presentationObservation = NSApplication.shared.observe(\.currentSystemPresentationOptions) {
                [weak self] _, _ in
                Task { @MainActor in
                    self?.updateVisibility(NSApplication.shared.currentSystemPresentationOptions)
                }
            }
        }
        updateVisibility(NSApplication.shared.currentSystemPresentationOptions)
    }

    func updateVisibility(_ options: NSApplication.PresentationOptions) {
        guard layout != nil else { return }
        hiddenForFullscreen = settings.values.hideInFullscreen && options.contains(.fullScreen)
        if hiddenForFullscreen {
            deferUpdate()
            pending?.cancel()
            inside = false
            gesture = TrackpadGesture()
            panel.finishTyping()
            state.target = nil
            if !state.pinned && !shelf.busy { state.expanded = false }
            finish()
            panel.orderOut(nil)
        } else {
            if presenting && !panel.isVisible { panel.orderFrontRegardless() }
            syncPointer()
        }
    }

    func position(on display: NSScreen) {
        let changedDisplay = self.display != display
        self.display = display
        layout = IslandLayout(display: display)
        if changedDisplay && isAnimating { finish() }
        render()
        configureFullscreen()
    }

    func showSection(_ section: IslandSection) {
        guard !shelf.busy, settings.values.isEnabled(section) else { return }
        if state.section != section { panel.finishTyping() }
        state.section = section
        loadNotebookIfNeeded()
        render()
    }

    private var canAcceptFiles: Bool {
        !hiddenForFullscreen && settings.values.isEnabled(.shelf) && !shelf.busy
    }

    func targetChanged(_ target: ShelfTarget?, direct: Bool) {
        guard target != state.target, target == nil || canAcceptFiles else { return }
        if target != nil { panel.finishTyping() }
        pending?.cancel()
        state.target = target
        state.directAirDrop = direct
        render()
        if target != nil {
            setExpanded(true)
        } else {
            syncPointer()
        }
    }

    @discardableResult func acceptDrop(_ target: ShelfTarget, urls: [URL]) -> Bool {
        guard canAcceptFiles, shelf.add(urls) else { return false }
        showSection(.shelf)
        if target == .airDrop {
            // Present after AppKit has concluded the drop. Share only the new batch.
            let dropped = Set(urls.map(\.standardizedFileURL))
            let batch = shelf.files.filter(dropped.contains)
            Task { @MainActor [weak self] in _ = self?.shelf.share(batch) }
        }
        return true
    }

    private func syncPointer() {
        guard !hiddenForFullscreen else { return }
        pointerMoved(panel.mouseLocationOutsideOfEventStream)
        hoverChanged(panel.frame.contains(NSEvent.mouseLocation))
    }

    func pointerMoved(_ point: CGPoint) {
        // AppKit window coordinates start at the bottom. Hover over the cover
        // or text to expand. Leave the seek and transport targets stationary.
        let width = panel.frame.width
        let protectedArea = settings.values.form == .island
            ? point.x >= width - 112 || (point.y <= 15 && point.x >= 50)
            : point.x >= width / 2 || point.y <= 12
        let controls = media.playback?.playing == true && !state.expanded && protectedArea
        guard controls != overControls else { return }
        overControls = controls
        if inside { hoverChanged(true) }
    }

    func scrubbingChanged(_ active: Bool) {
        scrubbing = active
        pending?.cancel()
        if !active { syncPointer() }
    }

    func togglePin() {
        state.pinned.toggle()
        pending?.cancel()
        setExpanded(state.pinned || inside || state.target != nil || shelf.busy || panel.editing)
    }

    func activateCompact() {
        guard !state.expanded, !hiddenForFullscreen, !scrubbing else { return }
        if settings.values.trigger == .click {
            pending?.cancel()
            setExpanded(true)
        } else {
            togglePin()
        }
    }

    private func handleGesture(_ event: NSEvent) -> Bool {
        let prefs = settings.values
        guard prefs.trigger == .trackpad, mayTransition,
              !state.expanded || event.locationInWindow.y >= panel.frame.height - state.headerHeight
        else { return false }
        let expand: Bool?
        if event.type == .swipe {
            guard abs(event.deltaY) > abs(event.deltaX) else { return false }
            expand = (event.deltaY < 0) != prefs.reverseSwipe
        } else {
            guard event.hasPreciseScrollingDeltas else { return false }
            expand = gesture.read(x: event.scrollingDeltaX, y: event.scrollingDeltaY,
                                  inverted: event.isDirectionInvertedFromDevice,
                                  phase: event.phase, momentum: event.momentumPhase,
                                  timestamp: event.timestamp, preferences: prefs)
        }
        if let expand { trackpadChanged(expand) }
        return true
    }

    func trackpadChanged(_ expand: Bool) {
        guard settings.values.trigger == .trackpad, mayTransition else { return }
        pending?.cancel()
        setExpanded(expand)
    }

    private var mayTransition: Bool {
        !hiddenForFullscreen && !state.pinned && !scrubbing && !shelf.busy && !panel.editing && state.target == nil
    }

    func hoverChanged(_ entered: Bool) {
        inside = entered
        pending?.cancel()
        if state.updateNotice != nil {
            scheduleDismissal()
            return
        }
        if !entered { presentUpdateIfReady() }
        guard mayTransition, state.expanded != entered else { return }
        let prefs = settings.values
        if entered && (overControls || prefs.trigger != .hover) { return }
        let delay = entered ? prefs.hoverDelay : prefs.closeDelay
        if delay == 0 {
            setExpanded(entered)
            return
        }
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(delay))
        pending = Task { [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) }
            catch { return }
            guard !Task.isCancelled, let self, self.mayTransition, self.inside == entered else { return }
            self.setExpanded(entered)
        }
    }

    // Never steal an editor, a drag, or a playback control from the pointer.
    // A queued notice gets its full reading time once the island is available.
    private func presentUpdateIfReady() {
        guard let release = queuedUpdate, layout != nil, mayTransition, !inside,
              !state.expanded, expansion.value == 0, state.updateNotice == nil else { return }
        queuedUpdate = nil
        pending?.cancel()
        state.updateNotice = release
        showingUpdate = true
        animate()
        scheduleDismissal()
    }

    private func scheduleDismissal() {
        guard showingUpdate, !inside else {
            cancelDismissal()
            return
        }
        // Pointer resyncs from playback and settings must not renew the timer.
        guard noticeTimeout == nil else { return }
        noticeTimeout = Task { [weak self, noticeDuration] in
            do { try await Task.sleep(for: noticeDuration) } catch { return }
            guard !Task.isCancelled else { return }
            self?.dismissUpdate()
        }
    }

    private func cancelDismissal() {
        noticeTimeout?.cancel()
        noticeTimeout = nil
    }

    private func deferUpdate() {
        guard let release = state.updateNotice else { return }
        if showingUpdate { queuedUpdate = release }
        cancelDismissal()
        showingUpdate = false
        state.updateNotice = nil
        notice = Motion()
    }

    func dismissUpdate() {
        guard showingUpdate else { return }
        cancelDismissal()
        showingUpdate = false
        animate()
    }

    func reviewUpdate() {
        guard showingUpdate else { return }
        dismissUpdate()
        settings.selectedPage = .updates
        openSettings()
    }

    private func setExpanded(_ expanded: Bool) {
        guard state.expanded != expanded else { return }
        if expanded { deferUpdate() }
        if expanded { loadNotebookIfNeeded() } else { panel.finishTyping() }
        state.expanded = expanded
        animate()
    }

    // Opening the panel and starting a track can interrupt one another.
    // Sample both axes on the same clock and preserve their individual speeds.
    private struct Motion: Equatable {
        var value = 0.0
        var velocity = 0.0

        func sample(_ spring: Spring, to target: Double, at t: Double) -> Motion {
            let delta = target - value
            if delta == 0 && velocity == 0 { return self }
            let position = value + spring.value(target: delta, initialVelocity: velocity, time: t)
            let speed = spring.velocity(target: delta, initialVelocity: velocity, time: t)
            // Layout clamps negative motion. Stop there instead of bouncing
            // back into view. Ignore the subpixel tail at the other end.
            if (target == 0 && position <= 0 && speed <= 0) ||
                (abs(target - position) < 0.0008 && abs(speed) < 0.012) {
                return Motion(value: target)
            }
            return Motion(value: position, velocity: speed)
        }
    }

    private var playerTarget: Double { media.playback?.playing == true ? 1 : 0 }

    // CADisplayLink owns its target. The tick closure holds the island weakly.
    private final class FrameTarget: NSObject {
        let tick: (CADisplayLink) -> Void
        init(_ tick: @escaping (CADisplayLink) -> Void) { self.tick = tick }
        @objc func advance(_ link: CADisplayLink) { tick(link) }
    }

    private func animate() {
        displayLink?.invalidate()
        let target = state.expanded ? 1.0 : 0.0
        guard let display, !hiddenForFullscreen, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            finish()
            return
        }

        let spring = Spring(duration: settings.values.duration, bounce: settings.values.bounce)
        let settlingDuration = spring.settlingDuration
        let start = CACurrentMediaTime()
        let origin = expansion
        let playerOrigin = activity
        let playerDestination = playerTarget
        let noticeOrigin = notice
        let noticeDestination = showingUpdate ? 1.0 : 0.0
        // Submit the first small step immediately. Subsequent frames use
        // the display's predicted presentation time, even on faster screens.
        let firstStep = 1 / Double(max(60, display.maximumFramesPerSecond))
        let advance = { [weak self] (t: Double) in
            guard let self else { return }
            if t >= settlingDuration {
                self.finish()
                return
            }
            self.expansion = origin.sample(spring, to: target, at: t)
            self.notice = noticeOrigin.sample(spring, to: noticeDestination, at: t)
            if self.settings.values.form == .island, playerDestination == self.playerTarget {
                self.activity = playerOrigin.sample(spring, to: playerDestination, at: t)
            }
            if self.expansion == Motion(value: target) && self.notice == Motion(value: noticeDestination)
                && self.activity == Motion(value: self.playerTarget) {
                self.finish()
            } else {
                self.render()
            }
        }
        let frameTarget = FrameTarget { [weak self] link in
            guard self?.displayLink === link else { link.invalidate(); return }
            let t = link.targetTimestamp - start
            if t > firstStep { advance(t) }
        }
        let link = display.displayLink(target: frameTarget, selector: #selector(FrameTarget.advance(_:)))
        displayLink = link
        link.add(to: .main, forMode: .common)
        advance(firstStep)
    }

    private func finish() {
        displayLink?.invalidate()
        displayLink = nil
        expansion = Motion(value: state.expanded ? 1 : 0)
        activity = Motion(value: playerTarget)
        notice = Motion(value: showingUpdate ? 1 : 0)
        if !showingUpdate { state.updateNotice = nil }
        render()
        presentUpdateIfReady()
    }

    private func render() {
        guard let layout else { return }
        let prefs = settings.values
        let hasTrack = media.playback != nil
        let floating = prefs.form == .island
        if panel.hasShadow != floating { panel.hasShadow = floating }
        let wrapped = layout.wrapsCutout(prefs)
        if state.hasCutout != wrapped { state.hasCutout = wrapped }
        let visibility = floating ? min(1, max(0, (activity.value - 0.66) / 0.34)) : 1
        if state.playerOpacity != visibility { state.playerOpacity = visibility }
        let opacity = min(1, max(0, (notice.value - 0.55) / 0.45))
        if state.noticeOpacity != opacity { state.noticeOpacity = opacity }
        let height = layout.frame(prefs, progress: 0, playerProgress: activity.value).height
        if state.barHeight != height { state.barHeight = height }
        let expandedWidth = layout.frame(prefs, progress: 1, playerProgress: activity.value).width
        if state.expandedWidth != expandedWidth { state.expandedWidth = expandedWidth }
        let section = state.visibleSection
        media.showWaveform(state.updateNotice == nil && prefs.showWaveform && prefs.isEnabled(.player) &&
            !hiddenForFullscreen && (!state.expanded || section == .player) &&
            !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        panel.inputHeight = state.expanded && section.acceptsText
            ? IslandLayout.contentHeight(for: section, hasTrack: hasTrack) : 0
        let frame = layout.frame(prefs, progress: expansion.value, hasTrack: hasTrack,
                                 section: section, playerProgress: activity.value, noticeProgress: notice.value)
        if panel.frame != frame { panel.setFrame(frame, display: !isAnimating) }
    }
}
