# MacSettingOverrider

Give a single app its own value for a macOS preference key, while the system-wide
setting stays exactly as it is.

![MacSettingOverrider](docs/screenshot.png)

## Why it works

macOS resolves a preference key by searching the application domain first and
`NSGlobalDomain` second. Put a key in an app's own domain and that process reads
your value; every other app keeps reading the global one. AppKit itself resolves
its appearance and behaviour keys this way, which is what makes system settings
overridable per app rather than only per machine.

That is the whole mechanism. This app is a list of such entries you can add,
toggle, and remove without keeping a folder of `defaults write` incantations.

## The case it was built for

Windows App, Microsoft's RDP client, clips the top and bottom of a session when
the Mac runs on an external display alone. Its session height is requested from
the *display* height while the usable height is the display minus the menu bar,
so the difference falls off screen.

The app's own Settings → Full Screen Mode → Immersive does not fix it: that path
asks AppKit to hide the menu bar, and AppKit ignores the request while the system
setting says the menu bar is always visible. Overriding the key the system path
actually reads does fix it:

```bash
defaults write com.microsoft.rdc.macos AppleMenuBarVisibleInFullscreen -bool false
```

Nothing else on the Mac changes — `NSGlobalDomain` still says `true`.

## Build

```bash
./build.sh
```

Produces `MacSettingOverrider.app`. Move it to `/Applications` if you like.
Requires macOS 14 or later.

`scripts/release.sh` builds the signed update and its `appcast.xml` item; with
`--publish --notes FILE` it also publishes them. Installed copies read
`appcast.xml` from `main`, so do not move it.

## Presets

The Add sheet offers these keys with their expected type, and takes any other key
you type by hand:

| Key | Effect |
| --- | --- |
| `AppleMenuBarVisibleInFullscreen` | Auto-hide the menu bar in full screen |
| `NSRequiresAquaSystemAppearance` | Force light appearance for one app |
| `AppleShowScrollBars` | Scroll bar visibility |
| `ApplePressAndHoldEnabled` | Key repeat instead of the accent menu |
| `NSAutomaticSpellingCorrectionEnabled` | Autocorrect |
| `NSAutomaticQuoteSubstitutionEnabled` | Smart quotes |
| `NSAutomaticDashSubstitutionEnabled` | Smart dashes |
| `NSAutomaticWindowAnimationsEnabled` | Window open/close animations |
| `NSDocumentSaveNewDocumentsToCloud` | Save new documents to iCloud by default |
| `AppleWindowTabbingMode` | Prefer tabs when opening documents |
| `AppleFontSmoothing` | Font smoothing level |
| `NSScrollViewRubberbanding` | Elastic bounce at the end of a scroll view |

Values are written as `bool`, `int`, `float`, or `string`. Arrays and
dictionaries are out of scope — a half-working array editor is mostly a way to
corrupt a plist.

## How changes are applied

Every write goes through `/usr/bin/defaults` rather than `CFPreferencesSetAppValue`.
A sandboxed target reads its preferences from
`~/Library/Containers/<id>/Data/Library/Preferences/`, not from
`~/Library/Preferences/`. `defaults` detects the container and redirects; a
CFPreferences call from this app would not, and would write to a plist the target
never reads.

Turning an override off deletes the key but keeps the row, so the value survives a
round trip through off and on. Removing it deletes the key for good, and the app
falls back to the global value — shown on each row as `global:` so you can see
what you are shadowing.

## Permission

macOS keeps apps out of each other's containers, so changing a sandboxed app such
as Windows App needs Full Disk Access: System Settings → Privacy & Security →
Full Disk Access, add MacSettingOverrider, then reopen it. When access is blocked
the app says so and leaves its list as it was. Apps without a container work
without the permission.

## Updates

The app checks for a new version once a day through [Sparkle](https://sparkle-project.org)
and asks before installing it. Settings (⌘,) can turn the check off or let updates
install by themselves, and **Check for Updates…** in the app menu checks right away.
Versions before 0.3.0 have no updater, so install 0.3.0 by hand once.

## Routines

The Routines tab turns a system setting on for part of every day — for now that
means grayscale, e.g. 23:00 to 07:30.

A routine acts only at its two times. Switch grayscale by hand in between and it
stays the way you left it until the next one. A time that passes while the Mac is
asleep or off is caught up on wake or login.

The schedule is a per-user LaunchAgent
(`~/Library/LaunchAgents/com.jaewonbaek.macsettingoverrider.routines.plist`), so it
runs with the app closed. Removing or switching off the last routine removes it;
do that before deleting the app. macOS has no public API for grayscale, so this
uses the private call behind the System Settings switch (checked on macOS 27.2).

## Indicator

macOS 27.3 added a menu bar indicator, System & App Protection Override, for apps
that can read the screen or control the Mac. The Indicator tab can hide its two
forms. Both are off by default and need Full Disk Access.

- **The pill** with the app count. System Settings has a Live Activity switch per
  app for this; the toggle covers every app that has the access, and ones that get
  it later. Turning it off leaves apps you had switched off yourself as they were.
- **The icon** macOS shows once the pill is hidden. MenuBarAgent ignores the menu bar
  allowlist for a new icon and only obeys a change while the icon exists, so a
  LaunchAgent follows the system log and makes that change each time. The icon can
  appear for a moment.

With both hidden, nothing in the menu bar warns you about an app you did not expect
to have this access. Check the list in System Settings → Privacy & Security now and
then. Turn both off before deleting the app. This relies on undocumented behaviour
(checked on macOS 27.3.1), so an update may break it.

## Caveats

An app reads these on launch, so relaunch the target to apply a change. If the
target is running, the row says so and the Add sheet offers to quit it.

Overriding a key an app manages itself is the one risky case: that app may write
its own value back on quit. Keys AppKit reads but apps do not write — the ones in
the preset list — are safe.

A key only does something if the app actually reads it. Nothing validates that,
because nothing can: there is no list of which app reads which key.

## License

MIT
