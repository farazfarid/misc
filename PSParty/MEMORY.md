# Memory

## 2026-10-26 — Initial build

User asked (in German) for a native Mac "PS Party" app so they don't need
a PlayStation. Researched first, then built. **Unbuilt and untested**: no
macOS here, and the session's network policy blocks `dl.google.com`, so
not even the SDK download could be tried.

**Research findings that drove the design:**

- No official Sony party client for macOS/Windows. Remote Play (Mac app
  exists) always needs a PS4/PS5.
- No public documentation or working open-source reverse engineering of
  the party voice protocol. Only unofficial PSN web APIs exist (npsso
  token based: friends, trophies, messages; e.g. `psnawp`, `psn-api`),
  none do voice. A custom client was ruled out: not feasible and a ban risk.
- Official consoleless party voice exists only in the mobile PlayStation
  App. iPhone Mirroring passes no mic and isn't available in the EU
  (user is in Germany). The iOS app isn't officially on Apple Silicon Macs;
  PlayCover would need a decrypted IPA, rejected.
- So: run the official Android app in Google's official emulator (native
  arm64 on Apple Silicon), wrapped by a menu-bar app.

**Open / verify on a real Mac:**

- Does `avd hostmicon` (emulator console) plus the conditional
  `-allow-host-audio` flag actually route the Mac mic into the guest? The
  flag's existence couldn't be confirmed online, which is why the app only
  passes it if `emulator -help` lists it. Fallback is the Extended Controls
  toggle (documented in README).
- Does the PlayStation App's party voice work in an emulator, or does it
  block emulators (Play Integrity)? Reports from BlueStacks users suggest
  it works, but that's unconfirmed.
- Does `avdmanager --device pixel_6` exist in the current cmdline-tools?
  If not, use `avdmanager list device` and pick another.
- `showEmulatorWindow()` finds the window via the `qemu-system*` process
  name. Check that it really activates the emulator window.

**Ideas for later:** a native friends/presence list in the menu (who's
online, who's in a party) via the unofficial PSN API with an npsso token;
launch at login; running headless with scrcpy for a cleaner window.

## 2026-10-26 — First run on a real Mac (macOS 27, Apple Silicon)

Built and run on the user's Mac. `swift build` was clean (no errors or
warnings). Verified:

- Emulator 36.5 has `-allow-host-audio`; `adb emu avd hostmicon` returns OK.
- Setup now reuses Android Studio's SDK when it already has the API 34
  Play Store image (this Mac had it), and writes the AVD by hand, so
  `avdmanager`/`pixel_6` is no longer needed. Script must stay executable
  in git (was 644).
- Boot via the menu works: first cold boot ~55 s, quick boot ~12 s; menu
  shows "Party läuft · Mikro an"; quitting the app stops the emulator
  (it takes ~15 s to save its snapshot).

Fixed:

- Second boot sometimes stuck at `adb: device unauthorized`: adb server
  now starts before the emulator, plus one server restart on
  `unauthorized`.
- Play Store opened right after the first boot showed "Couldn't sign in"
  (Play services not ready). Now waits until 20 s after boot.
- Starting the party waited for the macOS mic prompt (asked again after
  every rebuild, because ad-hoc signing changes the code hash). Boot now
  starts right away and the prompt runs in parallel.

**Still open (needs the user):** Google sign-in in the emulator, install
the PlayStation App, PSN login, then check that party voice works and the
others can hear the Mac mic. The two big risks from the first entry
(mic routing, Sony blocking emulators) are still unconfirmed.

## 2026-10-27 — Party voice works WITHOUT the emulator (Mac.apk)

The PlayStation App runs natively on Mac.apk (kksimp/Mac.apk, no emulator).
User confirmed: login, party join, mic (via BlackHole) and hearing the
others on a PULSE Elite all work. This needed eight fixes to Mac.apk, all
on the LOCAL branch `fix/getpackagesforuid-host-uid` in
`~/Documents/Builds/Mac.apk` (not pushed, not in /Applications/Mac.apk.app):

1. 1481723 getPackagesForUid answers the process's kernel uid (startup hang)
2. 19d3f18 /sys/devices/system/cpu mirror for Java (device-class check)
3. ccea839 networkSecurityConfigRes + XML text nodes, so TrustKit initialises
4. c732256 OAuth sign-in in a WebKit window, cookies handed back (Kasada)
5. 823c28c AIA fetch for leaf-only cert chains (Sony push servers -> party)
6. 75c7bf7 AAudio INPUT streams capture the mic (was played as output)
7. 26bb99a mic engine follows the default input device
8. f715dcb output engine restarts on output device change (headset)

Run it (from the Mac.apk repo, after `runtime/scripts/build.sh` with
JAVA_HOME=openjdk@21):
`MACAPK_OAUTH_IN_BROWSER=ca.account.sony.com runtime/build/bin/macapk-runtime --apk ~/Downloads/PlayStation+App_26.10.0_APKPure.apk --orientation portrait`

Gotchas: with the MacBook lid closed the built-in mic delivers zeros.
When the runtime is launched from Claude Code, macOS charges the mic to
the Claude Code helper.

**Open:** PRs to kksimp/Mac.apk (user wants them; show texts first);
a permanent launcher (installed Mac.apk.app is still the old build).
The emulator-based PSParty app is now only a fallback.

### Update 2026-10-27 (later): installed + pushed

- Private repo: https://github.com/farazfarid/Mac.apk-PSParty (remote `psparty`
  in ~/Documents/Builds/Mac.apk; `main` = the fix branch). The local checkout
  was shallow; it is now unshallowed.
- 9th fix 28f9b14: the per-app stub applies registry env on Dock launches.
- /Applications/Mac.apk.app is now OUR build (ad-hoc signed, replaced the
  Developer ID release 1.0.2303). Installed via
  `MACAPK_FORCE_INSTALL=1 scripts/rebuild_and_run.sh --promote`.
  An upstream auto-update would replace it with a build without these fixes.
- The PS App is /Applications/PS-App.app; its registry env holds
  MACAPK_OAUTH_IN_BROWSER=ca.account.sony.com (installed_apps.json).

### Auto-updater (2026-10-27)

- LaunchAgent `com.farazfarid.macapk-psparty-update`, every 3 h + at login,
  runs `scripts/psparty_autoupdate.sh` from its own checkout
  `~/Library/Application Support/Mac.apk-PSParty/src` (LaunchAgents can't
  read ~/Documents: exit 126). Log: `~/Library/Logs/macapk-psparty-update.log`.
- Each run: ff to psparty/main, fetch kksimp/Mac.apk, merge, build, install
  (no window opens), push. Waits while any Mac.apk app runs (install kills
  them). Conflict/failed build: nothing installed, macOS notification.
- Last installed commit: `.../Mac.apk-PSParty/installed-commit`.
- Remove: `scripts/psparty_autoupdate_install.sh --remove`.
- Tested: up-to-date, waits-while-running, clean merge, conflict detection.
  NOT yet tested: a real unattended build+install (needs a new upstream).
- PS App itself is not covered (updates via Get Info > Update from APK, or
  Aurora Store inside Mac.apk).

## 2026-10-28 — PS Party v2: native launcher on Mac.apk (emulator removed)

- PS Party is now the menu-bar front door: on start it updates Mac.apk
  (fork, via the updater script), Aurora Store (F-Droid, SHA-256 checked),
  checks the PS App against Google Play (opens Aurora if newer, waits for
  the install), then opens the PS App. Notifications + login item.
- Installed: /Applications/PS Party.app (com.farazfarid.psparty, ad-hoc).
  Verified live: start sequence ran ("up to date"), PS App opened;
  harness confirmed Play 26.10.0, F-Droid Aurora 4.8.4, registry reads,
  running detection.
- Aurora Store 4.8.4 installed in Mac.apk (/Applications/Aurora-Store.app),
  hash verified against F-Droid index.
- Gotcha: Mac.apk apps show pid -1 in LaunchServices; use pgrep. The
  computer-use tool can't click in Mac.apk windows for the same reason.
- NOT yet verified: a real update of each kind (none available yet); the
  Aurora spoof setup (Pixel Tablet + anonymous) is the user's one-time step.
