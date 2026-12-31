<p align="center">
  <img src="Docs/Cove.png" width="92" alt="Cove app icon">
</p>

<h1 align="center">Cove</h1>

<p align="center">Control music, drop files and keep quick notes at the top of your Mac’s display.</p>

<p align="center">
  <a href="https://github.com/balakid22/Cove/releases/download/v2.0.2/Cove.dmg"><strong>Download Cove 2.0.2 for Apple silicon</strong></a> ·
  <a href="https://github.com/balakid22/Cove/releases/tag/v2.0.2">Release notes &amp; checksums</a> ·
  <a href="GUIDE.md">User guide</a> ·
  <a href="DEVELOPMENT.md">Build from source</a>
</p>

<p align="center">
  <img src="Docs/v2/Playing.png" width="322" alt="Cove 2.0 compact music controls and live waveform"><br><br>
  <img src="Docs/v2/Player.png" width="460" alt="Cove 2.0 expanded player with a seek bar, playback controls and six tabs">
</p>

**Apple silicon · macOS 14 or later.** The optional live waveform requires macOS 14.2 or later. The app is written in Rust and uses native macOS frameworks. You only need Rust to build it yourself.

> [!IMPORTANT]
> **Cove is signed locally** and has no Apple notarization. macOS may block it. Before deciding whether to open it, check the download and read [Apple’s security guidance](https://support.apple.com/en-us/102445). Keep macOS security protections enabled.
>
> **Cove won’t open?** Follow the illustrated guide in [English](TROUBLESHOOTING.md) or [Filipino](Docs/Troubleshooting/Filipino.md).

## Install

**Already using Cove?** [Check your upgrade steps first](#upgrading). The older Swift app has the same filename.

1. Download [Cove.dmg](https://github.com/balakid22/Cove/releases/download/v2.0.2/Cove.dmg). [Verify the disk image](TROUBLESHOOTING.md#check-your-mac-and-installer) before opening it.
2. Drag **Cove.app** to **Applications**. Keep its name for updates. Eject the disk image, then open the app from Applications.
3. Click **Cove** in the menu bar. In **Settings → Appearance**, choose **Notch** or **Dynamic Island**.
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

## Upgrading

- **2.0.0** — Choose **Check for Updates…** and install 2.0.1. After it restarts, check again and install 2.0.2. The intermediate release lets your existing updater recognize the new name. Settings and notes stay in place.
- **2.0.1** — Check once more to install **Cove.app**. If an older **Cove.app** is in Applications, quit it and move it to a backup folder first. Cove will never replace that separate copy during the move.
- **0.12.4** — Save temporary items, disable the old login item, quit the app and back it up outside Applications before installing 2.0.2 manually. The Swift app uses separate settings and notes.

Save temporary Shelf and clipboard items before each restart. Check **Launch at Login** after the move. [Switching and rollback](GUIDE.md#switching-versions) · [0.12.4 installer](https://github.com/balakid22/Cove/releases/tag/v0.12.4) · [Swift source](https://github.com/balakid22/Cove/tree/legacy/0.12)

## Privacy and updates

- Features request access individually. The live waveform uses the selected player’s audio levels. Cove saves no audio files. Artwork can be requested from Spotify.
- Local notes and checklists are unencrypted JSON files. Clipboard history is off at the start of a session. [Review the storage and permission details](GUIDE.md#privacy-and-permissions).
- Cove checks GitHub on launch by default. You can disable this in **Settings → Updates**. [Learn how signed updates work](GUIDE.md#check-for-updates).

## Build locally

Run `bash build.sh` on an Apple silicon Mac with Rust, Cargo and Xcode Command Line Tools. The script runs the tests and builds `target/Cove.app`. [Development guide](DEVELOPMENT.md) · [MIT license](LICENSE)

## Known limitations and feedback

The Spotify controls and waveform have been tested live. Live Apple Music playback, an actual AirDrop transfer, and a full Mac restart with the renamed app at login still need verification. [Report a problem](TROUBLESHOOTING.md#report-a-problem).
