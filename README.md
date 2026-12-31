<p align="center">
  <img src="Docs/Cove.png" width="92" alt="Cove app icon">
</p>

<h1 align="center">Cove 2.0</h1>

<p align="center">Control music, drop files and keep quick notes at the top of your Mac’s display.</p>

<p align="center">
  <a href="https://github.com/balakid22/Cove/releases/download/v2.0.0/Cove-Preview-2.0.0-arm64.dmg"><strong>Download Cove 2.0 for Apple silicon</strong></a> ·
  <a href="https://github.com/balakid22/Cove/releases/tag/v2.0.0">Release notes &amp; checksums</a> ·
  <a href="GUIDE.md">User guide</a> ·
  <a href="DEVELOPMENT.md">Build from source</a>
</p>

<p align="center">
  <img src="Docs/v2/Playing.png" width="322" alt="Cove 2.0 compact music controls and live waveform"><br><br>
  <img src="Docs/v2/Player.png" width="460" alt="Cove 2.0 expanded player with a seek bar, playback controls and six tabs">
</p>

**Apple silicon · macOS 14 or later.** The optional live waveform requires macOS 14.2 or later. The app is written in Rust and uses native macOS frameworks. You only need Rust to build it yourself.

> [!IMPORTANT]
> **Cove 2.0 Preview** is the name of the app in this release. It is signed locally and has no Apple notarization. macOS may block it. Before deciding whether to open it, check the download and read [Apple’s security guidance](https://support.apple.com/en-us/102445). Keep macOS security protections enabled.
>
> **Cove won’t open?** Follow the illustrated guide in [English](TROUBLESHOOTING.md) or [Filipino](Docs/Troubleshooting/Filipino.md).

## Install

1. Download [Cove-Preview-2.0.0-arm64.dmg](https://github.com/balakid22/Cove/releases/download/v2.0.0/Cove-Preview-2.0.0-arm64.dmg). [Verify the disk image](TROUBLESHOOTING.md#check-your-mac-and-installer) before opening it.
2. Drag **Cove 2.0 Preview.app** to **Applications**. Keep its name for updates. Eject the disk image, then open the app from Applications.
3. Click the **2.0** wave in the menu bar. Go to **Settings → Appearance** and turn off **Show below the original Cove** to put the panel at the top edge. Choose **Notch** or **Dynamic Island**.
4. In **Mini Player**, connect the desktop players you use. For automatic startup, turn on **Behavior → Launch at Login**.

## What you can do

| Tab | Try this |
| --- | --- |
| [Player](GUIDE.md#mini-player) | Play, pause, skip and seek in Apple Music or Spotify. Turn on a live waveform that follows the selected player. |
| [Shelf](GUIDE.md#file-shelf-and-airdrop) | Drag files to the island, preview them, drag them back out or choose AirDrop. |
| [Calendar](GUIDE.md#calendar-and-productivity) | See today's events and the countdown to the next one. |
| [Notes](GUIDE.md#quick-notes-and-checklists) | Write a quick note and copy it when you need it. |
| [Reminders](GUIDE.md#quick-notes-and-checklists) | Keep a local checklist or connect Apple Reminders. |
| [Clipboard](GUIDE.md#clipboard-history) | Opt in for the session to search recently copied text and images. |

[Customize Cove](GUIDE.md#customize-cove) with hover, click or trackpad gestures, glass or solid black, custom colors, spring timing, tab order and fullscreen behavior. When playback pauses, the compact panel goes black.

## Switching from 0.12.4

Install 2.0 manually once. The two versions have separate update channels, permissions, settings and notebooks. Your old notes stay with the old app. Save any temporary Shelf items or clipboard entries before quitting. Enable **Launch at Login** in only one version.

Keep **Cove.app** if you want to switch back. See [switching and rollback](GUIDE.md#switching-versions), the [0.12.4 installer](https://github.com/balakid22/Cove/releases/tag/v0.12.4) and the [legacy Swift source and guides](https://github.com/balakid22/Cove/tree/legacy/0.12).

## Privacy and updates

- Features request access individually. The live waveform uses the selected player’s audio levels. Cove saves no audio files. Artwork can be requested from Spotify.
- Local notes and checklists are unencrypted JSON files. Clipboard history is off at the start of a session. [Review the storage and permission details](GUIDE.md#privacy-and-permissions).
- Cove checks GitHub on launch by default. You can disable this in **Settings → Updates**. [Learn how signed updates work](GUIDE.md#check-for-updates).

## Build locally

Run `bash build.sh` on an Apple silicon Mac with Rust, Cargo and Xcode Command Line Tools. The script runs the tests and builds `target/Cove 2.0 Preview.app`. [Development guide](DEVELOPMENT.md) · [MIT license](LICENSE)

## Known limitations and feedback

The Spotify controls and waveform have been tested live. Live Apple Music playback, an actual AirDrop transfer, a full restart with 2.0 at login and an end-to-end upgrade between 2.0 builds still need verification. [Report a problem](TROUBLESHOOTING.md#report-a-problem).
