# Using Cove

**Trouble opening Cove?** Follow the illustrated setup and troubleshooting guide in [English](TROUBLESHOOTING.md) or [Filipino](Docs/Troubleshooting/Filipino.md).

[Download and install](README.md#install) · [Mini Player](#mini-player) · [File Shelf](#file-shelf-and-airdrop) · [Productivity](#calendar-and-productivity) · [Customization](#customize-cove)

## Check for updates

On 0.10.0 or older, [install the new beta](README.md#install) manually once. Starting in 0.11.0, use **wave menu → Settings → Updates → Check for Updates**. You can check without a GitHub account. Turn off **Include public betas** if you want stable releases only.

Starting in 0.12.1, Cove checks GitHub once each time it starts, including at login, unless you’ve turned off **Check for updates when Cove opens** in [Settings → Updates](Docs/Updates.png). Cove keeps your saved choice across updates. Both manual and automatic checks follow your beta preference.

If you’re on 0.12.0 and haven’t enabled automatic checks, use **Check for Updates** with **Include public betas** on to find the latest beta.

When the launch check finds a newer version, the Dynamic Island or classic notch shows a notice for eight seconds. Hover to keep it visible. Click **View** to open Updates or **×** to dismiss it. You can return to Updates later. Cove waits for your confirmation before downloading anything.

When an update is available, review the release notes and choose **Update and Restart**. Save temporary shelf files to Finder and remove them from Cove before confirming. Restarting clears the shelf and clipboard history. Saved notes, checklist items and preferences stay on the Mac.

Cove checks the update signature before opening the disk image. If the signature is missing or invalid, Cove leaves your installed app alone. For direct installation, keep **Cove.app** in a writable Applications folder. macOS may ask for permissions again after an update.

## Launch at Login

Click the **wave in the menu bar → Settings… → Behavior → Launch at Login**. Turn the switch on to open Cove in the menu bar each time you sign in to this Mac. The Settings window stays closed. You can quit Cove during the day and it will start again at your next login. Turning the switch off leaves the current session running.

If macOS needs approval, click **Open Login Items…** and allow Cove. The switch reflects the current macOS status when you return to Settings. **Remove Request** cancels a pending registration. **Reset Behavior** leaves this system setting alone.

[Preview the switch](Docs/LoginEnabled.png) · [Preview the approval controls](Docs/LoginApproval.png)

## Customize Cove

Click the gear in the expanded island or choose **Settings…** from the menu bar wave. Changes save locally. Your size, corner, timing and accent choices persist across launches.

| [Behavior](Docs/Settings.png) | [Appearance](Docs/Appearance.png) |
| --- | --- |
| <img src="Docs/Settings.png" width="500" alt="Behavior settings and the interactive spring preview"> | <img src="Docs/Appearance.png" width="500" alt="Glass tint, a custom accent and compact size controls"> |

### Behavior

| Open with | Interaction |
| --- | --- |
| Hover | Rest the pointer on Cove or the song title. The default wait is 250 ms. Click the black shape or artwork to pin. |
| Click | Click the black shape, cover or song title to expand. Use the pin to keep Cove open. Playback, seeking and the gear keep their own actions. |
| [Trackpad](Docs/Trackpad.png) | With the pointer over the compact island, swipe two fingers down to expand. Swipe up over the header to close. Adjust the distance or reverse the direction. The body is reserved for scrolling the current tab. |

In every mode, moving away closes an unpinned island after the selected delay. Editing, seeking, sharing and file drags keep it open. Click the pin to release it. Dragging files onto Cove opens Shelf directly when enabled.

Adjust spring **Duration** and **Bounce**, then click **Expand preview** to try the motion without changing the real panel. Reduce Motion skips the spring. **Reset Behavior** restores the trigger, delays, swipe options, spring and full screen preference.

**Auto-hide in full screen** is off by default. When enabled, it temporarily hides even a pinned island and restores it when the active app leaves full screen. Cove observes [AppKit’s active presentation options](https://developer.apple.com/documentation/appkit/nsapplication/currentsystempresentationoptions) and checks the full screen flag. This follows the active app across displays. Borderless windows that do not advertise full screen can remain visible alongside Cove. The triggers and auto-hide need no new permissions.

### Appearance

Starting in 0.10.0, select **Dynamic Island** in the wave menu or choose [**Settings → Appearance → Shape**](Docs/IslandAppearance.png). Switch shapes at any time without closing Cove or clearing the shelf.

- **Notch** attaches to the top edge. Adjust the lower corner radius to taste.
- **Dynamic Island** floats at the top center. Set **Top gap** from 3 to 40 points, measured below the camera cutout on displays that have one. The black pill grows into a [mini player](Docs/IslandPlaying.png) during playback. Hover over the title to open the full panel in Hover mode. Pause and move away to return to the pill.

Choose **Black** or **Glass** and adjust the dark tint over the blur. [IslandSurface.swift](Sources/Cove/Island/IslandSurface.swift) uses an AppKit visual effect behind the actual window. The settings preview illustrates glass against a sample background. Reduce Transparency uses solid black. Both shapes share the same compact width and height. The cutout and active player can raise the minimum size.

Choose Mint, Sky, Lilac or Peach, or use the macOS color well to pick a custom sRGB color. The exact hex value is saved. Cove lightens very dark colors on the island to keep controls readable. **Reset Appearance** leaves the behavior, tabs and connections intact.

### Modules

![Tab preview, reorder controls and module switches](Docs/Modules.png)

Drag rows or click their arrows to reorder the tabs. The first enabled tab opens at launch and when the selected tab is disabled. At least one stays enabled. **Reset Order** preserves all switches.

- Turning Player off stops polling and artwork updates. Enabling it restores existing connections to running players.
- Turning Shelf off disables incoming drops and hides the tab. Existing files stay on the shelf for this session.
- Calendar and Reminders stop refreshing when disabled. Saved permissions and local notes and checklist items are preserved.
- Turning Clipboard off pauses capture without erasing history. After enabling it, click **Resume** to start collecting again.

## Calendar and productivity

| Today and next event | Clipboard search |
| --- | --- |
| <img src="Docs/Calendar.png" width="460" alt="Calendar with a live countdown and today's events"> | <img src="Docs/Clipboard.png" width="460" alt="Text and image clipboard history with a search field"> |

The screenshots use fictional events, reminders, notes and copied items from the test suite.

### Calendar

Click **Calendar → Connect Calendar** and approve the macOS request. [EventKit](https://developer.apple.com/documentation/eventkit/accessing-the-event-store) requires full calendar access to read events. Cove only reads this data. The tab lists today’s events, including all-day and overnight items, marks ongoing meetings and counts down to the next timed start through the next seven calendar days. Cancelled and declined events are excluded. Scroll for later items.

Cove refreshes when you open the tab, when the event store changes, at a local day or time zone change and after wake. The round arrow requests an immediate refresh. [Calendar connection preview](Docs/ConnectCalendar.png)

### Quick notes and checklists

- **Notes** opens one multiline scratchpad. Click in the editor to type. **Copy** puts the full text on the clipboard. **Done** saves and releases keyboard focus. Escape ends editing.
- **Reminders → On My Mac** is a local checklist. Enter a title and press Return or click **+**. Click to check or reopen an item. Use **×** to remove a local item. This checklist does not schedule alerts.
- **Reminders → Apple Reminders** has its own permission. It lists incomplete items, with read-only items marked by a lock. New reminders go to the default Apple list. Click the bell before adding an item to select a future date and time and request an alert through Apple Reminders. Alert delivery depends on your Reminders notification settings. Clicking an open circle here completes the item in Apple Reminders.

Quick notes and the local checklist autosave in a user-only, unencrypted JSON file at `~/Library/Application Support/Cove/Notebook.json`. Calendar events and Apple reminders stay in their original stores. Cove retains snapshots in memory while connected.

[Quick notes](Docs/QuickNotes.png) · [Local checklist](Docs/LocalChecklist.png) · [Apple Reminders](Docs/Reminders.png)

### Clipboard history

Choose **Clipboard → Start for this session**. Cove begins with the next copy. It ignores content already on the clipboard when starting or resuming. Where macOS prompts, allow pasteboard access. If background reading is unavailable, adjust Cove’s pasteboard access in System Settings and click **Resume**.

- Search by copied text, image dimensions or words recognized in images by Apple Vision on this Mac. Use **Text** and **Images** to filter. Recognition is best effort and may take a moment.
- Click a row to copy it back, then paste with Command-V in the destination app. **×** removes an entry. **Clear All** clears history and keeps recording enabled if it was active. Neither action clears the system clipboard.
- **Pause** preserves history and stops collecting new items. **Settings → Productivity → Stop and Clear** turns off capture and clears the list. History is off at each launch and stays in memory only.
- Cove checks for changes every 650 ms while enabled. Several rapid copies can coalesce. History holds up to 40 items and 32 MiB of payload data. Individual limits are 256 KiB of text and 24 MiB per image. File references belong on the Shelf. Marked concealed, transient and autogenerated items are skipped. Sensitive copies can be unmarked, so pause before copying passwords or other secrets.

[Clipboard opt-in](Docs/ClipboardIntro.png) · [Productivity settings](Docs/ProductivitySettings.png)

### Permissions and implementation

**Settings → Productivity** lets you disconnect either Apple service separately. To revoke system permission, also use **System Settings → Privacy & Security → Calendars** or **Reminders**. Local notes and checklists work without either permission.

- [EventKitSource.swift](Sources/Cove/Modules/Productivity/EventKitSource.swift) isolates EventKit reads and writes. The app includes the [Calendars entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.personal-information.calendars), `NSCalendarsFullAccessUsageDescription` and `NSRemindersFullAccessUsageDescription`. Timed reminders use [Gregorian due components](https://developer.apple.com/documentation/eventkit/ekreminder/duedatecomponents).
- [Agenda.swift](Sources/Cove/Modules/Productivity/Agenda.swift) uses calendar-day boundaries, including daylight saving transitions. [Planner.swift](Sources/Cove/Modules/Productivity/Planner.swift) keeps separate access states and discards stale results after disconnecting.
- [Notebook.swift](Sources/Cove/Modules/Productivity/Notebook.swift) saves atomically after a brief typing pause and on shutdown. A failed load leaves the original file intact.
- [ClipboardHistory.swift](Sources/Cove/Modules/Productivity/ClipboardHistory.swift) checks [pasteboard privacy behavior](https://developer.apple.com/documentation/updates/appkit), bounds retained payloads, deduplicates entries and performs image indexing locally. It does not inject keystrokes.

## File Shelf and AirDrop

| Drag to expand | File Shelf |
| --- | --- |
| <img src="Docs/DropTargets.png" width="460" alt="Shelf and AirDrop targets for a file drag"> | <img src="Docs/Shelf.png" width="460" alt="Four sample files on the shelf with one selected"> |

1. **Add files or folders.** Drag a selection from Finder over the island. The panel immediately expands, even while the compact player is visible. Drop on **Add to Shelf**. You can also open **Shelf**, then click the [empty area](Docs/ShelfEmpty.png) or **+** to browse.
2. **Preview.** Double-click a tile for a Quick Look window. Alternatively, select one item and click the eye. Scroll horizontally to see more files. Hover over a tile to see its path.
3. **Select.** Click to select an item. Command-click to add or remove individual items. Click the selection count to deselect all.
4. **Drag out.** Drag a tile to Finder or another application. Dragging a selected tile exports the selection together. Cove offers a copy and leaves the shelf intact.
5. **AirDrop.** Drop Finder items on the highlighted right-hand AirDrop target to open the macOS recipient chooser for that batch. The batch also stays on the shelf. To share later, select items and click **AirDrop**, or use **AirDrop All** with nothing selected. The recipient is always chosen in macOS. Cancelling keeps the files on the shelf.
6. **Remove.** Use the × on a tile or **Clear**. Cove also empties the shelf on normal quit. Switch back to **Player** at any time outside a drag or share.

### Storage and privacy

Ordinary files and folders remain at their original locations. Cove keeps file URLs in memory for this session, without copying file contents into a library. A moved or deleted file may become unavailable. Remove the stale tile and add the file again.

Some applications provide a file promise, creating an attachment only when it is dropped. Cove receives these into a private temporary directory. Add them to the shelf first, then preview, drag out or AirDrop. To keep an attachment, drag a copy to Finder before removing it or quitting. Clearing an attachment removes Cove's temporary copy. A forced quit may leave temporary data until the system clears it.

### How it works

- [ShelfDrag.swift](Sources/Cove/Modules/Shelf/ShelfDrag.swift) receives file URLs or file promises using AppKit and provides a native [drag source](https://developer.apple.com/documentation/appkit/nsdraggingsource/) for each tile. The panel stays expanded during outgoing drags. Leaving an incoming drag without dropping restores the previous tab.
- [FileShelf.swift](Sources/Cove/Modules/Shelf/FileShelf.swift) manages session references, duplicate paths, selection, drag and sharing state, and ownership of temporary attachments.
- [ShelfView.swift](Sources/Cove/Modules/Shelf/ShelfView.swift) shows drop targets, previews, selection and actions. [FileServices.swift](Sources/Cove/Modules/Shelf/FileServices.swift) loads [Quick Look thumbnails](https://developer.apple.com/documentation/quicklookthumbnailing/qlthumbnailgenerator), opens a larger preview, and checks the native [AirDrop service](https://developer.apple.com/documentation/appkit/nssharingservice/name/sendviaairdrop) before presenting it. Files without a thumbnail use a system icon.

## Mini Player

| Compact playback | Expanded playback |
| --- | --- |
| <img src="Docs/PlayerCompact.png" width="316" alt="Compact transport controls, cover, waveform and seek bar"> | <img src="Docs/PlayerExpanded.png" width="392" alt="Expanded player with artwork, timestamps and playback controls"> |

These are actual offscreen renders with a fictional test track and synthetic cover. They do not show a live music session.

## Connect and play

1. Open the island, click **Player** and choose **Apple Music** or **Spotify**. You can also open **Settings → Mini Player** from the menu bar wave.
2. **Connect** opens the chosen desktop app if needed. Approve Automation for Cove when macOS asks. Grant each player independently. If you previously declined, use **System Settings → Privacy & Security → Automation → Cove**, enable the player and use **Retry**.
3. Start a song in the desktop player. Allow up to four seconds for external playback changes to appear. In either mode, click the back, play/pause or next button. Click or drag the colored bar to seek. Dragging previews the time locally. The player receives a single seek on release.
4. Use the chosen trigger over the cover or title to expand. Compact playback buttons and the seek strip stay in place while you use them. Click the expanded wave to pin and the pin to release. Hovering the title in the expanded player shows album details when available.
5. **Settings → Mini Player → Follow** controls source selection. Automatic follows the most recently observed player to start, preferring playing over paused sessions. A specific player stays selected even when idle. Disconnect stops access from Cove. You can also revoke the macOS permission separately.

[Connection panel](Docs/Expanded.png) · [Player settings](Docs/PlayerSettings.png) · [Behavior settings](Docs/Settings.png)

The [idle notch](Docs/IdleBlack.png) stays plain black, even with Glass enabled or files on the shelf. Pausing returns it to its idle size. Expand and open [Player](Docs/ResumePlayer.png) to resume.

### Live waveform

Turn **Settings → Mini Player → Show waveform while playing** on or [off](Docs/WaveformOff.png). On macOS 14.2 or later, allow System Audio Recording when asked. The six compact bars combine adjacent pairs of the twelve expanded bands. Low notes appear on the left, high notes on the right. The bars react to the selected app’s local output and settle during silence. Disable Reduce Motion to see the animation.

If there are no bars, check **Privacy & Security → Screen & System Audio Recording** for Cove, then press **Retry** while the track plays. Protected tracks, remote playback and outputs without a local signal may provide no usable audio. Cove never substitutes a looping animation.

A track without artwork uses a note icon. Unknown durations and identified Spotify ads disable seeking. Some streams, remote sessions or restricted items may ignore desktop controls. Browser playback and other media apps are outside this version.
