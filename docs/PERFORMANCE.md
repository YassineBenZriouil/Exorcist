# PERFORMANCE

How to make a React Native app (New Architecture, Hermes) start faster, scroll smoother and weigh
less, and prove it. A method plus a checklist of what to look for, each with how to find it, how
to fix it and what it costs.

> Drop this file in `docs/PERFORMANCE.md`. Turn the checklist into the project's plan: for each
> item note what you found (file:line), and track it in the table at the end.

---

## 0. Measure first

No number, no claim. A change is kept only if it moves its metric.

- **Release builds only.** A debug build runs unoptimised JS from Metro (a blank splash alone can
  last ~9 s); its numbers mean nothing.
- **Two devices**: a low-end Android and an iPhone. Take each number 5 times and keep the median.
- Write the baseline down **before** the first change, from the commit before it.

| Metric                                  | How                                                                     |
| --------------------------------------- | ----------------------------------------------------------------------- |
| **Time to first screen** (cold start)   | screen recording, count frames from the icon tap to the first real screen |
| Android cold start                      | `adb shell am start -W <applicationId>/.MainActivity` → `TotalTime`     |
| JS bundle size                          | `npx react-native bundle --platform android --dev false --minify true --entry-file index.js --bundle-output /tmp/a.js --assets-dest /tmp/assets` |
| Bundled image assets                    | size of `--assets-dest` from the same command                           |
| Download size                           | Play Console / App Store Connect size report (or the AAB / IPA size)    |
| Scroll smoothness                       | Perf Monitor (UI + JS FPS) during a fast fling on the main list          |
| Screen open time                        | tap → real content (not skeleton) visible, on the heaviest screens      |
| Memory                                  | Android Studio profiler / Xcode memory gauge after scrolling 50 items   |

Don't promise a percentage until it's measured. Size cuts can be measured at once; startup and
scrolling only on devices.

---

## 1. Launch

What happens on a cold start: the OS starts the app → the native launch screen (bootsplash) shows
→ Hermes loads the bundle and runs **everything the entry file imports** → React draws its first
frame → the animated splash (if any) plays → the first screen. Every item below shortens one step.

### 1.1 How long does the splash play?

An animated splash shown on every launch is a fixed cost, whatever the boot does. Real duration =
`op / fr / speed` + fades (126 frames at 60 fps at `speed` 0.5 = 4.2 s, + 0.7 s of fades). Trim
its end (`op` just past the last keyframe); how it should play is `CLAUDE.md` → *Splash and
icons*. *Design call; JS only.*

### 1.2 Draw the splash before loading the app

Register a tiny root whose first frame is the splash alone, and load the app right after it, behind
the playing animation:

```tsx
// src/Root.tsx (index.js: AppRegistry.registerComponent(appName, () => Root))
const Root = () => {
    const [App, setApp] = useState<React.ComponentType | null>(null);
    useEffect(() => {
        const load = setTimeout(() => {
            require('@/locales/i18n'); // i18next before any module calls t()
            setApp(() => require('../App').default);
        }, 0);
        return () => clearTimeout(load);
    }, []);
    return (
        <>
            {App && <App />}
            <AnimatedSplash />
        </>
    );
};
```

If a CodePush install shows a progress screen, give the splash a way to be dismissed at once.
*JS only, CodePush-able.*

### 1.3 Start background services after the first frames

Sockets, push SDKs, crash reporting: nothing needed to draw the first screen. Start them in a
`requestIdleCallback(fn, { timeout: 2000 })`. Metro's default `inlineRequires` means their
libraries are only loaded then too. (RN defines `requestIdleCallback` at runtime but its types may
not; declare it in a `globals.d.ts`.) *JS only.*

### 1.4 Load screens on first open

A routes file that imports every screen at the top runs all of their module code before the first
screen. Give each route `getComponent: () => require('@/modules/X').default` instead of
`component`. *JS only: measure it; Hermes bytecode already makes evaluation cheap.*

### 1.5 Never block boot on the network

Check the boot path against `CLAUDE.md` → *Session*: boot on the persisted user (MMKV is
synchronous); only a token with no cached user may wait.

### 1.6 Options with a bigger cost

- **The logo on the native launch screen** (bootsplash generated from the splash animation's first
  frame): the brand shows the instant the icon is tapped. Perceived speed only; *design call, store
  build.*
- **Android Baseline Profile** (`androidx.profileinstaller` + a Macrobenchmark-generated profile):
  Android precompiles the startup code instead of interpreting it on the first launches. *New
  dependency, store build.*
- **Loading a Lottie natively by name** instead of importing its JSON: saves parsing it in JS, but
  only works in binaries built after the change: an older binary has no file and the animation
  fails. Ship it only with a store build everyone installs, and keep the JSON as the
  `onAnimationFailure` fallback.

---

## 2. Size

### 2.1 Native libraries nothing uses

List every dependency never imported in `src/`, `index.js`, `App.tsx`:

```bash
for d in $(node -e "console.log(Object.keys(require('./package.json').dependencies).join(' '))"); do
  n=$(grep -rlE "from '$d(/[^']*)?'|require\('$d" src index.js App.tsx 2>/dev/null | wc -l | tr -d ' ')
  [ "$n" = 0 ] && echo "UNUSED $d"
done
```

Before removing one, check it isn't required by a kept library (`npm ls <name>`): e.g.
`react-native-screens` (native-stack), `react-native-nitro-modules` (MMKV v4),
`react-native-webview` (YouTube players), `masked-view` (react-navigation's optional peer). Remove
its native wiring too (Podfile lines, `AppDelegate` setup, manifest meta-data, Info.plist keys,
env keys nobody reads). Keep iOS purpose strings that another linked SDK still needs. *Approval,
`pod install`, store build.*

### 2.2 Android release builds

Check the release type matches `CLAUDE.md` → *Android*: R8 with its keep rules, and ARM-only CPU
types (x86 / x86_64 are emulator-only).

### 2.3 Images bigger than they are drawn

Every image is decoded at full size in memory (1442×692×4 ≈ 4 MB for one logo). For each bundled
image, find where it's drawn and how big; resize to **3× the drawn size**, compress, and use JPEG
for opaque photos. Same file name = no code change. `sips -Z <px> file.png` (macOS) does it. An
image nothing imports isn't bundled: leave it (it may be the source art for app icons).

---

## 3. Runtime

### 3.1 Long lists

- Every list that can grow is a **FlashList**, never a `ScrollView` + `.map`. Tabs and toolbars
  above it go in `ListHeaderComponent`; skeletons and empty states stay in a plain view.
- **Rows are `React.memo`** and receive **stable props**: one module-level callback taking the
  item's id (`onPress={openListing}`), never an inline arrow; no inline objects.
- **Each row reads its own state** from the store (a heart reads `isFavorite(id)`); never pass a
  shared list through `renderItem` / `extraData`, or one tap re-renders every row.
- Heavy rows mount only what's visible: a photo pager mounts the shown photo and its neighbours,
  the rest are empty views of the same width.
- Animated rows: `docs/ANIMATE-THIS.md` → *Lists and repeated items*.

### 3.2 The React Compiler

`babel-plugin-react-compiler`, **first** in `babel.config.js` (`CLAUDE.md` → *RN 0.86+ traps*),
memoizes components automatically. It needs every hook named `use…` (`CLAUDE.md` → *Naming*).
It grows the JS bundle a little (~2%). If a screen misbehaves, remove the plugin to compare.
*Dev dependency, CodePush-able.*

### 3.3 Work per navigation

Look at `NavigationContainer.onStateChange` and `useNavigate`: anything there runs on every tab tap
and every back. Throttle it (e.g. the settings refresh from `CLAUDE.md` → *Session*, at most every
30 s; boot, foreground and reconnect stay immediate).

### 3.4 Dev knobs in release

Every dev-only value is `__DEV__ ? x : 0` (skeleton timing: `Latency` in `docs/SKELETONING.md`;
logging: `CLAUDE.md` → *Code*). Grep for others.

### 3.5 Data

- A **no-cache** policy (`staleTime: 0`, `gcTime: 0`, `refetchOnMount: 'always'`) re-downloads
  every screen's data and shows skeletons on every open. If it's the house rule, the code keeps
  it (`CLAUDE.md` → *Data fetching*). A short `staleTime` on read-only catalogue data is the
  largest gain on screen open time, so raise it as a *product call*; never add it yourself.
- Lists from the backend are paged (`CLAUDE.md` → *Data fetching*, ~20 per page,
  `useInfiniteQuery`), with thumbnails sized for the card, never full photos.

---

## 4. What not to do

- No animation of `width` / `height` / layout per frame (`docs/ANIMATE-THIS.md`).
- Never measure in debug, never claim a gain that wasn't measured.
- The house rules in `CLAUDE.md` still apply (approval for dependencies, native blur only).

---

## 5. Tracking (copy into the project's plan)

| #   | Item | Found at (file:line) | Decision needed | Ships via   | Expected impact | Status |
| --- | ---- | -------------------- | --------------- | ----------- | --------------- | ------ |
|     |      |                      |                 |             |                 |        |

### Baseline and results

| Metric                       | Baseline Android | Baseline iOS | After Android | After iOS |
| ---------------------------- | ---------------- | ------------ | ------------- | --------- |
| Time to first screen         |                  |              |               |           |
| Android cold start TotalTime |                  | n/a          |               | n/a       |
| JS bundle size               |                  |              |               |           |
| Bundled image assets         |                  |              |               |           |
| Download size                |                  |              |               |           |
| Main list frames under 55 FPS |                 |              |               |           |
| Heaviest screen open time    |                  |              |               |           |
| Memory on the main list      |                  |              |               |           |
