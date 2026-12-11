# Mouse Remapper

A macOS menu-bar app (SwiftUI + AppKit) that remaps extra buttons on a BLE / 2.4 GHz
mouse — e.g. an ergonomic vertical mouse with side and DPI buttons — to actions:
switch Spaces, Mission Control, App Exposé, window switching, app launching,
custom shortcuts, media keys, clicks and scrolls. Different mappings can apply
per app, with a global default profile.

It works like a small, focused Logitech Options / BetterMouse: most of the time
you're not thinking about it — your side button just is "previous Space".

## Features

- **Button capture, two ways**
  - `CGEventTap` (`otherMouseDown`/`otherMouseUp`) on a dedicated run-loop thread,
    re-enabled automatically if macOS disables it.
  - Raw `IOHIDManager` listener for buttons macOS doesn't turn into events at all
    (common with cheap BLE/vertical mice and their DPI/vendor buttons). HID and tap
    presses are deduped so a mapped button fires exactly once.
  - Mapped presses are **swallowed** (down *and* its matching up), so they never
    double-fire as clicks in the frontmost app.
- **Learn mode** — click *Learn*, press the physical button, done. Works for both
  tap-visible buttons and raw HID usages. Every press is also listed under
  “Detected buttons” so you can map anything you've ever pressed.
- **Actions**: Switch Space ←/→, Mission Control (Ctrl+↑), App Exposé (Ctrl+↓),
  Show Desktop (F11), next window of the same app (⌘`), App Switcher (⌘Tab),
  custom recorded shortcut, launch app (bundle ID or path — URLs work too),
  open URL, run shell script (`zsh -c`), run AppleScript, media keys
  (play/pause, tracks, volume, mute, brightness), left/right/middle click,
  scroll up/down.
- **Hold-button swipe gestures** — hold a button and move the mouse
  left/right/up/down to fire an action (like a trackpad 4-finger swipe), with a
  configurable distance threshold. A quick tap of the hold button still triggers
  its normal mapping.
- **Per-app profiles** — frontmost app is tracked via `NSWorkspace`; profiles
  created for an app start as a copy of the default profile and then diverge.
  The global/default profile applies everywhere else.
- **Menu-bar UI** — enable/disable toggle, launch-at-login toggle, “Learn a
  Button…”, frontmost-app/profile readout, quit. Settings window has Buttons,
  Gestures, Profiles, and General tabs.
- **Config as JSON** at `~/Library/Application Support/MouseRemapper/config.json`,
  saved automatically, **hot-reloaded** when edited on disk, with Import/Export.
- **Permissions onboarding** — checks Accessibility + Input Monitoring, prompts
  for both, and deep-links to the right System Settings panes.
- **Launch at login** via `SMAppService` (requires running from an app bundle).

## Requirements

- macOS 13 or later, Apple Silicon or Intel.
- Xcode (to build as a proper signed app) or the Swift toolchain from
  Command Line Tools (to build with the script below).

## Build & run

### Option A: build script (simplest)

```sh
./Scripts/build-app.sh            # → build/MouseRemapper.app (ad-hoc signed)
open build/MouseRemapper.app      # or: INSTALL=1 ./Scripts/build-app.sh (→ /Applications)
```

> **Install to `/Applications` if you can.** TCC permissions (Accessibility /
> Input Monitoring) are tied to the app's identity. The ad-hoc signature changes
> on every rebuild, so macOS may make you re-grant permissions after each rebuild.
> Launch-at-login (`SMAppService`) only works from a real app bundle.

### Option B: Xcode

```sh
open Package.swift   # in Xcode, pick the MouseRemapper scheme and Run
# or from the terminal:
xcodebuild -scheme MouseRemapper -configuration Release build
```

For a *stable* permission identity across rebuilds, sign with your own
(possibly free) Apple Development certificate:

```sh
CODE_SIGN_IDENTITY="Apple Development: you@example.com" ./Scripts/build-app.sh
```

Under Xcode, select your team in the scheme settings / signing section and it
will use that identity automatically.

### Command-line diagnostics

```sh
MouseRemapper --print-config           # prints the effective config JSON
MouseRemapper --validate-config f.json # validates an exported config file
MouseRemapper --open-settings          # launch straight into Settings
```

## First-run permission setup

1. Launch the app — the onboarding window appears (menu-bar icon → *Permissions
   needed…* reopens it anytime).
2. Grant **Accessibility** (intercept buttons, post Ctrl+← etc.) and
   **Input Monitoring** (see raw mouse presses). Use the buttons in the window;
   macOS may require toggling the app in System Settings and restarting it.
3. Enable the Mission Control shortcuts the actions rely on:
   **System Settings → Keyboard → Keyboard Shortcuts → Mission Control →
   “Switch to Desktop 1–4”** (and *Mission Control*). Mouse Remapper posts the
   same Ctrl+←/→/↑/↓ keystrokes macOS uses natively, so if you rebind those
   shortcuts, rebind your mouse actions to match (Custom Shortcut action) —
   or just re-enable the defaults.
4. Open Settings → Buttons → **Learn Button**, press each extra button on your
   mouse, and assign actions. Seeded defaults assume side buttons arrive as
   CG buttons 3/4/5 (Space ←, Space →, Mission Control) — verify with Learn
   mode and adjust.

## How the pieces fit together

```
Sources/MouseRemapper/
├── App/MouseRemapperApp.swift        @main + AppDelegate (accessory app)
├── Core/
│   ├── Models.swift                  Config, profiles, actions, mappings (Codable)
│   ├── ConfigStore.swift             JSON load/save, directory watcher (hot reload)
│   ├── ProfileManager.swift          Frontmost-app tracking (NSWorkspace + poll)
│   └── PermissionsManager.swift      AX press-trusted + CG listen/post-event access
├── Input/
│   ├── EventTapController.swift      CGEventTap on a dedicated run-loop thread
│   ├── HIDListener.swift             IOHIDManager raw HID (vendor buttons)
│   └── InputCoordinator.swift        Swallow/fire decisions, dedupe, swipe gestures
├── Actions/
│   ├── ActionEngine.swift            Executes actions (CGEvents, NSEvents, Process…)
│   └── Shortcut.swift                Key names/codes, modifier flags, synth marker
├── State/AppState.swift              ObservableObject hub; CRUD + learn mode + SMAppService
└── UI/
    ├── MenuBarController.swift       NSStatusItem menu
    ├── WindowControllers.swift       Settings & onboarding windows
    ├── SettingsView.swift            Tab shell
    ├── ButtonsTab / GesturesTab / ProfilesTab / GeneralTab.swift
    ├── ActionPickerView.swift        Action dropdown, shortcut recorder, permission rows
    └── OnboardingView.swift          First-run permissions
```

Design notes worth knowing:

- **No sandbox.** Event taps, raw HID, and arbitrary shell scripts are
  incompatible with the App Sandbox; the app is intentionally not sandboxed.
- **Synthesized events are tagged** (`eventSourceUserData = 0x4D525350`). The tap
  ignores anything we posted ourselves, so a “scroll” or “middle click” action
  can't recursively trigger itself.
- **Threading:** tap + HID each own a run loop; the coordinator is lock-guarded and
  hands actions to a serial queue; UI state is only touched on main.
- **Debounce/dedupe:** a press seen by both tap and HID within ~180 ms fires once;
  every swallowed *down* swallows its matching *up*.

## Configuration file

Live at `~/Library/Application Support/MouseRemapper/config.json`. See
`config.example.json` in this repo for a commented-by-readme example. Shape:

```jsonc
{
  "version": 1,
  "enabled": true,
  "launchAtLogin": false,
  "profiles": [
    {
      "name": "Global (Default)",
      "bundleID": null,          // null = global; otherwise a frontmost-app bundle ID
      "isDefault": true,
      "mappings": [
        { "buttonID": "cg:3", "buttonLabel": "Extra button 1 (Button 4)",
          "action": { "kind": "switchSpaceLeft",
                      "shortcut": { "keyCode": 123, "modifiers": ["control"] } },
          "enabled": true }
      ],
      "gestures": [
        { "holdButtonID": "cg:3", "direction": "right", "threshold": 60,
          "action": { "kind": "switchSpaceRight" }, "enabled": true }
      ]
    }
  ]
}
```

Button IDs: `cg:<n>` (0 left, 1 right, 2 middle, 3+ extra) or `hid:<page>:<usage>`
for raw HID usages from Learn mode. Edit the file while the app runs — it hot-reloads.

## Adding a new action

1. **Model** — add a case to `ActionKind` in `Core/Models.swift` (give it a stable
   raw value), a `displayName`, and, if it needs the text field, a
   `parameterPlaceholder`. If it needs structured data beyond
   `shortcut`/`parameter`/`mediaKey`, add a field to `MouseAction`.
2. **Preset** — add a factory (`static var myThing`) and a branch in
   `MouseAction.preset(for:)`.
3. **Engine** — add a `case .myThing` in `Actions/ActionEngine.swift`'s
   `perform(_:)`. Reuse `postShortcut`, `postMouseClick`, `postScroll`,
   `sendMediaKey`, or write a new helper next to them. Tag anything you post
   with `SynthMarker.value` so the tap ignores it.
4. **UI** — the dropdown lists `ActionKind.allCases` automatically. If your
   action needs a bespoke editor (like the shortcut recorder or media picker),
   add a branch in `UI/ActionPickerView.swift`.

That's it — mappings, gestures, profiles, config serialization, and hot reload
all pick the new kind up for free.

## Troubleshooting

- **A button does nothing in Learn mode.** Check both permissions are granted
  (Settings → General), and that you're pressing a genuine extra button —
  left/right/middle are intentionally never remapped. Some DPI buttons on cheap
  mice emit consumer-control or vendor usages; HID Learn captures those when
  they arrive as device usages. A few DPI buttons simply send nothing to macOS.
- **Space switching doesn't work.** Enable “Switch to Desktop 1–4” under
  Keyboard Shortcuts → Mission Control (see above) — the app posts Ctrl+←/→.
- **Permissions seem to reset after rebuilding.** That's the ad-hoc signature
  changing identity. Sign with your Apple Development certificate (see Build).
- **“Launch at login failed.”** Run the installed `.app` (e.g. from
  `/Applications`), not a bare binary from `swift run`.
- **⌘` / ⌘Tab seem off.** macOS treats a *tap* of ⌘Tab as “previous app”;
  hold-to-browse isn't synthesized. ⌘` cycles windows of the frontmost app —
  if another app has claimed it, expect that app's behaviour.
- **Show Desktop does nothing.** It posts F11. If you've rebound the desktop
  shortcut in System Settings, use a Custom Shortcut action with your keys.

## Privacy

Everything is local: no network, no telemetry, no analytics. The config file
stays in your Application Support folder; shell/AppleScript actions only run
scripts *you* wrote into your config.

## Known limitations

- Space/Mission-Control actions depend on the user's Mission Control keyboard
  shortcuts being enabled (inherent to how macOS exposes them — there's no
  public API to switch Spaces).
- Gestures use global mouse-moved events from the tap; they don't work while
  the cursor is captured by a fullscreen app's own pointer lock.
- HID matching currently covers standard mouse devices (usage page 1/2);
  exotic vendors that present as composite devices may need a matching entry
  in `HIDListener.runLoopMain()`.
