These are the archived 2.0.0 instructions. For the current version use the [latest guide](https://github.com/balakid22/Cove/blob/main/GUIDE.md). For the 2.0.1 update see [installation steps](https://github.com/balakid22/Cove/tree/v2.0.1#install).

# Using Cove 2.0

[Download and install](README.md#install) · [English troubleshooting](TROUBLESHOOTING.md) · [Filipino troubleshooting](Docs/Troubleshooting/Filipino.md) · [Older Swift guide](https://github.com/balakid22/Cove/blob/legacy/0.12/GUIDE.md)

Look for the wave marked **2.0** in the menu bar. The app appears as **Cove 2.0 Preview** in Finder and privacy prompts. An idle black panel is normal. Hover over the panel to open it, then use the pin to keep it open.

## Switching versions

- **From 0.12.4 to 2.0** — Save temporary items, disable the old app's login setting, then quit it. [Install 2.0](README.md#install) and reconnect your players. The 0.12 updater does not deliver 2.0. Copy any local notes or checklist items you need before switching.
- **Using both** — For a second panel below the original, leave **Show below the original Cove** enabled in 2.0. The upper panel can cover the lower one while expanded.
- **Returning to 0.12.4** — Save your temporary items and any local edits you want to carry over. Disable 2.0 at login, choose **Quit Cove 2.0 Preview**, reopen **Cove.app** and restore its login preference. [Download 0.12.4](https://github.com/balakid22/Cove/releases/tag/v0.12.4) if needed. The two versions keep separate local data.

## Customize Cove

### Appearance

Under **2.0 → Settings → Appearance**, turn off **Show below the original Cove** when using 2.0 alone. Choose **Notch** for the top edge or **Dynamic Island** for a floating pill. Adjust the top gap in Dynamic Island mode. Choose solid black or glass, tint, dimensions and an accent color.

<img src="Docs/v2/Settings1.png" width="600" alt="Cove 2.0 Appearance with Dynamic Island selected and the offset disabled">

### Behavior

Choose **Hover**, **Click** or **Trackpad**. Adjust the hover delay or trackpad distance, then tune close delay, spring duration and bounce. Try the spring preview. **Auto-hide in full screen** hides the panel in fullscreen apps.

### Modules

Enable the tabs you want. Drag the handles or click the arrows to reorder them. Keep at least one tab enabled. Disabling Clipboard clears its session history.

## Launch at Login

1. Open **Settings → Behavior** and enable **Launch at Login** for the version you want.
2. Check **System Settings → General → Login Items & Extensions → Open at Login**. If macOS requests confirmation, review the app name.
3. If a previous local build prevents registration, use the **+** button to select **Applications → Cove 2.0 Preview**. Confirm that it appears once. Reopen Cove settings to check the switch. See [Apple’s login item guide](https://support.apple.com/guide/mac-help/mh15189/mac).
4. Disable automatic startup for the original **Cove** if both are listed. Leave other apps unchanged.

## Mini Player

### Connect and play

Open Apple Music or Spotify on this Mac. In **Settings → Mini Player**, click **Connect** beside the player and review the Automation prompt. Start playback locally. Leave **Follow** on Automatic, or pick one player. Use the compact controls or expand the panel to see the title, artist, artwork and seek bar.

<img src="Docs/v2/Settings3.png" width="600" alt="Mini Player settings with Apple Music and Spotify connection buttons and a waveform switch">

### Live waveform

On macOS 14.2 or later, turn on **Show waveform while playing**. Review System Audio Recording access for **Cove 2.0 Preview**. If the bars stay still after approval, click **Retry** on the waveform row. Check that the song is playing on this Mac. Protected audio can be silent, and Reduce Motion can disable animation. Turn the waveform off whenever you like.

## File Shelf and AirDrop

Drag a file to the panel to reveal **Add to Shelf** and **AirDrop**. Double-click a Shelf item to preview it. Drag it to Finder to keep a copy. AirDrop opens the native chooser so you can pick a recipient or cancel. Save any temporary attachments before quitting or updating. The Shelf lasts for the session.

## Calendar and productivity

Connect Calendar and Apple Reminders separately under **Settings → Productivity**. The Calendar tab shows today's events and the time until the next one. Review the macOS permission request for each service.

### Quick notes and checklists

Write in **Notes** and choose **Copy** to reuse the text. In **Reminders**, choose **On My Mac** for a local list or **Apple Reminders** to work with the connected account. Changes to Apple Reminders affect that account.

### Clipboard history

Choose **Clipboard → Start for this session** and copy a new item. Search text or recognized text from an image. Select an entry to copy it again. Pause before copying sensitive information. Use **Settings → Productivity → Stop and Clear** to end capture and erase the session history.

## Privacy and permissions

| Feature | Access and storage |
| --- | --- |
| Music and Spotify | Automation controls the connected players. Spotify artwork may load over the network. |
| Waveform | System Audio Recording for the selected player. No microphone or saved audio files. |
| Notes and local lists | Unencrypted local JSON in `~/Library/Application Support/Cove 2.0 Preview/`. Settings live in the same directory. |
| Calendar and Apple Reminders | EventKit uses the services you choose to connect. |
| Shelf and clipboard | Session-only contents. Image text recognition runs locally. Clipboard capture starts off. |

## Check for updates

Choose **2.0 → Check for Updates…** or open **Settings → Updates**. Automatic checks run on launch by default. Adjust **Include public betas** to choose which releases to consider. Cove looks for signed 2.0-family installers on GitHub. Keep the app in Applications under its original name.

Save temporary attachments to Finder and remove them from the Shelf before updating. If an update is available, review it and confirm **Update and Restart**. If verification fails, keep your current app and check the [release page](https://github.com/balakid22/Cove/releases). A signed download and Apple notarization are separate checks.
