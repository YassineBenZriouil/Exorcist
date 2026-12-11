# CLAUDE.md

Guidance for Claude Code when working in this repository.

## What it is

Exorcist is a native macOS app that lists everything on the Mac you can uninstall or clean (installed apps and tools, caches, leftovers of removed apps, project build folders, unused images), biggest first, and removes what you pick. A tiny, tired priest in the sidebar reacts to what the app is doing.

- Swift with SwiftUI and AppKit, built with SwiftPM (`// swift-tools-version:5.10`). No Xcode project and no package dependencies.
- Minimum macOS 14 (`platforms: [.macOS(.v14)]`, `LSMinimumSystemVersion` 14.0).
- Three targets in `Package.swift`: `ExorcistCore` (scanning, safety rules and removal; no UI, the only tested code), the `Exorcist` executable on top of it, and `ExorcistCoreTests` (Swift Testing).
- Bundle id `com.ybz.exorcist`, version in `Resources/Info.plist` (`CFBundleShortVersionString`, `CFBundleVersion`). Old builds (the WebKit/Python app) were `local.exorcist`. The scanner skips both ids (`Scanner.selfBundleIDs`), and both are on the leftovers whitelist, so Exorcist never lists itself.
- The only entitlement is `com.apple.security.automation.apple-events` (`Resources/Exorcist.entitlements`): Finder moves root-owned apps to the Trash (`NSAppleEventsUsageDescription` in `Info.plist`).

## SAFETY: this app deletes real files

`LiveEngine` moves things to the Trash, deletes them for good, and runs `brew uninstall`, `npm uninstall -g`, `xcrun simctl delete all`, `docker system prune`, `uv cache clean`, `pkill -f GradleDaemon`, `pkill -f chroma-mcp` and more on the real Mac.

- **Never open the app window, and never call `LiveEngine.remove`, while developing.** The plain app (`swift run Exorcist`, `build/Exorcist.app`, the installed copy) uses `LiveEngine` against the user's real home.
- UI checks use `--snapshot <dir>`: offscreen, `FixtureEngine` sample data only, never shows a window, never takes focus, no Dock icon (`.prohibited` activation policy). This is the default way to look at the UI.
- `EXORCIST_FIXTURES=1` or `--fixtures` swaps in `FixtureEngine` (sample data, never touches the disk), but it still opens a real window that activates and takes focus. Use it only when the user asks for an interactive run.
- `--check` (`SelfCheck`) is scan-only: it scans every group with `LiveEngine`, prints counts and sizes, checks the safety rules, and asks to remove `app:/System/Applications/Calculator.app`, which must be refused because it was never listed. It removes nothing, but it does run the real read-only tools (`brew info`, `npm ls`, `lsregister -dump`, `du`, `docker info`, `rg`).
- Any unknown `--flag` exits with code 64 instead of falling through to the real app (`ExorcistApp.swift`). Keep it that way.
- Tests run only on temp folders (`TempDir`) with `FakeRunner` and `testEnvironment(_:)`, where every root (home, system root, Android SDK, temp) is inside the temp folder. The only real tool they run is `/usr/bin/du` on those folders. Keep it that way: never a test that points at the real home or runs a real tool.
- **Removal only of items from the latest scan.** `LiveEngine` keeps `seen` (the latest scan per group); `remove(id)` refuses anything else ("Not found. Refresh and try again."), refuses an item already being removed, and drops an item from `seen` once removed. Hidden items are never listed, so never removable.
- **Protected paths** (`Safety`): `/`, `/Users`, `/System`, `/Library`, `/Applications`, `/private`, `/etc`, `/var`, `/usr`, `/bin`, `/sbin`, `/opt`, `/tmp`, `/Volumes`, `/opt/homebrew`, `/usr/local`, and in the home (the injected one and the real `NSHomeDirectory()`, which stays protected even in tests) the home itself, `Documents`, `Desktop`, `Downloads`, `Library`, `.ssh`, `.gnupg`, `.aws`, `.config`, `.gradle`, `.gradle/wrapper`, `.android`, `.m2`, `.npm`, `.cocoapods`, `Library/Developer/Xcode`, `Applications`, `Documents/App`, `.Trash`. Symlinked forms are resolved too (`/tmp` → `/private/tmp`).
- **`isSafe(path)`**: absolute, no `.` or `..` components, not a protected path and not a folder that contains one, also after resolving symlinks in the parent folders; comparison is case-insensitive and Unicode-normalised. The last component is never followed: removing a symlink removes the link. Both `Remover.delete` and `Remover.trash` check every path.
- `~/Library/Caches` entries matching `Scanner.protectedCachePrefixes` (keychain, iCloud, Mail, Messages, Photos, Safari, password managers, backups, licences, credentials) are never listed. Android emulator removal is refused while `qemu-system` runs. `npm` and `corepack` are never offered for uninstall.
- Pre-commands (`CleanItem.preCommands`) are best effort and run first: `pkill -f GradleDaemon` and `gradle --stop` before Gradle caches, `pkill -f chroma-mcp` before `uv cache clean` (claude-mem's chroma-mcp holds the uv cache lock), `watchman watch-del-all` before Metro temp, `xcrun simctl shutdown all` before deleting simulators. Their failure never fails the removal; a failing `commands` entry does.
- Changing a safety rule needs a test in `EngineTests.swift` and a matching check in `SelfCheck` when it is a protected-path rule.

## Commands

- `swift build`: the quick compile check.
- `./scripts/TEST.sh`: all tests. It adds the Swift Testing plugin, framework and library paths the Command Line Tools leave out, and passes extra arguments to `swift test`. Filter by Swift type and function name: `./scripts/TEST.sh --filter SafetyTests` or `--filter "EngineTests/refusesItemsNotFromTheLatestScan"`.
- `INSTALL=0 ./scripts/BUILD.sh`: builds `build/Exorcist.app` (release, ad-hoc signed, hardened runtime, `Resources/Exorcist.entitlements`) and stops. Use this one.
- `./scripts/BUILD.sh`: the same, then quits the running Exorcist, replaces `~/Documents/App/Exorcist.app` (where the user keeps every app they run; `/Applications` when that folder doesn't exist), removes an old `/Applications/Exorcist.app` only if its bundle id is `local.exorcist`, and **opens the installed app. This restarts the user's app, which runs the live engine.** Only when the user asks to install. `UNIVERSAL=1` adds Intel; CI never installs.
- `./scripts/RELEASE.sh`: universal build into `dist/Exorcist.zip` plus `dist/Exorcist.zip.sha256`. With `EXORCIST_IDENTITY` (Developer ID) it signs for distribution; with `EXORCIST_NOTARY_PROFILE` too it notarizes and staples. It prints the binary's architectures and minimum macOS. The asset names are fixed: never rename them.
- `./scripts/MAKE-ICON.sh`: redraws the app icon (see below).
- `Exorcist --snapshot <dir>`: renders the UI offscreen (see Snapshot mode). `Exorcist --check`: the scan-only self-check.
- CI (`.github/workflows/build.yml`) runs `TEST.sh` and `INSTALL=0 BUILD.sh` on `macos-26` for pushes to `main`, `v*` tags and pull requests, and uploads the zipped app as an artifact.

Gates before a commit: `swift build` with 0 warnings and `./scripts/TEST.sh` passing. Every change to `ExorcistCore` comes with tests. UI changes are checked with `--snapshot`, never by opening the app.

## Architecture

### The contract (`ExorcistCore/Model.swift`)

The app and the engine are written against `Model.swift`: `GroupKey` (`installed`, `caches`, `leftovers`, `projects`, `images`, in display order), `Source` (the filter chips), `RemovalMethod` (`trash` or `delete`), `Command` (argv plus optional cwd, never through a shell; `display` is the shell-quoted form the confirm dialog shows), `CleanItem`, `Settings`, `RemovalResult`, `SettingsError`, the `CleaningEngine` protocol (`scan`, `remove`, `loadSettings`, `saveSettings`, `projectNames`) and `Engines.make` (fixtures when `EXORCIST_FIXTURES=1` or `--fixtures`, otherwise `LiveEngine`). **Additive changes only**; anything else is agreed first.

### Engine (`Sources/ExorcistCore/`)

- `EngineEnvironment`: everything the engine touches is injected: `home`, `systemRoot` (prefix for `/Applications`, `/System`, `/usr`…), `appDirectories` (`/Applications`, `~/Applications`, `~/Documents/App`), Android SDK and temp overrides, and the `ToolRunner`. `.live()` is the real Mac.
- `ToolRunner`: `ProcessRunner.login` takes PATH and the rest of the environment from `zsh -ilc` once, on first use (`LoginShell`, with Homebrew and system folders appended when missing), because a GUI app gets launchd's minimal PATH. Commands are spawned with `posix_spawn` in their own process group, stdin from `/dev/null`, never through a shell; 127 means not found, 124 timed out (default timeout 1800 s).
- `LiveEngine` (actor): scans each group on its own (`Scanner`), filters hidden items, records `seen`; `remove` runs `Removal`: block check, pre-commands, commands (output trimmed to 1500 characters into the log), then the paths that still exist go to the Trash or are deleted. Blocking work runs off the concurrency pool (`background`).
- `Scanner.swift`: installed (Homebrew leaves and casks, global npm, `.app` bundles plus their `~/Library` leftovers by bundle id or name; casks' apps are listed only under Homebrew; Apple apps not from the App Store are skipped) and caches (one row per tool: Gradle, Xcode, simulators, Metro, npm/yarn/pnpm/bun, CocoaPods, pip/uv, SwiftPM, Homebrew, Android Studio, editors, Trash, logs, Go/Cargo, Android SDK, Docker if running, then whatever is left in `~/Library/Caches`). Sizes come from `du -skx`.
- `Leftovers.swift`: `~/Library` entries no installed app or macOS seems to own (from an `lsregister -dump`, app folders, system frameworks and binaries, launch agents), minus a whitelist of tools and Apple names. LaunchAgents are always listed; other entries only above `leftoverMinimumMB`.
- `Projects.swift`: project build junk (`node_modules`, Pods, Android and iOS build folders; `pod deintegrate` when Pods are present) and unused images (found with `rg`; a failed search skips the project, it never means "unused"), in the projects folder minus never-touch names.
- `Safety.swift`: `Safety.isSafe` and `Remover`. Trashing renames into `~/.Trash` with a unique name (`a.png`, `a 1.png`…); on `EACCES`, `EPERM` or `EXDEV` (root-owned App Store apps, other volumes) it falls back to Finder through `osascript`, one path at a time. Deleting keeps going past errors and reports every path still there.
- `SettingsStore`: the same files and JSON keys as the old Python app, so settings carry over. `~/Library/Application Support/Exorcist/settings.json` holds `never_touch`, `leftover_min_mb` (clamped 0…100000) and `hidden` (id → name). The projects folder lives in `~/.cleanpc_config`, shared with the user's old clean script; it is only validated and written when it changed, and refused when missing or too broad (`/`, home, `/Users`, `/Applications`, `/System`, `/Library`).
- `FixtureEngine` (actor): sample data under `/Users/sample`, with a per-group scan delay (0 for snapshots); never reads or writes the disk. `SelfCheck`: `--check`. `FileSystem.swift`: `FS` path helpers, glob and `du`.

### App (`Sources/Exorcist/`)

- `ExorcistApp.swift`: the entry point; reads `--check`, `--snapshot`, `--fixtures` before touching AppKit.
- `App/AppDelegate`: AppKit owns the window (1100 × 720, minimum 760 × 520, frame autosave, transparent full-height titlebar) and the menus (About, Settings ⌘,, Edit, View › Refresh ⌘R, Window); SwiftUI draws everything inside. The window subtitle mirrors `model.status`. Quitting or closing is refused (beep) while a removal runs.
- `App/AppModel` (`ObservableObject`, `@MainActor`): all state, `@Published`: items, scanning groups, `hasScanned`, filter, search, selection, `overlay`, the `RemovalSession` (confirming → running → finished, one item at a time), `afterglow`, `notice`, `theme`. Views only read it and call its actions. `refresh` scans every group at once and fills the list as each finishes; a generation counter stops a late scan overwriting a newer one. `SettingsDraft` holds the Settings dialog's edits until Save.
- **Mood** (`AppModel.mood`), in priority order: `ritual` while removing, then the afterglow (`triumphant` for 6 s after a batch that freed space, `failed` until the next action), `worried` when confirming or something is selected, `scanning`, `resting` when a finished scan found nothing, else `idle`. `lineSeed` changes with each mood so the priest doesn't repeat himself.
- `App/Voice.swift`: every word the app says that isn't a button label (status, empty and loading states, confirm and progress titles, settings help, About). New copy goes here.
- Dialogs (confirm, settings, about) are in-window overlays on a scrim (`RootView`'s `DialogLayer`), not sheets, so the app and its snapshots draw the same thing.
- Theme: Dark, Light or Auto, stored in `UserDefaults` under `"theme"` (`dark` | `light` | `system`), default dark; applied to `NSApp.appearance` at once.
- `Views/`: `RootView`, `SidebarView` (priest, his line, source filters with sizes, version), `MainPane` (header, search, list, selection bar), `ConfirmDialog`, `SettingsDialog.swift` (`SettingsDialog` and `AboutDialog`).

### Priest (`Sources/Exorcist/Priest/`)

- The app uses only `PriestMood`, `PriestView(mood:size:)` and `PriestLines.line(for:seed:)` (`PriestMood.swift` is that contract). Moods: `idle`, `scanning`, `worried`, `ritual`, `triumphant`, `failed`, `resting`.
- `PriestFigure` draws him natively as one alpha mask in a 100 × 100 design space, filled with the foreground style (the text colour in dark and light); features are holes. `PriestPose` holds each mood's pose as numbers, so a mood change is a 0.28 s morph, not a swap. `PriestGallery` is a design tool, unused by the app.
- Animation budget: `TimelineView` at most 30 fps, paused when off screen; slow on purpose. Under Reduce Motion he holds a still pose per mood and mood changes are a plain cross-fade.
- Each mood has its accessibility label in `PriestView.label(for:)`; lines are at most 48 characters.
- Keep his identity stable: the same drawing is the app icon, so a change to his look changes the icon too.

### Snapshot mode

`Exorcist --snapshot <dir>` (`Snapshot/Snapshot.swift`) drives a real `AppModel` through the same actions the app uses, with `SampleEngine` (a `FixtureEngine` wrapper with no delay that can be empty, fail chosen ids, or keep groups scanning), and renders `RootView` at 1440 × 900 points, scale 2, into a borderless window that is never ordered front. Output: `<screen>-<theme>.png` for screens `main`, `selected`, `confirm`, `finished`, `settings`, `empty`, `scanning`, `failed`, `about` and themes `dark`, `light` (18 files). `isSnapshot` turns off UserDefaults writes, the afterglow timer and line variety.

## UI rules

- The look is the **YBZ Design System** (`~/Documents/Pro/YBZ-Design-System`, its `DESIGN.md`), the source of truth. Draw only with the tokens and components in `YBZ/YBZ.swift`: `YBZ.Palette`, `YBZ.TextRole` (`.ybzText`), `YBZ.Radius`, `YBZ.Space`, `YBZ.Size`, `YBZ.Opacity`, `YBZ.Timing`, and `ybzCard`, `ybzWell`, `ybzField`, `YBZButtonStyle` (`.ybzPrimary`, `.ybzGhost`, `.ybzDestructive`, `.ybzIcon`, `.ybzLink`), `YBZBadge`, `YBZDivider`, `YBZProgressBar`, `YBZCheckboxStyle` (`.ybzCheckbox`), `YBZSegmentedPicker`, `YBZKeyHint`. Never a one-off colour, font size, radius or duration.
- Monochrome: black, white and grey, flat luminance-stepped surfaces. `#ff3b30` (`YBZ.Palette.error`) only for destructive actions and errors, and outlined, never filled. Sources are words in badges, never hues.
- One primary button per context; everything else ghost. Presses only dim, never scale. No shadows or glows.
- State changes take 300 ms at most (`YBZ.Timing`), with Reduce Motion respected (`YBZ.Timing.reduced`).
- Two to five short options use `YBZSegmentedPicker`, never `.pickerStyle(.segmented)`.
- No `@State` in app views: SwiftUI's `@State` is a macro in current SDKs and its plugin ships only with Xcode, so the app uses `ObservableObject`: `@ObservedObject` for the model, `@StateObject` + `YBZHover` for hover, `@Binding` and `@FocusState` where needed. **The exception is `Priest/PriestView.swift`**, which keeps its animation state (`shown`, `from`, `changedAt`, `onScreen`) in `@State`; it builds here because Xcode is installed. The comment in `YBZ.swift` saying the package uses no `@State` anywhere is not true for that file.
- Voice: dry, deadpan, short, exorcism vocabulary; sentence case, no emoji, no exclamation marks, British spelling, " · " between facts. The confirm dialog is always literal (the exact commands and paths, monospaced and selectable, in the order they run); no jokes in any list.

## App icon

`scripts/MAKE-ICON.swift` draws the icon (a flat black body on the macOS icon grid with the priest's bust in white) using the app's own `Sources/Exorcist/Priest/*.swift`. `./scripts/MAKE-ICON.sh` compiles them together, renders 1024 px and writes `Resources/AppIcon.icns` and `Resources/icon-1024.png`. Change the icon only through the script.

## Release and website

- GitHub releases carry two assets with fixed names: **`Exorcist.zip`** and **`Exorcist.zip.sha256`**. Download links point at them; never rename them. To release: bump both versions in `Resources/Info.plist`, run `./scripts/RELEASE.sh`, attach both files from `dist/` (gitignored).
- The landing page is its own private repo, `Exorcist-Landing`, deployed at https://ybz-exorcist.vercel.app. There is no website in this repo.

## File map

| Path | What |
|---|---|
| `Package.swift` | Targets `ExorcistCore`, `Exorcist`, `ExorcistCoreTests`; macOS 14 |
| `Sources/ExorcistCore/Model.swift` | The app/engine contract |
| `Sources/ExorcistCore/EngineEnvironment.swift` | Injected roots and runner |
| `Sources/ExorcistCore/LiveEngine.swift` | Real engine, `seen`, `Removal` |
| `Sources/ExorcistCore/Scanner.swift` | Installed and caches scans |
| `Sources/ExorcistCore/Leftovers.swift` | Ownerless `~/Library` entries |
| `Sources/ExorcistCore/Projects.swift` | Project builds and unused images |
| `Sources/ExorcistCore/Safety.swift` | Protected paths, `isSafe`, `Remover` (trash, delete, Finder) |
| `Sources/ExorcistCore/SettingsStore.swift` | `settings.json` and `~/.cleanpc_config` |
| `Sources/ExorcistCore/ToolRunner.swift` | `ProcessRunner`, `LoginShell`, `Spawn` |
| `Sources/ExorcistCore/FileSystem.swift` | `FS` helpers, glob, `du` |
| `Sources/ExorcistCore/SelfCheck.swift` | `--check` |
| `Sources/ExorcistCore/FixtureEngine.swift` | Sample data, never touches disk |
| `Sources/Exorcist/ExorcistApp.swift` | Entry point and flags |
| `Sources/Exorcist/App/AppDelegate.swift` | Window and menus |
| `Sources/Exorcist/App/AppModel.swift` | State, mood, removal session, theme, `SettingsDraft` |
| `Sources/Exorcist/App/Voice.swift` | All copy, `Bytes.format` |
| `Sources/Exorcist/YBZ/YBZ.swift` | YBZ tokens and components |
| `Sources/Exorcist/Views/` | `RootView`, `SidebarView`, `MainPane`, `ConfirmDialog`, `SettingsDialog` |
| `Sources/Exorcist/Priest/` | `PriestMood`, `PriestView`, `PriestFigure`, `PriestPose`, `PriestLines`, `PriestGallery` |
| `Sources/Exorcist/Snapshot/Snapshot.swift` | `--snapshot`, `SampleEngine` |
| `Tests/ExorcistCoreTests/` | `Support.swift` (`TempDir`, `FakeRunner`), `EngineTests.swift`, `ContractTests.swift` |
| `scripts/` | `BUILD.sh`, `TEST.sh`, `RELEASE.sh`, `MAKE-ICON.sh`, `MAKE-ICON.swift` |
| `Resources/` | `Info.plist`, `Exorcist.entitlements`, `AppIcon.icns`, `icon-1024.png` |
| `.github/workflows/build.yml` | CI |

## Rules

- Swift only. No new third-party dependencies.
- Work directly on `main`. Never create branches or worktrees.
- Commit messages never mention Claude or AI, and never include a `Co-Authored-By` trailer.
- Never put the user's email address anywhere: code, docs, commits or scripts. The author is Yassine Ben Zriouil.
- No GitHub or repo links in the app UI; credit links go only to https://ybz.vercel.app (`Voice.creditURL`).
- Markdown filenames are uppercase (`README.md`, `CLAUDE.md`).
- Never a window that steals focus during development or captures: use `--snapshot`.
