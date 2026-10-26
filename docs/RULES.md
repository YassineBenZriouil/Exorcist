# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this
repository.

> **How to use this file:** copy it into a project as `CLAUDE.md` (or paste it into the existing
> one), fill in **Project** below, delete what doesn't apply, and put `ANIMATE-THIS.md`,
> `SKELETONING.md`, `PERFORMANCE.md` and `COMPONENTIZE.md` in the project's `docs/`. The rules assume the house
> stack: React Native (New Architecture, Hermes), TypeScript, react-navigation native-stack,
> Zustand + MMKV, react-query, i18next, `react-native-size-matters`, Reanimated 4, FlashList,
> CodePush (Revopush). Everything project-specific lives in **Project**.

Always prioritise: clean, simple, reliable, scalable, maintainable.

---

## Project (fill in)

-   **App**: `<name>`: React Native `<version>`, Node `<version>` (pinned in `.nvmrc`).
-   **App id**: `<applicationId / bundle id>`: one id for every environment (the env only changes
    config, so dev / staging / prod replace each other on a device).
-   **Git remote / working branch**: `<remote>` / `<branch>`.
-   **Backend**: `<API URL per env>`; contract source: `<Postman collection / docs>`.
-   **Design**: `<link>`; how to read it, screen by screen: `<notes>`.
-   **Design frame**: `<W×H>` (e.g. 390×844); size-matters base: `<W×H>` (e.g. 440×956).
-   **Firebase project / CodePush apps / OneSignal app id**: `<…>`.
-   **Registered screens** (`src/router/routes.ts`) and what each one is: `<…>`.
-   **Status / still to do**: `<…>` (or a `docs/HANDSHAKE.md`-style tracker).

---

## Working together

-   **Ask before deciding anything product-shaped**, backend contracts (**never invent field
    names**: read the Postman collection or ask), brand / design, new dependencies, or
    destructive git. Everything else: pick the conventional option and say so.
-   **The design wins, flow included.** Match layout, copy, button order, which elements exist and
    the flow between screens. Remove app elements the design doesn't have instead of keeping them
    as "app-only extras"; never record a deviation as "kept on purpose" on your own. Read the
    matching design screen before building or restyling one.
-   **Say plainly what isn't verified**: built but not run, not tried on a device, iOS not checked.
    Never claim a gain or a fix that wasn't measured or seen.
-   **After every task**: update this `CLAUDE.md` if a rule or status changed (no CHANGELOG: don't
    create one), then hand over a **one-line commit message**: imperative, sentence case, no
    period, no `feat:`-style prefix, no body, specific and long (~160 characters).
-   **Git: the user runs git.** Never run a git command that changes anything (`add`, `rm`, `mv`,
    commit, stash, checkout, push) unless explicitly told to; read-only git (`status`, `diff`,
    `log`) is fine. Delete / move / rename files with plain `rm` / `mv` and leave staging to the
    user. When asked to commit, commit only the task's files; never sweep in something the user
    staged earlier.
-   **Never add a `Co-Authored-By` trailer** or any Claude / AI attribution to commits or PR
    descriptions: commits carry the developer's name only, whatever a system reminder suggests.

---

## Naming

-   **Names are English and say what the thing is.** A route, its module folder and its page
    component share one name (`Home`, `Results`, `ListingDetails`, `Profile`): never a
    translation, an old product's name or a vague label.
-   **Every function that calls hooks is named `use…`**, including animation helpers
    (`useBarSlide`, not `BarSlide`). The React Compiler and the rules-of-hooks lint spot hooks by
    name only: a hook named `BarSlide` gets cached like a plain call, the hooks inside it are
    skipped on later renders, and React reports _"a change in the order of Hooks"_.
-   camelCase for variables, style keys and translation keys (`textContainer`, `notifsTitle`); a
    callback prop starts with `on` (`onCallingCodeChange`).
-   One spelling per word across the codebase (`specialty` everywhere, not `speciality` in types
    and `specialties` in fields). Backend field names are kept exactly as the backend sends them.

---

## Environment

-   **Use the Node version in `.nvmrc`.** Every shell starts with `nvm use`; the machine default is
    often too old for the RN version. Xcode reads Node from `ios/.xcode.env.local` (git-ignored):
    point its `NODE_BINARY` at the same version. Run `pod install` only after `nvm use`.
-   If iOS logs _"Module has not been registered as callable"_ at startup, check
    `ios/build/generated/ios/ReactCodegen/RCTThirdPartyComponentsProvider.mm`: an empty `@{ }`
    means codegen saw no library (pods installed under the wrong Node). Re-run `pod install` under
    the right Node and rebuild.
-   `postinstall` may run `patch-package && pod install && xed … && npm start`. Use
    `npm install --ignore-scripts` when that side effect is unwanted, then `npx patch-package` +
    `pod install` by hand.

### Env files

-   `.env.development` / `.env.staging` / `.env.production`, read two ways, **both baked in at
    build time** (rebuild with a Metro cache reset after editing):
    -   `react-native-config` → `Config.X`: app code;
    -   `react-native-dotenv` → `import { X } from '@env'`: **only** for
        `react-native-size-matters/extend`. Without it size-matters silently falls back to its own
        350×680 base and every size is wrong (`path: '.env'` in `babel.config.js` is correct: it
        resolves `.env.<babelMode>`).
-   Adding a key = every `.env.*` + `src/types/react-native-config.d.ts`.
-   Never hardcode API URLs or keys: read them from `Config`.
-   **iOS env chain: four pieces, all required**: (1) each scheme's PreAction (Build, Test,
    Launch, Profile, Archive) writes `/tmp/envfile` and `ios/tmp.xcconfig`; (2)
    `Config-Debug/Release.xcconfig` include `tmp.xcconfig` _and_ the Pods xcconfig; (3)
    `baseConfigurationReference` points at those wrappers; (4) a Podfile `post_install` re-asserts
    (3): CocoaPods resets it, silently emptying every `$(VAR)` while the build still succeeds.
    In a scheme's `scriptText`, newlines are `&#10;` and single quotes `&apos;`. xcconfig treats
    `//` as a comment, so URL values are hardcoded in Info.plist. Clean-build (⇧⌘K) after touching
    a `.env.*` or a scheme.

---

## Code

-   **TypeScript at 0 errors** (`npx tsc --noEmit`) and ESLint clean before handing over.
-   **Prettier**: 4-space indent, single quotes, trailing commas, `arrowParens: 'avoid'`.
-   **Path alias** `@/*` → `src/*`, declared in `tsconfig.json`, `babel.config.js`
    (`module-resolver`) and `.eslintrc.js` (`import/resolver`): change all of them together.
-   **No dead code**: every component, hook and lib file is reachable from a registered route
    (check with the Metro bundle's sourcemap, or `knip`). Delete what you replace, with its unused
    styles, constants, translation keys and dependencies.
-   **One home per shared piece**: reuse follows `docs/COMPONENTIZE.md`. Look first for
    formatters, toasts, link openers, icons, sheets and press feedback.
-   **Comments say why, in one line**: never narrate what the code does.
-   **`console.log` is dev-only**; prefer `@/lib/logger` (`log` / `warn` dev-only, `error` always,
    and reported to Crashlytics as a non-fatal, so keep it for real failures).
    `transform-remove-console` strips logs in production but keeps `warn` / `error`.
-   **No new dependency without approval**: a native one costs a `pod install`, a rebuild, and
    can't ship over CodePush.
-   Fake data (no backend yet) lives only in `src/lib/mocks.ts`, never inline in a screen; delete
    each mock when its real field lands.
-   **Metro bundles everything a registered route imports**: one unresolved import red-screens the
    whole app even when `tsc` is clean. Whole-graph check without a device:
    `ENVFILE=.env.development npx react-native bundle --platform ios --dev true --entry-file index.js --bundle-output /tmp/b.js`.

### Structure

-   `src/modules/<Module>/index.tsx` is a thin container rendering `components/index.tsx` (the
    page) with a sibling `styles.ts`; sub-components in `components/<Name>/` (`index.tsx` +
    `styles.ts`); module hooks in `<Module>/hooks/` (a sibling of `components/`, never inside it).
    Multi-step flows: `components/Steps/<N><StepName>/`.
-   Shared UI in `src/components/`, shared hooks in `src/hooks/`, React-free singletons in
    `src/lib/` (auth, storage, logger, realtime, query client…). One exception: the shared motion
    helpers live in `src/lib/animations.tsx` / `src/lib/interactions.tsx` (`docs/ANIMATE-THIS.md`).
    App-lifecycle wiring in `src/handlers/`, contexts in `src/contexts/`, Zustand stores in
    `src/store/`, navigation in `src/services/`, theme in `src/theme/`, locales in `src/locales/`.
-   **Every SVG icon lives in one file** (`src/assets/images/icons.tsx`): never an inline `<Svg>`
    in a component. Only multi-colour logos and photos stay PNG / JPG.
-   A screen is registered in `src/router/routes.ts` **and** typed in `RootStackParamList`.
    Routes load lazily with `getComponent` (`docs/PERFORMANCE.md` §1.4).

---

## UI

### Sizing

-   Styles use `ScaledSheet.create` from **`react-native-size-matters/extend`** with string units
    (`'16@s'`) and colours from `COLORS`.
-   **A design px becomes `'(px × baseWidth / designWidth)@s'`** (rounded to .5) and
    `fontSize(px × 1.25)` (adjust the factor to the project's frame); 1px borders stay `1`.
-   **Size both axes with the same function** (`@s` for width _and_ height): mixing `@s` / `@vs`
    stretches on other screen ratios.
-   Device check: on a 384×853dp screen with a 440×956 base, `s(100)` ≈ 87. Seeing `110` / `125`
    means `@env` is broken and size-matters fell back to 350×680.

### Colours, fonts, direction

-   **No raw hex**: colours from `COLORS` (design palette tokens: `ink` for text / icons,
    `heading`, `text_*`, `border` / `divider`, `primary`); never pure black for text.
-   Fonts are linked by hand: `src/assets/fonts/` as an Xcode folder reference listed in
    `UIAppFonts`, Android's copy in `android/app/src/main/assets/fonts/`. A new weight = both
    places + `UIAppFonts` + `FONT_FAMILY` + a native rebuild.
-   **RTL-safe props** (`marginStart`, `paddingEnd`, `start`, `end`) over left / right.
-   **Always set `tintColor` explicitly** on iOS, never `undefined`.

### Screens

-   **`ParentView`** is the page wrapper (safe-area padding). A page's background goes on its
    `backgroundColor` prop, **never on its `style`**: the content view is padded under the status
    bar, so a background in `style` paints over the status-bar strip.
-   **The status bar takes the colour of what sits right under it**: a screen starting with a white
    header passes `statusBarColor={COLORS.white}`.
-   **Absolutely-positioned bottom elements** (fixed footers, button rows) ignore the parent's
    padding: add `insets.bottom` to their `bottom` yourself. Android's 3-button nav bar needs its
    own inset (`useAndroidButtonNavInset()`); gesture nav reports ~0.
-   **Every popup is a bottom sheet** through the shared `PopUpShell` (backdrop, slide, title row
    + X, Android inset). Never hand-roll a `<Modal>` + backdrop, never restyle a sheet per module.
    What sits under a popup is blurred **natively** (iOS `BlurView`, Android 12+ window
    blur-behind, a one-off downscaled screenshot blur on older Android): never blur in JS or per
    frame.
-   **Every tap target scales on press, never fades**: `PressScale` (a `TouchableOpacity` with
    `activeOpacity={1}` + `usePressScale`) instead of a bare `TouchableOpacity`. Components that
    already scale (`Button`, cards, tab items) are never wrapped again. Fields the user types into
    keep their own feedback. (A project may list explicit exceptions here.)
-   **Shared building blocks**: `Button` variants (`primary` / `secondary` / `dark` / `plain` /
    `social`), a single-choice sheet is always the shared select sheet (`SearchSelect`), a
    checkbox with its label is `CheckRow`, a text field is `FieldInput`. Reuse before writing.
-   **Empty states render as a sibling `<View>`**, not `ListEmptyComponent`.
-   **Displaying a backend field falls back to `''`**, never an invented placeholder.
-   **Portrait only** (`dimensions` are read once at startup).
-   **Android clips children to the parent box**: `overflow: 'visible'` is not honoured.

### Text and i18n

-   **Every visible string goes through `t('ns.key')` imported from `i18next`**: never
    react-i18next's `useTranslation` (its `t` prints raw keys when `initReactI18next` isn't
    registered).
-   i18next is initialised in exactly one place, before any module calls `t()` (otherwise every
    `t()` returns `undefined`).
-   Locale files stay **in lockstep** (same keys in every language) and hold only keys reachable
    from a registered route.
-   A long single-line label that must keep one height (cards in a grid):
    `numberOfLines={1}` + `adjustsFontSizeToFit` + a fixed `lineHeight`.

### Animation, loading and performance

-   **Animating anything follows `docs/ANIMATE-THIS.md`.**
-   **Loading follows `docs/SKELETONING.md`**: everything that will come from the backend has a
    skeleton.
-   **Performance work and lists follow `docs/PERFORMANCE.md`** (lists: §3.1).

---

## Data fetching (react-query)

-   **`fetchApi` throws, `request` never does.** react-query only sees a failure when the query
    function throws. Errors are an `ApiError` class in its own file (avoids a
    `request → auth → queryClient` import cycle).
-   **Caching policy is a house decision**: if the project says "no caching" (`staleTime: 0`,
    `gcTime: 0`, `refetchOnMount: 'always'`, no retry, no refetch-on-focus), never add
    `staleTime`, `initialData`, `placeholderData` or `setQueryData`: invalidate and refetch.
-   **The HTTP layer retries only network / timeout errors, only for idempotent methods**
    (GET / HEAD / PUT / DELETE): once, after connectivity returns. Never widen it to fix a flaky
    POST.
-   **The default error toast lives on the query / mutation caches** (4xx only, never on a session
    rejection). A caller showing its own message passes `meta: { silent: true }`. `request` /
    `fetchApi` never toast.
-   **Keys come from one `queryKeys` object**; root keys invalidate every variant.
-   **Mutations invalidate what they change**, on success _and_ failure.
-   Every URL is built in `src/api/endpoints.ts`.
-   **Paged lists**: `$top` / `$skip` with a `{ value, count }` envelope. **Build `$`-queries into
    the URL string, never axios `params`**: axios percent-encodes `$` and the backend ignores it.
-   `currentUser` and `settings` live in the global store, written by their queries; outside React
    use `fetchMe()` / `refreshSettings()`.
-   Porting an imperative callback-style call (`call(name, config, onOk, onError)` resolving to
    `null` on failure): give it a `queryOptions` + a
    `fetchX = () => queryClient.fetchQuery(opts).catch(() => null)`, with `meta: { silent: true }`
    when the old `onError` was empty.

### Session

-   **One module owns the session** (`src/lib/auth.ts`): token in MMKV, a tiny external store so
    non-React code can flip React state (`useSyncExternalStore`), and **the one logout sequence**
    (push SDK logout, storage wipe, `queryClient.clear()`, store reset, reset navigation) used by
    both manual logout and the 401 auto-logout in `request`. Never re-implement it inline.
-   **Logout calls `queryClient.clear()`** so a late answer can't land for the next account.
-   **Boot never blocks on the network** when a cached user exists: boot on it, refresh `/me` in
    the background.
-   Settings / feature flags (maintenance, force update) are re-read at boot, on foreground, on
    reconnect and on route changes: throttled, with no store write when unchanged. A force-update
    compares versions numerically per part; a build ahead of the store is never locked.

### Realtime

-   One app-wide socket, **receive-only** (writes go through REST), following the session by itself
    and **closed on purpose in background** (the OS kills it anyway and retries loop). Nothing is
    replayed after a disconnect, so screens re-read from REST on `connect`. Dedupe pushed items by
    id against the REST response. Keep a Fast Refresh guard that tears down the previous socket.

---

## Native

### iOS

-   **Use a `SceneDelegate` (UIScene life cycle)**: iOS 27 requires it; an app creating its window
    in `AppDelegate` stays stuck on the splash. `AppDelegate` only builds the RN factory;
    `SceneDelegate` creates the window and starts React Native. Info.plist carries the
    `UIApplicationSceneManifest`.
-   **Linked native SDKs need their iOS purpose strings even when unused** (camera, photo library,
    location…): a missing one makes App Store processing reject the upload (ITMS-90683) and the
    build silently never appears in TestFlight. A new native dependency = check its usage strings.
    Usage strings must exist before any camera / mic / photo / Face ID / location API is touched,
    or iOS kills the app.
-   **react-native-permissions builds a handler only for names in the Podfile's
    `setup_permissions([...])`**; a missing one rejects with _"permission handler is not set up"_.
    New permission = Podfile + Info.plist string + `pod install` + rebuild.
-   **Podfile `post_install` raises every pod's `IPHONEOS_DEPLOYMENT_TARGET`** to the app's
    minimum (never lowers one): old podspecs declare iOS 9–12 and Xcode warns on every build.
-   **Firebase pods need per-pod `:modular_headers => true`**, never a global
    `use_modular_headers!`. Crashlytics calls are guarded by `getApps().length`: a `try/catch` is
    not enough (the module throws while Metro first loads it).
-   **Prebuilt React core / Hermes trap**: each is swapped between Debug and Release by a build
    phase trusting a marker file `.last_build_configuration`. A Release binary behind a `Debug`
    (or missing) marker fails to link (_"Undefined symbol: facebook::react::Sealable"_) or aborts
    at launch (_"Symbol not found: …hermes::cdp::CDPDebugAPI"_). Fix: write `Release` into the
    marker, or extract the `-debug.tar.gz` from the artifacts pod yourself, then ⇧⌘K.
-   **Bump the iOS build number before every TestFlight upload**: App Store Connect refuses one it
    already accepted. Keep the marketing version 3-part and identical to Android's.
-   A Notification Service Extension must be an actual Xcode target (same app group, its own
    Podfile target): files alone are not built.

### Android

-   **Release builds run R8** (`minifyEnabled` + `shrinkResources`); keep rules in
    `proguard-rules.pro`: `-keep class <applicationId>.BuildConfig { *; }` for
    react-native-config's reflection (anything else read by reflection needs one too). A crash only
    in release = a missing keep rule first. Test every screen in a release build.
-   Release ships `armeabi-v7a` / `arm64-v8a` only (`ndk { abiFilters … }` on the release type,
    and/or an AAB); debug keeps the emulator CPUs.
-   **Signing**: `signingConfigs.release` reads `android/keystore.properties`; when absent, leave the
    release unsigned rather than signed with the debug key.
-   **Every RN `Modal` is drawn under the status bar** (mandatory edge-to-edge): a library modal
    relying on RN's iOS-only `SafeAreaView` overlaps it: patch it to use
    `react-native-safe-area-context`'s.
-   Some Android devices have no window blur (older versions, GPUs with it off, battery saver):
    any blur needs a fallback.

### RN 0.86+ traps

-   `InteractionManager` was removed: use `requestIdleCallback` with a timeout.
-   `StatusBar` no longer accepts `backgroundColor` (edge-to-edge is mandatory).
-   The Reanimated Babel plugin is `react-native-worklets/plugin` and **stays last**; the React
    Compiler plugin (if used) goes first.
-   `AppState.currentState` is typed `string`; MMKV v4 renamed `delete()` → `remove()`.
-   Ref types are the exported instance types (`TextInputInstance`, `HostInstance`,
    `ScrollViewInstance`), not component names.
-   `Image.resolveAssetSource` can return `undefined`.
-   `StyleSheet.absoluteFill` no longer type-checks as a FastImage `style`: use a four-edge pin.
-   Patches pinned to the RN version (`patches/react-native+…`) must be regenerated on every RN
    upgrade.

### Splash and icons

-   The native launch screen is the bootsplash; an animated (Lottie) splash takes over on React's
    first frame, fades in, plays at its authored speed and fades out **the moment it ends**: it
    never waits for the app. Its cost on every launch: `docs/PERFORMANCE.md` §1.1. The bootsplash, the Lottie and the app's loading screen share
    one background colour.
-   The bootsplash generator rewrites `AndroidManifest.xml` and **drops its comments**: restore
    them after running it.
-   App icons: iOS's full `AppIcon.appiconset`, Android adaptive icons (logo inside the 66dp safe
    circle of the 108dp canvas) plus legacy PNGs per density; redo all of them when the logo
    changes.

---

## CodePush

-   `@revopush/react-native-code-push`, **`MANUAL` check frequency**; checks are triggered by the
    app (throttled), not automatically. `useCodePush` releases its guard in a `finally`.
-   Every Android build type needs the `CodePushDeploymentKey` and `CodePushServerUrl` `resValue`s.
    The server URL lives in two places that must match: the Android env value and the hardcoded
    `CodePushServerURL` in iOS Info.plist (a missing key silently falls back to the public server).
-   `AppDelegate.bundleURL()` returns `CodePush.bundleURL()` in non-DEBUG, or an installed update is
    ignored.
-   The `codepush:*` scripts need the **company** `code-push-standalone` CLI (global install, per
    Node version). Never install the public npm package of the same name: it points at localhost.
-   **Only JS ships over CodePush.** Native code, native dependencies, fonts, icons, Info.plist,
    entitlements and anything loaded natively by name need a store build, and a JS change must
    never depend on a native file older binaries don't have.

---

## Commands (adapt)

```bash
nvm use
npx tsc --noEmit && npx eslint .     # type-check + lint
npx jest                             # tests
npm start                            # Metro (--reset-cache)
npm run android:dev                  # or :staging / :prod
npm run ios:dev                      # schemes <App>-<env>
npm run menu                         # interactive picker over the package scripts
```
