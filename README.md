<p align="center">
  <img src="Docs/Cove.png" width="100" alt="Cove app icon">
</p>

<h1 align="center">Cove</h1>

<p align="center">A mini player, file shelf and scratchpad at the top of your Mac’s display.</p>

<p align="center">
  <a href="https://github.com/balakid22/Cove/releases/download/v0.12.4/Cove-0.12.4-arm64.dmg"><strong>Download the Apple silicon beta</strong></a> ·
  <a href="https://github.com/balakid22/Cove/releases/tag/v0.12.4">Release notes</a> ·
  <a href="TROUBLESHOOTING.md">Troubleshooting</a> ·
  <a href="GUIDE.md">User guide</a> ·
  <a href="DEVELOPMENT.md">Build from source</a>
</p>

<p align="center">
  <img src="Docs/IslandPlaying.png" width="322" alt="Dynamic Island with album artwork, live waveform and playback controls"><br><br>
  <img src="Docs/IslandExpanded.png" width="460" alt="Expanded Dynamic Island with artwork, seek bar and six tabs">
</p>

## Try Cove 2.0 Preview

[Download the Apple silicon Preview](https://github.com/balakid22/Cove/releases/download/v2.0.0/Cove-Preview-2.0.0-arm64.dmg) · [Installation, source and rollback](Preview/README.md) · [Preview release notes](https://github.com/balakid22/Cove/releases/tag/v2.0.0)

Cove 2.0 is an opt-in Rust preview for macOS 14 or later. You can try it alongside the original Cove. It has independent settings, permissions, notes and updates. To use it at the top edge, disable **Show below the original Cove** in Preview settings. Enable Launch at Login in only one app. This preview is locally signed and has no Apple notarization.

## Cove 0.12.4

**New in 0.12.4** · The compact player shows the full artwork and controls in both shapes again. Cove now calculates the panel layout once per animation frame, limits Spotify artwork as it downloads and checks temporary Shelf attachments before accepting them.

Cove checks GitHub at launch by default and keeps your saved preference. Click **View** in the Dynamic Island or classic notch to review an update, or change **Check for updates when Cove opens** in [**Settings → Updates**](Docs/Updates.png).

Choose **Dynamic Island** from the wave menu to turn the classic notch into a floating black pill. It grows into a mini player during playback. Hover over the song title to open the full panel, or choose a click or two-finger swipe in Settings.

Switch back to **Notch** at any time under [Settings → Appearance → Shape](Docs/IslandAppearance.png). In Dynamic Island mode, **Top gap** adjusts how far Cove floats below the screen edge or camera cutout.

## Install

**Cove 0.12.4 is a public beta for Apple silicon Macs running macOS 14 or later.** The optional live waveform requires macOS 14.2 or later.

**Cove won’t open?** Match the warning on your Mac to the screenshots in the [English guide](TROUBLESHOOTING.md) or [gabay sa Filipino](Docs/Troubleshooting/Filipino.md). If macOS reports damage or malware, [stop here](TROUBLESHOOTING.md#damage-or-malware-alert).

Save temporary shelf attachments to Finder before updating. Restarting Cove clears the shelf and clipboard history.

**On 0.11.0 through 0.12.3**, open **Settings → Updates**, turn on **Include public betas**, and click **Check for Updates**. Choose **Update and Restart**.

**For a new install or an upgrade from 0.10.0 or earlier**, quit any running copy of Cove and follow these steps.

1. Download [Cove-0.12.4-arm64.dmg](https://github.com/balakid22/Cove/releases/download/v0.12.4/Cove-0.12.4-arm64.dmg) and open the disk image.
2. Drag **Cove** into **Applications**, then eject the disk image.
3. Open Cove from Applications. Look for the wave in the menu bar. Choose **Settings → Behavior → Launch at Login** if you want Cove to start when you sign in.

> [!IMPORTANT]
> This build is signed ad hoc and has not been notarized by Apple. macOS may block it. Review [Apple’s security guidance](https://support.apple.com/en-us/102445) before deciding whether to run it. You can also [inspect and build the source](DEVELOPMENT.md). Keep macOS security protections enabled.

<details>
<summary>Check the downloaded disk image</summary>

Run these commands in Terminal if you saved both the disk image and its [SHA-256 checksum](https://github.com/balakid22/Cove/releases/download/v0.12.4/Cove-0.12.4-arm64.dmg.sha256) in Downloads.

```sh
cd ~/Downloads
shasum -a 256 -c Cove-0.12.4-arm64.dmg.sha256
```

The command should print `Cove-0.12.4-arm64.dmg: OK`. If it fails, do not open the file. This check compares the file with the published download. It does not verify the developer’s identity.

</details>

## What you can try

| File Shelf | Calendar |
| --- | --- |
| <img src="Docs/Shelf.png" width="440" alt="Files ready for preview, drag-out or AirDrop"> | <img src="Docs/Calendar.png" width="440" alt="Sample day schedule with an upcoming event countdown"> |

- **Player** controls Apple Music and Spotify. Seek, change tracks, or turn on a live waveform that follows the selected desktop player.
- **Shelf** opens when you drag a file over Cove. Preview it, drag it back out, or choose a recipient in the macOS AirDrop panel.
- **Calendar** shows today’s schedule and counts down to your next event.
- **Notes and Reminders** give you a local scratchpad, a checklist and an optional Apple Reminders connection.
- **Clipboard** lets you search recent text and images after you turn it on for the session.
- **Settings** lets you reorder or hide tabs, tune spring motion, switch between black and glass, choose an accent color, and hide Cove in full screen.

Screenshots use fictional sample content. See the [illustrated guide](GUIDE.md) for shortcuts, storage and permissions.

## Privacy and permissions

The basic island, file shelf, notes and local checklist work without connecting any accounts. Enable only the integrations you use.

| Feature | Access and storage |
| --- | --- |
| Music and Spotify | Automation is requested separately for each player. Spotify artwork loads from Spotify’s image servers. |
| Live waveform | System Audio Recording measures the selected player. Cove uses no microphone and saves no audio. |
| Calendar and Reminders | Separate full-access requests. Cove reads events and can create or complete reminders when you ask. |
| Clipboard | Off at launch. Captured items stay in memory until cleared or Cove quits. Image text recognition runs locally. |
| Notes and Shelf | Notes and checklist items autosave as unencrypted JSON in `~/Library/Application Support/Cove`. Shelf references clear on quit. Save any temporary attachments to Finder first. |
| Updates | By default, Cove checks GitHub once each time it starts, including at login. You can turn this off in Settings → Updates and check manually. Cove downloads a release only after confirmation and verifies the DMG using its embedded public key. |

macOS handles volume, mute and brightness. Cove does not need Accessibility access.

## Known limitations and feedback

- Apple Music may show **Retry** after signing in. Open **Settings → Mini Player** and click **Retry** after Music finishes starting.
- Protected or remote playback may provide no signal for the live waveform.
- The downloadable build targets Apple silicon. Intel Macs have not been tested.

[Report a bug](https://github.com/balakid22/Cove/issues/new) with your macOS version, Mac model, steps to reproduce and what happened. Remove personal calendar entries, notes, clipboard contents and local file paths from screenshots or logs.

## Build locally

With Swift 6 and a recent macOS SDK installed, run the following from a checkout.

```sh
swift test
make app
open dist/0.12.4/Cove.app
```

See [Development](DEVELOPMENT.md) for packaging and test details. Cove is available under the [MIT License](LICENSE).
