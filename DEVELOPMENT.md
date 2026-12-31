# Building Cove 2.0

The root of `main` contains the Rust application. For the Swift package, original tests and earlier architecture walkthrough, use [legacy/0.12](https://github.com/balakid22/Cove/tree/legacy/0.12). The original [v2.0.0 tag](https://github.com/balakid22/Cove/tree/v2.0.0/Preview) still has the Rust project in `Preview/`. Its release assets are unchanged.

## Build and try it

Use an Apple silicon Mac, Xcode Command Line Tools and a current Rust toolchain with Cargo (tested with 1.101.0). The deployment target is macOS 14.0. The optional audio tap requires macOS 14.2 or later.

```sh
git clone https://github.com/balakid22/Cove.git
cd Cove
bash build.sh
```

The script runs the release tests with the pinned Cargo lockfile, builds the executable and signs a local app with the bundled entitlements. It remaps local source paths in the release binary. The output is `target/Cove.app`.

- `make test` runs the Rust tests, including the native pasteboard and image fixtures.
- `make app` runs the same steps as `bash build.sh`.
- `make run` builds and opens the app. Save session items and quit any running copy of 2.0 first. A local build uses the same profile as the downloaded build and macOS may ask for permissions again.
- `make package` creates a test disk image in `dist/`, mounts it read-only, checks its signature, architecture and files, then writes the SHA-256 checksum. This command does not publish anything.

## Architecture

| Source | Responsibility |
| --- | --- |
| [main.rs](src/main.rs), [native.rs](src/native.rs) | AppKit entry point, framework bindings and Objective-C messaging |
| [app.rs](src/app.rs), [lab.rs](src/lab.rs), [ui.rs](src/ui.rs) | Native panel, menu, user actions, view updates and application lifecycle |
| [motion.rs](src/motion.rs), [model.rs](src/model.rs), [settings.rs](src/settings.rs) | Motion, gestures, local profile and preferences |
| [media.rs](src/media.rs), [tap.rs](src/tap.rs), [signal.rs](src/signal.rs) | Player integration, audio capture and waveform levels |
| [shelf.rs](src/shelf.rs), [board.rs](src/board.rs), [images.rs](src/images.rs) | Drag and drop, AirDrop, notes, clipboard and image handling |
| [planner.rs](src/planner.rs) | Calendar and Reminders |
| [net.rs](src/net.rs), [updates.rs](src/updates.rs) | Downloads, release selection and signed update installation |

The `diagnostics` feature enables internal fixture commands. Shipping builds use the default features. Never distribute the diagnostic executable.

## Release checks

Use the signed installer matching this checkout to test the signature, tamper detection, read-only mount, bundle validation, staging and swap in a temporary folder. Put its matching `.dmg.sig` alongside the file.

```sh
COVE_TEST_DMG="$HOME/Downloads/Cove.dmg" make test
```

A checksum identifies the exact image. The signature binds the image to the update key. Neither gives the app Apple notarization.

Before a release, exercise both shapes, all six tabs, permissions, local persistence, waveform, fullscreen behavior, Launch at Login and updates on a test account. Confirm settings and permissions again on the actual signed app.

## Maintainer packaging

1. Update the Cargo package version, lockfile and `CFBundleShortVersionString` together. Increase `CFBundleVersion`. Preserve the bundle identity, executable name and update public key.
2. Keep the app named `Cove.app` in the image. Publish `Cove.dmg`, `Cove.dmg.sig` and `Cove.dmg.sha256` on each matching numeric `vX.Y.Z` release. The Swift updater uses a separate filename. The [2.0.1 transition](https://github.com/balakid22/Cove/tree/v2.0.1) must remain available to the hardcoded 2.0.0 updater.
3. With the existing maintainer key in the login Keychain, run `make release`. This runs packaging and the local [signing utility](Tools/SignUpdate.swift). Keep signing keys, test profiles, personal files and build logs private.
4. Verify the image, signature and checksum before publishing all three assets. Download them again and compare them with your local release files. Check both manual and automatic update discovery. Preserve earlier tags and published assets.

## Restart safety

Keep the existing bundle identifier, profile lookup and public key. The replacement signals startup by locking its bundle directory before waiting for the previous instance to release the profile. The previous instance rolls back a failed launch. The profile lock enforces a single active writer. Enabling `LSMultipleInstancesProhibited` would prevent the new process from starting during the handoff.
