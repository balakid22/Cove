# Cove won’t open

[Basahin sa Filipino](Docs/Troubleshooting/Filipino.md) · [Download 0.12.4](https://github.com/balakid22/Cove/releases/tag/v0.12.4) · [User guide](GUIDE.md)

**Start with what you see.** Cove 0.12.4 is an Apple silicon beta for macOS 14 or later. It is signed ad hoc and has not been notarized by Apple. Screenshots show this build. The wording can vary by macOS version.

| What you see | What to do |
| --- | --- |
| “Cove” Not Opened, Apple could not verify Cove, or unidentified developer | [Read the warning and check the download](#apple-cannot-verify-cove) |
| A message about damage, detected malware or the Trash | [Stop here](#damage-or-malware-alert) |
| No Open Anyway button | [Check when and where you tried to open Cove](#no-open-anyway-button) |
| The download won’t open or Cove is incompatible | [Check your Mac and installer](#check-your-mac-and-installer) |
| No window, no Dock icon, a black pill, or “Cove is already running” | [Find the wave](#find-the-wave) |
| Cove opens but a feature doesn’t work | [Check that feature](#check-a-feature) |

## Apple cannot verify Cove

<img src="Docs/Troubleshooting/Warning.png" width="398" alt="Cove Not Opened. macOS cannot verify Cove is free of malware. The choices are Move to Trash and Done.">

1. **Read the full message.** This example means Apple couldn’t verify the app. It does not establish that the file is safe. If the alert says the app is damaged, will damage your computer, or contains detected malware, [stop here](#damage-or-malware-alert).
2. Click **Done** to close the alert. If you don’t trust the download, choose **Move to Trash** and stop. The safest choice is to wait for a notarized release.
3. [Check the download](#check-your-mac-and-installer) and confirm you tried to open **Applications → Cove**, not the disk image or another copy. If you can’t verify the source or the file, leave it closed.
4. For a personal Mac, read [Apple’s advice about opening unverified apps](https://support.apple.com/en-us/102445). If you understand the risk and independently trust this copy, open **Apple menu  → System Settings → Privacy & Security**. Scroll to **Security**.
5. Look for the line that **names Cove**. Leave the general **Allow applications from** setting unchanged.

   <img src="Docs/Troubleshooting/Security.png" width="498" alt="Security section in Privacy & Security. The Cove-specific Open Anyway button is next to the message that Cove was blocked.">

6. Only if you choose to make an exception for this app, click **Open Anyway** on the Cove row. On some versions, click **Open** first. Check the name again, then confirm **Open** or **Open Anyway** and authenticate in the macOS prompt if asked. Cancel if the name or message differs from what you expected.
7. [Look for the wave icon](#find-the-wave). An exception lets this copy run on your Mac. It does not give it Apple notarization.

**Keep Gatekeeper enabled.** Don’t remove quarantine attributes or run commands that disable security checks. A school or work Mac may require IT approval.

### No Open Anyway button

1. Check that the alert was about an unverified developer. For a different warning, follow the matching section above.
2. Apple says the option is available for [about an hour after an opening attempt](https://support.apple.com/guide/mac-help/open-an-app-by-overriding-security-settings-mh40617/mac). If it expired and you trust the verified copy, try opening **Applications → Cove** once and return to **Privacy & Security**.
3. If the entry is still missing, don’t change the Mac’s security policy. Ask your administrator on a managed Mac, or [report the exact message](#report-a-problem).

## Damage or malware alert

**Stop. Do not use Open Anyway for these messages.** [Apple distinguishes damage and malware alerts from an unverified developer](https://support.apple.com/en-us/102445).

- **Will damage your computer, malware detected, or moved to Trash** — Follow the macOS removal advice. Leave the app in the Trash. Do not restore or run that copy.
- **Damaged or incomplete disk image** — Discard the affected copy. If there was no malware alert, download a fresh DMG from the official release and verify it before opening. If the warning persists, stop and report it.
- **Checksum mismatch or failed update verification** — Do not install that file. Keep your existing copy and report the version and message.

## Check your Mac and installer

1. Choose **Apple menu  → About This Mac**. Check for an Apple chip and macOS 14 or later. The downloadable `arm64` build won’t run on an Intel Mac.
2. Open the [official 0.12.4 release](https://github.com/balakid22/Cove/releases/tag/v0.12.4). Under **Assets**, download **Cove-0.12.4-arm64.dmg**. The source archives, `.sig` and `.sha256` files are not installers.
3. To compare the file with the published build, open **Terminal** and run the following read-only command if you saved it in Downloads.

   ```sh
   shasum -a 256 ~/Downloads/Cove-0.12.4-arm64.dmg
   ```

   For **0.12.4 only**, the first 64 characters must match this value.

   ```text
   8e73bb9539da73ad85106a251c3a1295b2f2905b4fb6fb60e22df9e5a5d3c760
   ```

   A match shows the file matches this release. It cannot verify the author’s identity or rule out malware. If Terminal says it can’t find the file, check the filename and download location. For another version, use that release’s checksum.
4. If Cove is already running, [save temporary items and quit it](#find-the-wave) before replacing the app. Open the DMG and drag **Cove** onto the **Applications** shortcut.

   <img src="Docs/Troubleshooting/Install.png" width="694" alt="Cove disk image in Finder. Drag the teal wave app onto the blue Applications folder.">

5. Wait for copying to finish. Eject the Cove disk image in Finder, then open **Finder → Applications → Cove**. If a warning appears, return to the [message table](#cove-wont-open).

## Find the wave

1. Look for <img src="Docs/Troubleshooting/Wave.png" width="26" alt="Cove’s three wavy lines"> near the right end of the menu bar. Cove runs there without a Dock icon. Click the wave and choose **Settings…**. Opening the running app again from Applications can also bring up Settings.
2. A plain black shape is normal while idle or paused. Exit full screen and try the top center of your main display. In **Settings → Behavior**, check whether Cove expects hover, click or a trackpad swipe. [See the gestures and full-screen option](GUIDE.md#behavior).
3. If you see **Cove is already running**, click **OK** and use the existing wave menu. To switch copies or restart, save temporary Shelf attachments to Finder and anything you need from clipboard history. **Quit Cove** clears both session lists. Then open the copy in Applications once.

   <img src="Docs/Troubleshooting/Menu.png" width="285" alt="Cove wave menu with Settings and Quit Cove."> <img src="Docs/Troubleshooting/Duplicate.png" width="335" alt="Cove is already running alert with an OK button.">

4. If there’s no wave, check **Activity Monitor** for Cove. If it is absent, reopen it from Applications. If the process repeatedly disappears or stops responding, [report the problem](#report-a-problem).

## Check a feature

Only grant access for the features you want. The basic panel works without Accessibility or Full Disk Access.

| Symptom | Steps |
| --- | --- |
| Music or Spotify shows Retry | Open the desktop player, play a track and choose **Settings → Mini Player → Retry**. Check [Automation for that player](GUIDE.md#connect-and-play). |
| No waveform | On macOS 14.2 or later, enable **Show waveform while playing**. Check [audio access and playback limits](GUIDE.md#live-waveform). |
| Calendar or Reminders is empty | Open **Settings → Productivity**, click **Connect** beside the service and review its own macOS prompt. [Calendar setup](GUIDE.md#calendar-and-productivity) |
| History is empty | Choose **Clipboard → Start for this session**, then copy a new item. [Clipboard privacy](GUIDE.md#clipboard-history) |
| Cove doesn’t start at login or update | Check [Launch at Login](GUIDE.md#launch-at-login) or [Updates](GUIDE.md#check-for-updates). Keep Cove in Applications. |

## Report a problem

[Open a GitHub issue](https://github.com/balakid22/Cove/issues/new) with your Mac chip, macOS and Cove versions, where you downloaded the file, the step that failed and the exact alert. GitHub issues are public. Remove names, account details, local paths and personal content from screenshots. Never include passwords or verification codes.
