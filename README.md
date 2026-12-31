# Cove 2.0.1

This tag is a one-time compatibility update for the built-in 2.0.0 updater. **For a new install, use [Cove.dmg from the latest release](https://github.com/balakid22/Cove/releases/latest)** and the [current user guide](https://github.com/balakid22/Cove/blob/main/GUIDE.md).

The original updater validates the old installer filename, bundle path, executable, identifier and public key. This version retains those requirements on its incoming side and accepts the signed Cove.dmg format for the next update. It refuses to overwrite any existing Cove.app. Back up the older Swift app outside Applications before updating.

## Install

Open **Settings → Updates → Check for Updates** again after the first restart. Save temporary items before each restart. Check **Launch at Login** after the move. The 2.0 notebook stays in place.

Cove is locally signed and has no Apple notarization. macOS may display a warning. Keep system protections enabled.

Build this historical version with `bash build.sh` on an Apple silicon Mac with Rust and Xcode Command Line Tools. Use `make package` to generate the 2.0.0-compatible installer.
