# Building Cove

[Project overview](README.md) · [User guide](GUIDE.md) · [Architecture](#architecture) · [Verification](#verification)

## Build and try it

Use a Mac with Swift 6 and a macOS 15.4 or newer SDK. The deployment target is macOS 14. For tests that create AppKit windows, sign in to a graphical macOS session. There are no third-party packages. From the folder containing [Package.swift](Package.swift), run

```sh
swift test
make package
open dist/0.12.4/Cove.app
```

The [Makefile](Makefile) builds for the current Mac, adds [Info.plist](Resources/Info.plist) and the app icon, signs the app ad hoc and checks its signature. This local development build runs outside App Sandbox. Launch the bundled app for Automation testing. An ad hoc rebuild may require renewed consent. Use a stable signing identity before distribution. To work in Xcode, open Package.swift. Quit the previous instance from the wave menu before rebuilding the same app path.

Use **make app** for just the versioned app, **make run** to build and launch, or **make package** for the full disk image. The [packaging script](Tools/Package.sh) mounts the image read-only, confirms the application matches the build, checks the Applications shortcut, detaches it and writes a SHA-256 file. Use **make icon** to regenerate the native icon set from the [vector artwork](Tools/RenderIcon.swift).

- By default, hover over the top center for 250 ms. Move away to collapse it.
- Click the pin to keep the panel open. Click it again and move away to collapse it. Pinning lasts for the current session.
- Toggle **Dynamic Island** in the wave menu to try the floating layout. The launch argument `--use-dynamic-island` saves the same preference.
- Click the gear or choose **Settings…** from the wave menu on the right side of the menu bar. Changes save locally. The spring setting takes effect on the next transition.
- Use **Quit Cove** in the wave menu to stop it. Cove has no Dock icon. Use **Launch at Login** to control automatic startup.
- Large compact widths may cover menu items. Use Settings to shrink the panel. On displays with a cutout, safe clearance can increase the actual minimum size.

## Architecture

The app delegate owns the island controller and settings store. The island controller owns panel geometry, hover state and animation. SwiftUI renders the controls and observes state.

```text
CoveApp                       lifecycle, menu, Settings window
├── SettingsStore             observable preferences backed by UserDefaults
│   └── LoginItem             macOS registration and approval status
├── SettingsView              preferences, privacy and connections
├── MediaCenter               consent, player choice and polling
│   ├── DesktopPlayer         per-player Apple events and cover art
│   └── LiveWaveform          selected player's spectrum and display timing
│       └── AudioSampler      private Core Audio tap and real-time filters
└── IslandController          delay, pin, spring and screen changes
    ├── IslandLayout          pure frame calculation
    ├── IslandPanel           nonactivating AppKit window
    ├── Productivity          EventKit planner, local notebook and clipboard history
    ├── FileShelf             session references, temporary attachments and selection
    └── ShelfDropView         AppKit file drop destination
        └── IslandHost        SwiftUI host and pointer tracking
            └── IslandView    compact controls and expanded tabs
                ├── PlayerView
                ├── ShelfView
                ├── CalendarView
                ├── NotesView
                ├── RemindersView
                └── ClipboardView
```

## Window and settings walkthrough

The file links lead to the complete implementation. These excerpts show the key decisions in build order.

### 1. Start a menu bar agent

[Package.swift](Package.swift) defines the executable and test targets. [CoveApp.swift](Sources/Cove/App/CoveApp.swift) owns the AppKit event loop. Set `LSUIElement` to true in the bundle and use the accessory policy so the executable also works when launched by SwiftPM. Retain the delegate and status item for the lifetime of the app.

```swift
let app = NSApplication.shared
let delegate = CoveApp()
app.setActivationPolicy(.accessory)
app.delegate = delegate
withExtendedLifetime(delegate) { app.run() }
```

### 2. Create a transparent NSPanel and host SwiftUI

[IslandPanel.swift](Sources/Cove/Island/IslandPanel.swift) uses the following configuration. It disables automatic window animation and allows placement over the menu bar. The expanded Notes, Reminders and Clipboard tabs can take keyboard focus when clicked. Hovering alone does not focus the editor. A normal NSWindow handles Settings so it can take keyboard focus.

```swift
super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
           backing: .buffered, defer: false)
isOpaque = false
backgroundColor = .clear
hasShadow = false
hidesOnDeactivate = false
level = .statusBar
collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
```

The host sets `sizingOptions = []` to give the controller sole control of the window size. It disables automatic safe-area padding since the layout already reserves room for the cutout. When auto-hide is enabled, the controller switches the panel’s collection behavior and orders it out during full screen presentations.

### 3. Anchor to the display's top center

[IslandLayout.swift](Sources/Cove/Island/IslandLayout.swift) uses the built-in display when present and falls back to the first screen. It uses the full screen frame in global AppKit coordinates, including any offset relative to other monitors. The top edge has the highest Y coordinate. The delegate recalculates placement when screens change.

```swift
let floating = prefs.form == .island
let gap = floating ? topInset + prefs.topGap : 0
// After interpolating width and height, keep the anchor fixed.
return CGRect(x: screen.midX - width / 2, y: screen.maxY - gap - height,
              width: width, height: height)
```

The notch uses the gap between [Apple's auxiliary screen areas](https://developer.apple.com/documentation/appkit/nsscreen/auxiliarytopleftarea-uglc) to position controls on either side of the cutout. Dynamic Island places the whole panel below the cutout, so its controls and tabs each fit on a single row.

### 4. Track hover without global input access

[IslandHost](Sources/Cove/Island/IslandPanel.swift) installs a tracking area that follows the visible bounds and works while another app is active.

```swift
addTrackingArea(NSTrackingArea(rect: .zero,
    options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag],
    owner: self))
```

[IslandController.swift](Sources/Cove/Island/IslandController.swift) cancels pending transitions on pointer changes. [TrackpadGesture.swift](Sources/Cove/Island/TrackpadGesture.swift) accumulates precise scroll deltas, compensates for Natural Scrolling and ignores momentum. Only the panel receives events.

```swift
pending?.cancel()
guard mayTransition, state.expanded != entered else { return }
let prefs = settings.values
if entered && (overControls || prefs.trigger != .hover) { return }
let delay = entered ? prefs.hoverDelay : prefs.closeDelay
if delay == 0 { setExpanded(entered); return }
let deadline = ContinuousClock.now.advanced(by: .milliseconds(delay))
pending = Task { [weak self] in
    do { try await Task.sleep(until: deadline, clock: .continuous) }
    catch { return }
    guard !Task.isCancelled, let self, self.mayTransition, self.inside == entered else { return }
    self.setExpanded(entered)
}
```

### 5. Drive the actual window with a spring

The controller submits the first spring step as soon as the hover delay expires. A CADisplayLink on the panel’s screen samples SwiftUI’s Spring at the predicted presentation time. It carries position and velocity through changes of direction and stops when the panel settles. Reduce Motion jumps to the destination. Keeping the actual panel compact at rest avoids a large transparent window intercepting clicks below the menu bar.

```swift
let spring = Spring(duration: settings.values.duration, bounce: settings.values.bounce)
// t is the elapsed time since this transition began.
expansion = origin.sample(spring, to: target, at: t)
activity = playerOrigin.sample(spring, to: playerDestination, at: t)
let frame = layout.frame(settings.values, progress: expansion.value,
                         hasTrack: media.playback != nil, section: state.visibleSection,
                         playerProgress: activity.value)
panel.setFrame(frame, display: !isAnimating)
```

[IslandView.swift](Sources/Cove/Island/IslandView.swift) shares the panel outline with the AppKit blur mask and Settings preview. The toolbar and contents use the final expanded width during the transition. A stretchable mask keeps the glass corners intact as the panel resizes. During playback the notch needs 316 × 42 points plus the measured cutout width. Dynamic Island grows to at least 322 × 46 points and moves the seek strip clear of the rounded end. The seek strip and transport have dedicated pointer regions. Scrubbing keeps the current panel open.

### 6. Bind the Settings window

[Preferences.swift](Sources/Cove/Settings/Preferences.swift) stores Codable values in UserDefaults. [SettingsView.swift](Sources/Cove/Settings/SettingsView.swift) uses an observable store and a separate session state for pinning. The Settings window is created on demand and reused. The controller updates geometry after preference changes.

```swift
@Bindable var store: SettingsStore
// Inside the form
SettingSlider("Hover delay", $store.values.hoverDelay, 0...1200, 50, " ms")
SettingSlider("Bounce", $store.values.bounce, 0...0.4, 0.01, "%", scale: 100)
```

## Mini Player implementation

- [Playback.swift](Sources/Cove/Modules/Media/Playback.swift) contains the client contract, track identity, timestamp and duration conversion. Only playback positions advance between reads. Spotify's desktop interface [reports duration in milliseconds](https://community.spotify.com/forum/en/discussion/4537211/issue-with-applescript) while the position uses seconds.
- [MediaCenter.swift](Sources/Cove/Modules/Media/MediaCenter.swift) persists connected players and source preference. Running players are queried every two seconds while playing or four seconds when idle. A control action triggers a fresh read. Quitting a player stops its task. Cove keeps no track history.
- [AppleEvents.swift](Sources/Cove/Modules/Media/AppleEvents.swift) targets a running process with [Foundation Apple events](https://developer.apple.com/documentation/foundation/nsappleeventdescriptor/sendevent%28options%3Atimeout%3A%29). Only Connect asks for access. Background queries use the no-prompt option. [DesktopPlayer.swift](Sources/Cove/Modules/Media/DesktopPlayer.swift) uses the app-specific command suites and checks track identity before seeking. Music artwork comes from the local app. Spotify artwork comes from its cover URL via an ephemeral HTTPS session. The [download helper](Sources/Cove/App/BoundedDownload.swift) checks redirects and limits incoming Spotify artwork to 8 MiB. Cover art from either player must fit within 8192 × 8192 pixels before downsampling to 192 pixels on its longest side.
- [PlayerView.swift](Sources/Cove/Modules/Media/PlayerView.swift) and [PlayerControls.swift](Sources/Cove/Modules/Media/PlayerControls.swift) share one playback model across layouts. The progress timeline runs at up to 4 Hz.
- [PlayerAudioTap.swift](Sources/Cove/Modules/Media/PlayerAudioTap.swift) creates a private, unmuted [Core Audio process tap](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) for the selected player. The [filter bank](Sources/CoveMeter/CoveMeter.c) measures twelve bands per stereo channel and passes only their peaks to [LiveWaveform.swift](Sources/Cove/Modules/Media/LiveWaveform.swift) at about 30 Hz. Pausing, turning the setting off, hiding the player or switching sources tears down the previous tap. [Signal tests](Tests/CoveTests/WaveformTests.swift) cover frequency, level and silence.

## Permissions and distribution

[LoginItem.swift](Sources/Cove/Settings/LoginItem.swift) uses [SMAppService.mainApp](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp) to register the app for the signed-in user. Cove opens with its ordinary menu bar interface at login. There is no extra helper process, launch agent or startup script. A plain launch never changes the login item.

The island and Settings need no protected access. Connecting a player uses [NSAppleEventsUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsappleeventsusagedescription) and per-player Automation consent. The Makefile signs with Hardened Runtime and [com.apple.security.automation.apple-events](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.automation.apple-events). A sandboxed build would also need appropriate [scripting targets or a justified exception](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/AppSandboxTemporaryExceptionEntitlements.html) and outgoing network access for Spotify artwork.

The waveform uses `NSAudioCaptureUsageDescription` for System Audio Recording. This is independent of Automation. Playback controls work without audio capture.

The shelf works with files dropped or chosen by the user. It requests no Full Disk Access. A future sandboxed build should use [user-selected read access](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.files.user-selected.read-only) for selected files.

## Publishing updates

[GitHubUpdates.swift](Sources/Cove/Updates/GitHubUpdates.swift) reads the [public releases list](https://docs.github.com/en/rest/releases/releases#list-releases) on demand or once at launch if enabled. Both checks include prereleases by default. The newest numeric `vMAJOR.MINOR.PATCH` tag above the installed version wins. Only the expected Apple silicon DMG and a 64-byte detached signature enable direct installation. The URLSession delegate checks the response length and limits the total decoded bytes before passing each chunk to the updater. Cove checks the archive with [CryptoKit](https://developer.apple.com/documentation/cryptokit/curve25519/signing) and compares GitHub’s SHA-256 digest when present.

[UpdateCenter.swift](Sources/Cove/Updates/UpdateCenter.swift) uses `updates.checkOnLaunch` to store the user's choice. A missing key defaults to true starting in 0.12.1. An explicit false still disables launch checks after an upgrade. Only a successful launch check that finds a newer release triggers an island notice. [IslandController.swift](Sources/Cove/Island/IslandController.swift) waits until the compact island is visible and free of interaction before showing it. The View button opens Updates in Settings.

[UpdateInstaller.swift](Sources/Cove/Updates/UpdateInstaller.swift) mounts the verified image read-only and stages a copy on the installation volume. It validates the app signature, identifier, executable, version, increasing build number, minimum OS, architecture and embedded update key. It exchanges the bundles atomically and rolls back if the replacement fails to launch. No privileged helper is installed.

For the official Apple silicon release, increment both version fields in `Resources/Info.plist` and run these commands from the project root on the signing Mac.

```sh
make release
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
COVE_TEST_DMG="$PWD/dist/Cove-$version-arm64.dmg" swift test
```

Publish the matching Git tag and upload **all three** files to the GitHub release together. For 0.12.4 they are `Cove-0.12.4-arm64.dmg`, `Cove-0.12.4-arm64.dmg.sha256` and `Cove-0.12.4-arm64.dmg.sig`. Re-sign after any change to the disk image. This signature is independent of Developer ID and Apple notarization.

[SignUpdate.swift](Tools/SignUpdate.swift) is a developer tool. The official private key stays in the maintainer’s login Keychain. A missing or mismatched key stops signing. Anyone can still run `make package` for a local build. Forks should change the repository, bundle identifier and Keychain identifiers before creating a separate key with the signing tool’s `--setup` option. If the signing key is lost, existing clients need a manual install to trust a new key.

## Verification

[Restart checks](Sources/Cove/App/RestartCheck.swift) are opt-in. An explicit setup launch with `--prepare-restart-check` saves a private comparison file under `~/Library/Application Support/Cove` if Launch at Login is enabled. The first Cove launch after a different boot records login evidence, settings comparisons, EventKit access and local test results in `RestartCheck.txt`. It may log player connection and signal status for up to ten minutes. No audio, clipboard contents or track titles go into this report. Keep local diagnostic files out of public issues.

The beta has been tested on one Apple silicon Mac. Check the [known limitations](README.md#known-limitations-and-feedback) before reporting a playback issue.

[Customization tests](Tests/CoveTests/CustomizationTests.swift) cover preference migration, malformed tab orders, scope of reset actions, native scroll event routing, gesture direction, trigger changes, disabled modules and simulated full screen transitions. The test suite renders offscreen windows with sample content.

[Tests](Tests/CoveTests) exercise screen offsets, simulated cutout clearance, preference persistence, hover cancellation, pinning, real AppKit window frames and the Settings content size. A graphical macOS login is required for the AppKit test. To refresh the offscreen previews, run

```sh
COVE_PREVIEWS="$PWD/Docs" swift test
```

[Productivity tests](Tests/CoveTests/ProductivityTests.swift) use a simulated EventKit source, private pasteboards and disposable local storage. They cover day boundaries, countdowns, permissions, reminder writes, editor autosave, image recognition, search and clipboard privacy. No test asks for access to personal calendars or modifies Apple Reminders. Live authorization, reminder notifications and background reads of the general pasteboard depend on your Mac’s permissions.

[Shelf tests](Tests/CoveTests/ShelfTests.swift) use disposable files, private pasteboards and AppKit destination callbacks. They check Quick Look thumbnail generation, selection, copy-out payloads, hit testing, multi-file drops, AirDrop batch selection, cancellation, file-promise routing and temporary ownership. A test service replaces the recipient chooser. Full cross-app drags, delivery of promised files from another app and receipt on another AirDrop device need a live interactive session.

[Playback tests](Tests/CoveTests/PlaybackTests.swift) exercise source selection, denial, stale track protection, scrub limits, both panel sizes and compact hover behavior. [Apple event tests](Tests/CoveTests/AppleEventTests.swift) send native Apple events to a local test receiver for both players. Tests do not prompt for Automation, change the user's playback or contact Spotify.

Live checks require per-player consent. For each app, start a track, check artwork, pause and resume, seek in both sizes and skip in both directions. Verify that switching players in Automatic mode follows the active player and quitting both returns to the launcher. Test physical pointer routing, menu-bar overlap, multiple displays and fullscreen Spaces on the target Mac.
