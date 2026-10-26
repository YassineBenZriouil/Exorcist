# ANIMATE-THIS

Instructions for an AI (or a developer) asked to animate something in a React Native app
(New Architecture / Fabric, Hermes, Reanimated 4). Read the project's `CLAUDE.md` first; its
rules still apply.

> Drop this file in `docs/ANIMATE-THIS.md`. Paths below follow the house layout
> (`src/lib/animations.tsx`, `src/lib/interactions.tsx`, `src/theme`); adjust them if the project
> differs.

When two goals conflict, they win in this order:

1. **Performance**: it must hold 60 fps on a mid-range Android phone.
2. **Looks**: it must match the design and feel like one app.
3. **Code quality & architecture**: it must reuse what exists and read like the code around it.

Never trade a higher item for a lower one. A beautiful animation that drops frames is wrong. A
clean abstraction that costs frames is wrong.

---

## 0. Before writing anything

- **Pin down what is animated, when, and why.** What triggers it (mount, press, scroll, state
  change)? What does it do (fade, slide, scale, colour)? How long, and does it follow the finger?
  If the request is vague, ask one short question, or pick the subtlest option and say so.
- **Look at the design first.** The design wins. If it shows states (before / after, selected /
  not), animate between exactly those states. Don't invent motion the design doesn't imply.
- **Look for an existing helper** (section 3) before writing a new one.

---

## 1. Performance (first, non-negotiable)

### Run it on the UI thread

- Use **Reanimated** (`useSharedValue`, `useAnimatedStyle`, `withTiming`, `withSpring`,
  `interpolate`, `interpolateColor`) for anything continuous, gesture- or scroll-driven, or
  interruptible.
- Use RN `Animated` only with **`useNativeDriver: true`**.
- **Never animate from the JS thread**: no `setState` per frame, no `setInterval`, no
  `useNativeDriver: false`. JS is busy at boot, on navigation and during list renders, so a
  JS-driven animation stutters exactly when it's noticed.
- Cross to JS only when a discrete value changes:

  ```ts
  // In a scroll handler: tell JS only when the page index flips, never every frame.
  const page = Math.round(e.contentOffset.x / width);
  if (page !== lastPage.value) {
      lastPage.value = page;
      scheduleOnRN(setCurrentIndex, page);
  }
  ```

### Animate cheap properties only

- **`transform` (translate / scale / rotate) and `opacity` only.** Never animate `width`,
  `height`, `top`, `margin`, `padding` or `flex`: each frame re-lays out the whole tree.
- Need something to "grow"? Render it at full size and reveal it with `translateX` inside an
  `overflow: 'hidden'` parent, or use `scaleX` / `scaleY` with the right origin.
- A colour change goes through Reanimated's `interpolateColor` between theme tokens, never a
  JS-driven colour.
- Real layout changes (an item appearing or disappearing) can use Reanimated layout animations
  (`entering` / `exiting` / `LinearTransition`), but only on a few views, never on every row of a
  long list. **Every nested view whose size changes needs the same `layout` transition** (the
  card, its clipping layer, its scroll area): an inner view without it jumps to its final size,
  so its content spills past the still-growing parent, or vanishes at the start of a close. To
  make content look like it stays while closing, keep it mounted and let the shrinking clip cover
  it, rather than fading it out with `exiting`.
- Don't animate shadows or `elevation`; Android redraws them expensively. Fade a shadowed
  container as a whole instead.

### Lists and repeated items

- **Never animate every item.** Cap how many run at once. Example: a card photo carousel
  auto-plays only for the **first 2 visible cards**, picked through FlashList
  `onViewableItemsChanged`, staggered by half an interval.
- Each row owns its own animation state; the list never re-renders all rows to animate one.
- Use the list's FlashList; don't swap in a `ScrollView` + `map` to animate rows.
- A layout switch inside a FlashList (1 ↔ 2 columns) that should morph: turn Reanimated layout
  transitions on only from the switch until the next drag. A cell recycled while scrolling would
  otherwise fly across the screen. Don't use RN's `LayoutAnimation` for it: it is one-shot, and
  any Reanimated commit uses it up before a slow list re-render lands.

### Lottie (`lottie-react-native`)

- Use it for illustrated, designer-made motion (splash, empty states, success). Never for UI
  chrome a transform can do.
- Keep the JSON small and **trim its end**. Exports often hold a still frame for seconds; set
  `op` just past the last keyframe.
- Use `autoPlay` and `loop={false}` unless it truly loops. Control speed with `speed`, never by
  re-timing in JS. Check what the speed costs (`docs/PERFORMANCE.md` §1.1).
- At boot, don't gate playback or visibility on `onAnimationLoaded`. JS is busy and the native
  animation runs ahead, so the opening is lost.
- Keep the JSON import. Loading it natively by name is a store-build trade-off
  (`docs/PERFORMANCE.md` §1.6).

### Lifecycle

- **Stop every animation on unmount.** `cancelAnimation(sv)` for Reanimated; return
  `() => anim.stop()` from the effect for `Animated`. Clear every timer.
- Don't animate what isn't visible: hidden tabs, closed sheets, off-screen cards.
- While a transition runs, put `pointerEvents="none"` on the outgoing part so a half-faded button
  can't be tapped.
- Guard show/hide hooks against an interrupted exit: check `finished` before unmounting, so a
  bar or popup that became visible again mid-exit isn't hidden by the old animation's callback.

### Accessibility

- Respect **reduce motion**: Reanimated's `useReducedMotion()`, or
  `AccessibilityInfo.isReduceMotionEnabled()`. When it's on, skip the movement and keep at most a
  short fade.

### Check it on a device

- Watch it on a **real Android device**: `adb shell screenrecord` + `ffmpeg` to tile frames works
  well. A simulator or a bundle build isn't proof.
- Turn on the **Perf Monitor** (dev menu) and watch both the UI and JS frame rates during the
  animation.
- If it drops frames: fewer animated views → transform / opacity only → move the logic to a
  worklet → simplify the motion. Never "fix" it by shortening the duration.
- With Reanimated's sync UI props on, hit-testing doesn't follow UI-thread transforms: don't rely
  on tapping a view mid-animation at its animated position.

---

## 2. Looks (second)

### Timing

| Kind                                      | Duration         | Easing                                          |
| ----------------------------------------- | ---------------- | ----------------------------------------------- |
| Press feedback, toggles, checkmarks       | 120–180 ms       | `Easing.out(Easing.quad)`                       |
| Fades, small slides, chip / tab changes   | 180–250 ms       | `Easing.out(Easing.cubic)`                      |
| Sheets, step transitions, page-level moves | 250–350 ms       | `Easing.out(Easing.cubic)` in, `Easing.in` out  |
| Splash / hero / illustrated moments       | 400 ms + (Lottie) | as designed                                     |

- **Exits are faster than entrances**, about 70% of the entrance duration.
- Springs are for things the user drags or flings (sheets, pagers, swipes). Use firm damping
  (≈ 15–20) and no visible bounce on UI chrome. No springs for plain fades.
- If it follows the finger, make it 1:1 with the gesture: `interpolate` the scroll or drag
  position with `Extrapolation.CLAMP`, no time-based tween.
- Two things that come back together (a scrolled-away header and the tab bar) use the same
  duration and easing, so they read as one move.

### Choreography

- **One focal motion at a time.** Supporting elements move less, later, or not at all.
- Stagger related items by 30–60 ms, at most about 5 steps; beyond that, animate the group.
- Things enter from where they come from (a sheet from the bottom, the next step from the side
  you swiped to) and leave the way they came.
- Keep distances small: 8–24 design px for slides. Large travel feels slow.

### Visual polish

- **No first-frame jump.** Initial animated values equal what the user should see at mount (a
  pager's `scrollX` starts at the page it opens on).
- **No flicker between layers.** Matching backgrounds behind cross-fades (the splash layers:
  `CLAUDE.md` → *Splash and icons*).
- Sizes and distances follow the design scale (`CLAUDE.md` → *Sizing*). Colours are theme
  tokens only.
- Android clips children to their parent (`CLAUDE.md` → *Screens*): something that scales or
  slides past its box gets cut. Give the parent room, or animate the parent.

---

## 3. Code quality & architecture (third)

### Reuse first

Every project should have, in `src/lib/animations.tsx` / `src/lib/interactions.tsx` unless noted:

- **`usePopUpSlide(visible, shift)`**: a sheet's entrance / exit. The shared popup shell owns
  every sheet's animation; never re-animate a sheet inside a module.
- **`useBarSlide(visible)`**: slide-in bars (tab bar, footers).
- **`usePressScale(scale)`** / **`PressScale`**: the press-in scale every tap target uses
  (`CLAUDE.md` → *Screens*).
- **`useExpandProgress` + `useMeasuredCollapse`**: an accordion.
- **A layout-morph context** (`LayoutMorphContext` / `useLayoutMorph` / `MorphView`): a layout
  switch whose views glide to their new frames.
- **`Skeleton` + `useMinDuration`**: loading placeholders, in `src/components/Skeleton` and
  `src/hooks/useMinDuration.ts` (`docs/SKELETONING.md`).

Every hook, motion helpers included, is named `use…` (`CLAUDE.md` → *Naming*).

### Where new code goes

- **Reusable motion** (used, or about to be used, in 2+ places) goes into
  `src/lib/animations.tsx`, with a short doc comment saying what it animates and on which driver.
- **One-off motion** stays in the component, at the top: constants in `UPPER_CASE`, with the
  design-px conversion in a comment.
- Static styles stay in the component's `styles.ts`. Inline style arrays only carry the animated
  value: `[styles.x, animatedStyle]`.

### Worklet rules

- Any helper called inside `useAnimatedStyle`, `useAnimatedScrollHandler` or a gesture callback
  must be a worklet (`'worklet'` as its first line). TypeScript won't warn you; it crashes at
  runtime.
- Reach JS from a worklet with `scheduleOnRN` (react-native-worklets), never a direct call.
- Babel plugin order: `CLAUDE.md` → *RN 0.86+ traps*.

### Dependencies

- Reanimated, react-native-worklets, gesture-handler, Lottie, react-native-svg (animatable via
  Reanimated), FlashList and keyboard-controller cover everything here.
- Moti, Skia and others are native or heavy and can't ship over CodePush, so they fall under
  the new-dependency rule in `CLAUDE.md` → *Code*, like everything else.

House style (comments, dead code, lint, types) is `CLAUDE.md` → *Code*.

---

## 4. Done checklist

- [ ] Runs on the UI thread (Reanimated or native driver); nothing animates from JS per frame.
- [ ] Only `transform` / `opacity` (or Reanimated `interpolateColor`) are animated.
- [ ] In lists, only a capped number of items animate at once.
- [ ] Stops on unmount; timers cleared; hidden things don't animate.
- [ ] Reduce motion respected.
- [ ] Matches the design; timing and easing follow the table; no first-frame jump, no flicker.
- [ ] Reuses the shared motion helpers instead of duplicating them; every hook is named `use…`.
- [ ] `tsc`, `eslint` clean. **Watched on a real Android device** (recorded if possible). Say
      plainly what wasn't checked (e.g. iOS).
- [ ] `CLAUDE.md` updated if a new rule or shared helper was added.
