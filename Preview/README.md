# Cove 2.0 Preview

Cove 2.0 is an opt-in Rust preview for Apple silicon Macs running macOS 14 or later. The live waveform needs macOS 14.2 or later. The app uses AppKit, Core Audio, EventKit and Service Management. No Rust installation is needed to use the app.

[Download the disk image](https://github.com/balakid22/Cove/releases/download/v2.0.0/Cove-Preview-2.0.0-arm64.dmg) · [Release and checksums](https://github.com/balakid22/Cove/releases/tag/v2.0.0) · [Cove 0.12.4](https://github.com/balakid22/Cove/releases/tag/v0.12.4)

## Install and switch

1. Download the disk image from the release above. The app is locally signed and has no Apple notarization. macOS may show a warning. Check the file against the release checksum and see the [opening guide](../TROUBLESHOOTING.md) before deciding whether to open it. Use the Preview file and app names throughout.
2. Open the disk image and drag **Cove 2.0 Preview.app** to Applications. Keep its name. Keep your existing **Cove.app** for an easy return.
3. Save anything you need from the original Shelf and clipboard history before quitting 0.12.4. Turn off its Launch at Login setting if you plan to use the Preview daily.
4. Open the Preview in Applications. Find **2.0** in the menu bar. For side-by-side testing the panel starts below the original. For daily use, open **Settings → Appearance** and turn off **Show below the original Cove**. Choose Notch or Dynamic Island.
5. Connect the players you use under **Mini Player**. Enable the live waveform if desired. Grant Automation and System Audio Recording only for the features you choose. Enable Calendar, Reminders and Launch at Login separately. Each version has its own permissions.
6. To switch back, save any temporary files, disable the Preview login item and quit the Preview. Reopen the original Cove and restore its login setting. Notes and local checklist edits stay with the version where you made them.

## Features and local data

- Hover, click or use a trackpad gesture. Tune the size, glass, colors, timing, module order and fullscreen behavior.
- The mini player supports Spotify and Apple Music, compact controls, seeking, artwork and an optional live waveform. The waveform analyzes the selected player's output. No audio files are saved.
- Drag files into the Shelf, double-click to preview, drag out to copy or open the AirDrop chooser. The Shelf and clipboard history are temporary. Clipboard capture starts only when enabled for the session. Avoid capturing sensitive data.
- Calendar and Apple Reminders use the accounts configured in macOS. Changes to Apple Reminders apply to the account. Notes and local checklist entries are stored as unencrypted JSON under `~/Library/Application Support/Cove 2.0 Preview/`. The original profile stays separate. There is no automatic migration or synchronization.
- The Preview can check GitHub on launch and verify signed Preview updates. Its bundle ID is `local.cove.preview2`. Preview and 0.12.x installers use separate names and update channels. The signed update mechanism is separate from Apple notarization.

## Test coverage and limits

This is a prerelease. Spotify playback, the waveform, the AirDrop chooser, drag and drop, local storage, calendar and reminder access, and login item registration have been exercised on a development Mac. Full live Apple Music playback, an actual AirDrop transfer, a reboot with Preview enabled, long-term stability and a complete Preview-to-Preview upgrade still need verification. Performance varies with the Mac and workload.

## Build from source

On an Apple silicon Mac, install Xcode Command Line Tools and a current Rust toolchain with Cargo. From this directory run `bash build.sh`. The script runs the release tests and builds a locally signed app in `target/Cove 2.0 Preview.app`. The default build leaves diagnostic commands disabled. Build output and local user data stay out of Git.

The project uses the [MIT license](../LICENSE).
