<div align="center">

<img src="docs/media/icon.png" alt="Exorcist icon: a small white priest in a wide-brimmed hat, hands folded, on a black rounded square" width="112" height="112" />

# Exorcist

**A Mac cleaner with a priest.**

Exorcist lists everything on your Mac you can uninstall or clean, biggest first, shows you exactly what will run and what will go, and removes only what you pick.

<p>
  <img alt="Swift" src="https://img.shields.io/badge/Swift-111111?style=flat-square" />
  <img alt="SwiftUI and AppKit" src="https://img.shields.io/badge/SwiftUI_·_AppKit-111111?style=flat-square" />
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-111111?style=flat-square" />
  <img alt="Apple silicon and Intel" src="https://img.shields.io/badge/Apple_silicon_·_Intel-111111?style=flat-square" />
  <img alt="No dependencies" src="https://img.shields.io/badge/dependencies-none-111111?style=flat-square" />
  <img alt="Dark and light themes" src="https://img.shields.io/badge/dark_%26_light-themes-111111?style=flat-square" />
</p>

<p>
  <b><a href="https://ybz-exorcist.vercel.app">Website</a></b> ·
  <a href="#highlights">Highlights</a> ·
  <a href="#features">Features</a> ·
  <a href="#meet-the-priest">Meet the priest</a> ·
  <a href="#see-it-in-action">See it in action</a> ·
  <a href="#safety">Safety</a> ·
  <a href="#install">Install</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#architecture">Architecture</a>
</p>

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/hero-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/media/hero-light.png" />
  <img src="docs/media/hero-dark.png" alt="Exorcist's main window: the priest and his line Point me at the haunted ones above a list of sources with their sizes, and 88.4 GB reclaimable in 21 items, biggest first: pip and uv caches 21.7 GB, all iOS simulators 18.8 GB, Xcode DerivedData 14.3 GB, each with Hide and Remove" width="100%" />
</picture>

</div>

<br />

Your Mac fills up with things you stopped using: apps you tried once, Homebrew formulae nothing needs, gigabytes of Xcode and package-manager caches, `node_modules` in projects you finished last year, and files in `~/Library` from apps you deleted long ago. Exorcist walks every room, puts it all in one list with the biggest first, and reads you exactly what it will do before it does anything.

A tiny, tired priest sits in the sidebar and reacts to what the app is doing. Everything else is black, white and grey, following the YBZ Design System.

<br />

## Highlights

<table>
  <tr>
    <td width="50%" valign="top">
      <h3>Everything, biggest first</h3>
      Apps, Homebrew, global npm packages, dev caches, system caches, leftovers of removed apps, project builds and unused images, in one list sorted by size.
    </td>
    <td width="50%" valign="top">
      <h3>Literal before it removes</h3>
      The confirm dialog lists every command that runs and every path that goes, in order, and says whether each goes to the Trash or is deleted for good.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Protected by default</h3>
      Your home, Documents, Desktop, Downloads, keys and system folders can never be removed, nor any folder that contains one.
    </td>
    <td width="50%" valign="top">
      <h3>Leftovers found for you</h3>
      Files in <code>~/Library</code> that no installed app or macOS seems to own, with launch agents always listed.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <h3>Your projects, too</h3>
      <code>node_modules</code>, Pods and build folders per project, and images no file in the project mentions. Mark the projects it should never touch.
    </td>
    <td width="50%" valign="top">
      <h3>Nothing in the background</h3>
      No helper, no login item, no schedule, and Exorcist itself makes no network requests. It scans when you open it and removes when you confirm.
    </td>
  </tr>
  <tr>
    <td colspan="2" valign="top">
      <h3>A priest with opinions</h3>
      He lights a lantern while it scans, sweats when you select a lot, chants while it removes, and puts the kettle on after.
    </td>
  </tr>
</table>

<br />

## Features

### What it finds
- **Apps, with their leftovers** in `/Applications`, `~/Applications` and `~/Documents/App`, from the App Store or installed by hand. Removing one takes its files in `~/Library` with it: support, caches, preferences, containers, saved state, launch agents. Apple's own apps are skipped unless they came from the App Store.
- **Homebrew formulae and casks.** Formulae you installed yourself (not the ones something else needs), removed with `brew uninstall`; casks with `brew uninstall --cask --zap`, which takes their settings and data too.
- **Global npm packages** from `npm ls -g`, removed with `npm uninstall -g`. `npm` and `corepack` are never offered, because removing them breaks npm itself.
- **Dev caches**, one row per tool: Xcode DerivedData and device support, Gradle, Metro, npm, yarn, pnpm and bun, pip and uv, CocoaPods, SwiftPM, Homebrew downloads, Android Studio, VS Code and Cursor, and, while Docker runs, its build cache and unused images (volumes are kept). All of it is rebuilt or downloaded again when needed.
- **Heavy cleanup**: every iOS simulator and runtime, Xcode Archives (to the Trash), Android emulator images and old SDKs, Go and Cargo module caches.
- **System caches**: the Trash, logs and crash reports, and what is left in `~/Library/Caches`. Caches for passwords, keychains, Mail, iCloud, Photos, Messages, Safari and backups are never listed.
- **Leftovers** in `~/Library` from apps you already removed. Small ones are hidden below a size you choose; launch agents are always listed.
- **Project builds** in your projects folder: `node_modules`, Pods, and Android and iOS build folders, one row per project. Restore them with `npm install` or `pod install`.
- **Unused images** in a project that no file in it mentions by name, moved to the Trash. This needs [ripgrep](https://github.com/BurntSushi/ripgrep) (`brew install ripgrep`); without it, or when a search fails, the project is skipped, never reported as unused.

### Before it removes
- **Every command and every path, first.** The confirm dialog lists exactly what runs and what goes, in the order it happens, monospaced and selectable. Nothing else is touched.
- **Trash or for good, said plainly.** Apps, leftovers, unused images and Xcode Archives go to the Trash, so you can put them back. Caches and project builds are deleted for good, after the tool's own clean command where there is one (`npm cache clean --force`, `uv cache clean`, `brew cleanup -s`, `go clean -cache -modcache`, `docker system prune -af`, `xcrun simctl delete all`, `pod deintegrate`).
- **Tools stopped first.** The Gradle daemon is stopped before its caches go, simulators are shut down before they are deleted, and an Android emulator that is running is never removed.
- **One at a time, with results.** Each item is removed in turn, and the finished dialog shows what ran, what was freed, and the tool's own error for anything that held on.
- **Hide what you want to keep.** A hidden item stays off the list on every scan until you unhide it in Settings.

### Settings
- **Projects folder**: where your projects live, used for project builds and unused images. Exorcist refuses a folder that is missing or too broad (`/`, your home, `/Users`, `/Applications`, `/System`, `/Library`).
- **Never touch these projects**: checked projects are never scanned or cleaned.
- **Hide leftovers smaller than** a size in megabytes (1 MB by default).
- **Hidden items**, each with Unhide.
- **Theme**: Dark, Light or Auto (follows macOS). Dark by default.

<br />

## Meet the priest

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/priest-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/media/priest-light.png" />
  <img src="docs/media/priest-dark.png" alt="The priest in his seven moods, left to right: idle with hands folded, scanning with a lantern, worried and sweating over his book, chanting with the book raised and a small cross, triumphant with a cup of tea, failed with his hat knocked askew, and resting with tea" width="100%" />
</picture>

He is drawn natively in SwiftUI, one shape in the text colour, and morphs between moods rather than swapping pictures. He is slow on purpose, pauses when he is off screen, and holds still under Reduce Motion. He is also the app icon.

| Mood | When | He says, for example |
|---|---|---|
| Idle | Nothing selected | *Point me at the haunted ones.* |
| Scanning | The list is filling in | *Lantern's lit. Checking the cellar.* |
| Worried | Something is selected, or you are confirming | *Those? You're sure?* |
| Ritual | Removing | *In nomine cache, begone.* |
| Triumphant | Space was freed | *Quieter already. Kettle's on.* |
| Failed | Something couldn't be removed | *Something held on.* |
| Resting | The scan found nothing | *Nothing left to cast out. Tea, then.* |

His lines are his character only. The confirm dialog never jokes: it is always the literal commands and paths.

<br />

## See it in action

<img src="docs/media/demo.gif" alt="A short sequence through Exorcist in the dark theme: the list filling in while it scans, the full list, four items selected, the confirm dialog with its commands and paths, Freed 5.4 GB, and the empty list with the priest resting" width="100%" />

<sub>Scan, pick, read the list, remove, tea. <a href="docs/media/demo.mp4">Watch it as MP4</a>.</sub>

<br /><br />

<table>
  <tr>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/media/scanning-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/media/scanning-light.png" />
        <img src="docs/media/scanning-dark.png" alt="Exorcist while scanning: the priest with his lantern, Walking the halls. 3 rooms left. 11 items so far, Still scanning: Caches, Leftovers, Unused images, and the items found so far, biggest first" width="100%" />
      </picture>
      <br /><b>Scanning.</b> The list fills in as each room is done.
    </td>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/media/selected-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/media/selected-light.png" />
        <img src="docs/media/selected-dark.png" alt="Four items checked in the list, the priest worried with Those? You're sure?, and a bar at the bottom with 4 selected · 24.2 GB, Clear and Remove selected" width="100%" />
      </picture>
      <br /><b>Selected.</b> Pick what goes; the bar keeps the total.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/media/confirm-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/media/confirm-light.png" />
        <img src="docs/media/confirm-dark.png" alt="The confirm dialog, Remove 3 items (5.4 GB)?: ledger-mobile runs pod deintegrate and deletes three build folders for good, Docker Desktop runs brew uninstall --cask --zap docker, and Discord's leftover folder is moved to the Trash" width="100%" />
      </picture>
      <br /><b>Confirm.</b> The commands that run and the paths that go, in order.
    </td>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/media/finished-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/media/finished-light.png" />
        <img src="docs/media/finished-dark.png" alt="The finished dialog, Freed 5.4 GB, The house is quieter: ledger-mobile, Docker Desktop and Discord each marked Removed with what ran, and the priest holding a cup of tea" width="100%" />
      </picture>
      <br /><b>Finished.</b> What ran, and what was freed.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/media/failed-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/media/failed-light.png" />
        <img src="docs/media/failed-dark.png" alt="The finished dialog after a partial failure, Freed 170 MB: eas-cli and ffmpeg removed, imagemagick failed with Homebrew's error that ghostscript still needs it, and the priest with his hat knocked askew" width="100%" />
      </picture>
      <br /><b>Something held on.</b> A failure shows the tool's own error; the rest carry on.
    </td>
    <td width="50%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/media/settings-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/media/settings-light.png" />
        <img src="docs/media/settings-dark.png" alt="Settings: the projects folder /Users/sample/Projects, five projects with client-archive checked as never touch, hide leftovers smaller than 1 MB, Zoom as a hidden item with Unhide, and the theme set to Dark, Light or Auto" width="100%" />
      </picture>
      <br /><b>Settings.</b> Projects folder, never-touch projects, leftover size, hidden items, theme.
    </td>
  </tr>
  <tr>
    <td colspan="2" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/media/empty-dark.png" />
        <source media="(prefers-color-scheme: light)" srcset="docs/media/empty-light.png" />
        <img src="docs/media/empty-dark.png" alt="Exorcist with an empty list: 0 B, The house is quiet, Nothing left to cast out with a Refresh button, and the priest resting with his tea" width="60%" />
      </picture>
      <br /><b>Nothing left to cast out.</b> Tea, then. Refresh when something moves back in.
    </td>
  </tr>
</table>

<sub>Screenshots and the demo are rendered from Exorcist's own views with sample data: a made-up Mac with the user <code>/Users/sample</code>, not a real one.</sub>

<br />

## Safety

Exorcist deletes real files, so it is built to refuse more than it allows.

- **Protected folders are refused.** `/`, `/Users`, `/System`, `/Library`, `/Applications`, `/private`, `/etc`, `/var`, `/usr`, `/bin`, `/sbin`, `/opt`, `/tmp`, `/Volumes`, `/opt/homebrew` and `/usr/local`; in your home, the home itself, `Documents`, `Desktop`, `Downloads`, `Library`, `Applications`, `.ssh`, `.gnupg`, `.aws`, `.config`, `.Trash` and the tool folders (`.gradle`, `.android`, `.m2`, `.npm`, `.cocoapods`, `Library/Developer/Xcode`). Nothing that is one of these, or contains one, can be removed, also after following symlinks in the folders above it. Removing a symlink removes the link, never what it points to.
- **Only what the scan found.** It can remove only items from the latest scan, and never a hidden one. Anything else is refused: "Not found. Refresh and try again."
- **Commands run directly.** Every command is its own program with its own arguments, never run through a shell, exactly as the confirm dialog shows it.
- **Nothing in the background.** It scans when you open it or click Refresh, and removes only when you confirm. No helper, no login item, no schedule. Quitting is refused while a removal runs, so nothing stops halfway.
- **No network requests of its own, nothing collected.** No account, no analytics, no update checks. Exorcist never connects to the internet itself; the tools it runs for you (such as `brew uninstall`) may. What it finds stays on your Mac.

The one permission it may ask for is to control **Finder**: apps owned by the system (some App Store apps) and items on other volumes are moved to the Trash through Finder, one path at a time.

<br />

## Install

macOS 14 or later, Apple silicon and Intel. One command downloads Exorcist, puts it in `~/Applications` and opens it:

```bash
curl -fL https://github.com/YassineBenZriouil/Exorcist/releases/latest/download/Exorcist.zip -o /tmp/Exorcist.zip \
  && mkdir -p ~/Applications && ditto -xk /tmp/Exorcist.zip ~/Applications && open ~/Applications/Exorcist.app
```

To check the download first, compare it with the release's checksum:

```bash
cd /tmp && curl -fLO https://github.com/YassineBenZriouil/Exorcist/releases/latest/download/Exorcist.zip.sha256 \
  && shasum -a 256 -c Exorcist.zip.sha256
```

Or download **[Exorcist.zip](https://github.com/YassineBenZriouil/Exorcist/releases/latest/download/Exorcist.zip)** in your browser. Exorcist is signed ad hoc and isn't notarized by Apple yet. Installed with the command above, it opens right away. From a browser download, unzip it, move it to Applications, open it once, then click **Open Anyway** in **System Settings › Privacy & Security**.

Or get it from the **[website](https://ybz-exorcist.vercel.app)**.

For **Unused images**, install ripgrep: `brew install ripgrep`. Everything else works without it.

<br />

## Build from source

### Prerequisites

- macOS 14 or later
- Xcode with Swift 5.10 or later (the priest's view uses SwiftUI's `@State`, whose macro plugin ships with Xcode)

### Set up

```bash
git clone https://github.com/YassineBenZriouil/Exorcist.git
cd Exorcist
```

There are no package dependencies and no configuration.

### Build

```bash
swift build                    # quick compile check
INSTALL=0 ./scripts/BUILD.sh   # builds build/Exorcist.app (release, ad-hoc signed) and stops
./scripts/BUILD.sh             # builds, replaces ~/Documents/App/Exorcist.app (or /Applications/Exorcist.app) and opens it
UNIVERSAL=1 ./scripts/BUILD.sh # adds Intel
```

`BUILD.sh` quits a running Exorcist before it replaces it. The app it opens is the real one: it scans your Mac and removes what you confirm.

### Check

```bash
./scripts/TEST.sh                        # all tests (Swift Testing)
./scripts/TEST.sh --filter SafetyTests   # one suite
```

`TEST.sh` adds the Swift Testing paths the Command Line Tools leave out. The tests run only on temporary folders with a fake tool runner; none of them touch your home or run a real cleaning tool.

Two flags are for development and never open a window:

```bash
build/Exorcist.app/Contents/MacOS/Exorcist --check            # scan only: counts, sizes and the safety rules; removes nothing
build/Exorcist.app/Contents/MacOS/Exorcist --snapshot <dir>   # renders every screen offscreen with sample data, dark and light
```

`--check` runs the real read-only tools (`brew info`, `npm ls`, `du` and so on) and checks that removing something it never listed is refused. `--snapshot` writes `main`, `selected`, `confirm`, `finished`, `failed`, `settings`, `empty`, `scanning` and `about`, each as `-dark.png` and `-light.png`; it is how the screenshots above are made.

### Release

```bash
./scripts/RELEASE.sh           # dist/Exorcist.zip (Apple silicon and Intel) and dist/Exorcist.zip.sha256
```

Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` first, then attach both files to a GitHub release under exactly those names: the install command and the website link to them. With `EXORCIST_IDENTITY` set to a Developer ID, the script signs for distribution; with `EXORCIST_NOTARY_PROFILE` too, it notarizes and staples.

<br />

## Configuration

Everything is set in **Settings** (⌘,). The files behind it:

| File | Holds |
|---|---|
| `~/Library/Application Support/Exorcist/settings.json` | `never_touch` (project names), `leftover_min_mb`, `hidden` (hidden items) |
| `~/.cleanpc_config` | The projects folder. Shared with an older clean script, so both read the same folder |
| `UserDefaults`, key `theme` | `dark`, `light` or `system` |

The files keep the names and keys of the earlier version of Exorcist, so settings carry over.

<br />

## Architecture

A SwiftPM package with three targets: `ExorcistCore`, the engine (scanning, safety rules and removal, with no UI, and the only tested code); the `Exorcist` app on top of it; and `ExorcistCoreTests`. The app and the engine meet in one contract, `Model.swift`: a `CleaningEngine` protocol with `scan`, `remove`, `loadSettings` and `saveSettings`.

- **Engine.** Everything it touches (home, system root, app folders, the tool runner) is injected, so tests point it at temporary folders. `LiveEngine` scans each group on its own, keeps the latest scan, and removes only from it: pre-commands first (best effort), then commands, then the paths that still exist go to the Trash or are deleted. Tools run with your login shell's `PATH`, each in its own process group, never through a shell. Sizes come from `du`.
- **App.** AppKit owns the window and menus; SwiftUI draws everything inside. One `AppModel` holds all state, and the views only read it and call its actions. Dialogs are in-window overlays, so the app and its snapshots draw the same thing. Every word the app says lives in `Voice.swift`.
- **Priest.** `PriestFigure` draws him as one alpha mask in a 100 × 100 space; `PriestPose` holds each mood as numbers, so a mood change is a 0.28 s morph. He animates at 30 fps at most and pauses off screen.
- **Snapshots.** `--snapshot` drives a real `AppModel` with a sample engine and renders the window offscreen at 1440 × 900, scale 2. The window is never shown.

### Project structure

```
Exorcist/
├── Package.swift
├── Sources/
│   ├── ExorcistCore/        # the engine
│   │   ├── Model.swift      # the app/engine contract
│   │   ├── LiveEngine.swift # latest scan, removal
│   │   ├── Scanner.swift    # installed apps and tools, caches
│   │   ├── Leftovers.swift  # ~/Library entries no app owns
│   │   ├── Projects.swift   # project builds, unused images
│   │   ├── Safety.swift     # protected paths, isSafe, Trash and delete
│   │   ├── SettingsStore.swift
│   │   ├── ToolRunner.swift # login-shell PATH, posix_spawn, timeouts
│   │   ├── SelfCheck.swift  # --check
│   │   └── FixtureEngine.swift
│   └── Exorcist/
│       ├── ExorcistApp.swift  # entry point and flags
│       ├── App/             # AppDelegate, AppModel, Voice
│       ├── Views/           # sidebar, list, confirm, settings, about
│       ├── Priest/          # figure, poses, moods, lines
│       ├── Snapshot/        # --snapshot
│       └── YBZ/             # YBZ Design System tokens and components
├── Tests/ExorcistCoreTests/
├── Resources/               # Info.plist, entitlements, AppIcon.icns
├── scripts/                 # BUILD.sh, TEST.sh, RELEASE.sh, MAKE-ICON.sh
└── docs/media/              # README images and demo
```

<br />

## Tech stack

- **Swift** with **SwiftUI** and **AppKit**, built with **SwiftPM** (tools 5.10), no package dependencies
- **macOS 14** or later, universal (Apple silicon and Intel)
- **Swift Testing** for `ExorcistCore`
- **SF Symbols** for icons
- **YBZ Design System** for the interface

<br />

## Roadmap

- [ ] Developer ID signing and notarized releases, so browser downloads open without **Open Anyway**
- [ ] More tools in Dev caches as they turn up

<br />

## Credits

No third-party code. Icons are SF Symbols. The look follows the YBZ Design System. ripgrep, Homebrew, npm, Docker, Xcode and the other tools named here belong to their owners; Exorcist only runs them.

<br />

## License

No open-source license has been chosen. **All rights reserved.** © Yassine Ben Zriouil. You're welcome to read the code; please ask before reusing it.

<br />

## Author

Made by **Yassine Ben Zriouil**: [ybz.vercel.app](https://ybz.vercel.app) · [GitHub @YassineBenZriouil](https://github.com/YassineBenZriouil)

---

<div align="center"><sub>Made with care by <a href="https://ybz.vercel.app">YBZ</a>.</sub></div>
