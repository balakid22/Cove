# Using Cove 2.0

[Download and install](README.md#install) · [English troubleshooting](TROUBLESHOOTING.md) · [Filipino troubleshooting](Docs/Troubleshooting/Filipino.md) · [Older Swift guide](https://github.com/balakid22/Cove/blob/legacy/0.12/GUIDE.md)

Look for the wave marked **Cove** in the menu bar. The app appears as **Cove** in Finder and privacy prompts. An idle black panel is normal. Hover over the panel to open it, then use the pin to keep it open.

## Switching versions

Save files from the Shelf, copy anything you want from clipboard history and let notes finish saving before each restart.

- **From 2.0.0** — Select **Check for Updates…** from the menu bar, then **Update and Restart** and confirm. The first update installs 2.0.1 using the old filename. Check again after restart to install 2.0.2 as **Cove.app**. Keep the existing name until the move finishes.
- **If Cove.app already exists** — Quit and back up the older Swift app outside Applications. The 2.0.1 updater refuses to replace a different copy. Try again after moving the old app.
- **Manual installation** — Quit the running copy. Leave a backup outside Applications. [Install Cove.dmg](README.md#install) and open **Applications → Cove**. Recheck permissions for the features you use and enable [Launch at Login](#launch-at-login) on just this copy.
- **From 0.12.4** — Disable its login setting and back up the old **Cove.app** before installing manually. Copy any notes you need first. The 0.12 and 2.0 notebooks are independent.
- **Returning to 0.12.4** — Save any recent edits, disable 2.0 at login, quit and back up the current app. Restore your earlier copy to Applications and re-enable login as needed. [Download 0.12.4](https://github.com/balakid22/Cove/releases/tag/v0.12.4) if needed.

## Customize Cove

### Appearance

Under **Cove → Settings → Appearance**, turn off **Move panel down 84 pt** to place Cove at the top of the display. Choose **Notch** for the top edge or **Dynamic Island** for a floating pill. Adjust the top gap in Dynamic Island mode. Choose solid black or glass, tint, dimensions and an accent color.

<img src="Docs/v2/Settings1.png" width="600" alt="Cove 2.0 Appearance with Dynamic Island selected and the offset disabled">

### Behavior

Choose **Hover**, **Click** or **Trackpad**. Adjust the hover delay or trackpad distance, then tune close delay, spring duration and bounce. Try the spring preview. **Auto-hide in full screen** hides the panel in fullscreen apps.

### Modules

Enable the tabs you want. Drag the handles or click the arrows to reorder them. Keep at least one tab enabled. Disabling Clipboard clears its session history.

## Launch at Login

1. Open **Settings → Behavior** and enable **Launch at Login** for the version you want.
2. Check **System Settings → General → Login Items & Extensions → Open at Login**. If macOS requests confirmation, review the app name.
3. If the switch stays off after an update or macOS reports that it couldn’t change the request, look for **Cove 2.0 Preview** under **Open at Login**. It may still point to the previous copy. Select only that old login entry and click **−** to remove it from the list. Keep your app backup.
4. If the new copy is missing, click **+** and select **Applications → Cove.app**. Confirm that Cove appears only once. Leave other apps unchanged.
5. Save any temporary items, then quit and reopen **Applications → Cove**. Check **Settings → Behavior** again. [Apple’s login item guide](https://support.apple.com/guide/mac-help/mh15189/mac) explains how to edit the list.

## Mini Player

### Connect and play

Open Apple Music or Spotify on this Mac. In **Settings → Mini Player**, click **Connect** beside the player and review the Automation prompt. Start playback locally. Leave **Follow** on Automatic, or pick one player. Use the compact controls or expand the panel to see the title, artist, artwork and seek bar.

<img src="Docs/v2/Settings3.png" width="600" alt="Mini Player settings with Apple Music and Spotify connection buttons and a waveform switch">

### Live waveform

On macOS 14.2 or later, turn on **Show waveform while playing**. Review System Audio Recording access for **Cove**. If the bars stay still after approval, click **Retry** on the waveform row. Check that the song is playing on this Mac. Protected audio can be silent, and Reduce Motion can disable animation. Turn the waveform off whenever you like.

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
| Notes and local lists | Unencrypted local JSON in `~/Library/Application Support/Cove 2/`. Upgrades keep the existing `Cove 2.0 Preview/` folder under Application Support. Settings live next to the notebook. |
| Calendar and Apple Reminders | EventKit uses the services you choose to connect. |
| Shelf and clipboard | Session-only contents. Image text recognition runs locally. Clipboard capture starts off. |

## Check for updates

Choose **Cove → Check for Updates…** or open **Settings → Updates**. Automatic checks run on launch by default. Adjust **Include public betas** to choose which releases to consider. Cove checks the version, download and signature for **Cove.dmg** on GitHub. Keep the app in Applications under its original name.

Save temporary attachments to Finder and remove them from the Shelf before updating. If an update is available, review it and confirm **Update and Restart**. If verification fails, keep your current app and check the [release page](https://github.com/balakid22/Cove/releases). A signed download and Apple notarization are separate checks.
