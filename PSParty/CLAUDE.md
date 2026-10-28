# PSParty

macOS menu-bar app ("PS Party") that keeps Mac.apk, Aurora Store and the
Android PlayStation App (`com.scee.psxandroid`) up to date and then opens
the PS App, which runs natively on Mac.apk. User-facing docs (German, the
user's language) are in `README.md`.

Until 2026-10-27 this app booted Google's Android emulator instead; that
code was removed (git history has it, commit 56f5200).

## Stack

- Swift Package Manager, one executable target, AppKit only (no SwiftUI),
  macOS 13+. LSUIElement (menu bar only).
- `Scripts/make_app_bundle.sh [--install]` builds `dist/PS Party.app`
  (ad-hoc signed) and with `--install` replaces `/Applications/PS Party.app`.
- Depends on a Mac.apk build with the PlayStation fixes, from the private
  fork `farazfarid/Mac.apk-PSParty` (`~/Documents/Builds/Mac.apk`).

## Architecture

- `AppDelegate.swift`: status item, menu, the start sequence (Mac.apk →
  Aurora → PS App update, then open the PS App).
- `Updates.swift`:
  - `MacApkUpdate` shells out to the fork's `scripts/psparty_autoupdate.sh`
    in its own checkout `~/Library/Application Support/Mac.apk-PSParty/src`
    (`--check` first, a real run only when something is new).
  - `PSAppUpdate` reads the current version from the Google Play page
    (`[[["x.y.z"]]`).
  - `AuroraUpdate` uses the F-Droid API, verifies the APK's SHA-256 against
    F-Droid's `index-v2.json`, installs with `macapk-installhelper`.
- `MacApk.swift`: reads Mac.apk's registry
  (`~/Library/Application Support/Mac.apk/installed_apps.json`) for
  installed versions and bundle paths; running detection via `pgrep`.
- `Notifier.swift`: UNUserNotificationCenter, click actions.

## Things that must stay true

- Detect running Mac.apk apps with the process list, not NSWorkspace: the
  per-app stub execs the runtime, so LaunchServices lists the app with
  pid -1 and posts no reliable launch/terminate notifications.
- A PS App update can't be fully silent: only Aurora can fetch the APK from
  Play, and Mac.apk demands Touch ID for every store install (by design).
  PS Party opens Aurora and waits (registry poll, 20 min) for the install.
- Never install over a running Mac.apk app (the install kills them all,
  which would drop a party). The update script already defers.
- Don't add App Sandbox: we run the update script and the install helper.
- UI strings are German.
