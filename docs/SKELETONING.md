# Loading skeletons

> Drop this file in `docs/SKELETONING.md`. It includes reference code for `Skeleton` and
> `useMinDuration`, so a project that doesn't have them yet can copy them from here. Paths follow
> the house layout (`src/components/`, `src/hooks/`, `src/lib/data.ts`, `src/theme`).

## What this is for

A screen that fetches data needs something on screen while the fetch is in flight. A blank screen
or a bare spinner reads as broken or slow. A skeleton (a shimmering placeholder already shaped
like the real content: card boxes, text-line bars, an avatar circle) reads as "loading", and the
layout doesn't jump when the data lands, because the placeholder is the same size as the real
thing.

**Everything that will come from the backend gets a skeleton**, including screens that run on mock
data today: when the API arrives, only the `=== null` check is added.

## The three rules behind every skeleton

1. **Not-loaded is `null`, not `[]`.** List state starts `null`: `null` means "no answer yet" →
   skeleton, `[]` means "loaded and empty" → empty state. The skeleton branch always comes
   **before** the empty-state check, so the empty state can never flash before the first answer:

    ```tsx
    {list === null || !skeletonDelayDone ? <Skeletons /> : list.length ? <List /> : <EmptyState />}
    ```

    Never collapse `null` into `[]` (`list ?? []`) upstream of that check: that's exactly what
    brings the flash back.

2. **A minimum display time**, via `useMinDuration`, so a fast answer doesn't flicker the skeleton
   for one frame (and so it can be held on screen while testing).

3. **One global `Latency` constant drives every minimum display time (mandatory).** Never
   hard-code a duration in a hook, a component or a screen (`useMinDuration(300)`,
   `DEV ? 100 : 0` inline…). See *`Latency`* below.

## Building blocks

### `Skeleton`: `src/components/Skeleton`

The only shimmer primitive. Don't build another animation per screen.

```tsx
<Skeleton width={140} height={18} borderRadius={4} style={styles.line} />
```

Props: `width`, `height` (number or string, both default `'100%'`), `borderRadius` (default 6),
`style`. It knows nothing about what it stands in for: the shape lives at the call site.

How it works: a grey box with a skewed SVG gradient band sweeping across it. Every mounted
`Skeleton` shares **one** native-driven clock (ref-counted: started by the first instance, stopped
with the last), so a screen of dozens of placeholders costs one animation and all bands sweep in
sync. Each box measures only its own width (`onLayout` → an `Animated.Value`, no re-render). Never
add per-instance loops.

<details>
<summary>Reference implementation (index.tsx + styles.ts)</summary>

```tsx
// src/components/Skeleton/index.tsx
import React, { useEffect, useRef } from 'react';
import { Animated, Easing, LayoutChangeEvent, StyleProp, View, ViewStyle } from 'react-native';
import Svg, { Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import { COLORS } from '@/theme';
import styles from './styles';

interface SkeletonProps {
    width?: number | string;
    height?: number | string;
    borderRadius?: number;
    style?: StyleProp<ViewStyle>;
}

// The band's width, as a fraction of the box (= styles.shimmer.width).
const BAND_WIDTH_RATIO = 0.6;
const SWEEP_DURATION_MS = 1100;

// ONE native-driven clock for every Skeleton on screen, ref-counted.
const clock = new Animated.Value(0);
let clockLoop: Animated.CompositeAnimation | null = null;
let clockUsers = 0;

const retainClock = () => {
    clockUsers += 1;
    if (clockLoop) return;
    clockLoop = Animated.loop(
        Animated.timing(clock, {
            toValue: 1,
            duration: SWEEP_DURATION_MS,
            easing: Easing.linear,
            useNativeDriver: true,
        }),
    );
    clockLoop.start();
};

const releaseClock = () => {
    clockUsers -= 1;
    if (clockUsers > 0 || !clockLoop) return;
    clockLoop.stop();
    clockLoop = null;
    clock.setValue(0);
};

// Clock → band offset in box widths: fully off the left edge to fully off the right.
const sweep = clock.interpolate({ inputRange: [0, 1], outputRange: [-BAND_WIDTH_RATIO, 1] });

const Skeleton: React.FC<SkeletonProps> = ({ width = '100%', height = '100%', borderRadius = 6, style }) => {
    // Measured width as an Animated.Value: the band's travel is computed natively, no re-render.
    const boxWidth = useRef(new Animated.Value(0)).current;
    const translateX = useRef(Animated.multiply(sweep, boxWidth)).current;
    // Band hidden until measured: at width 0 it would sit still at the left edge for a frame.
    const bandOpacity = useRef(
        boxWidth.interpolate({ inputRange: [0, 1], outputRange: [0, 1], extrapolate: 'clamp' }),
    ).current;

    useEffect(() => {
        retainClock();
        return releaseClock;
    }, []);

    const handleLayout = (e: LayoutChangeEvent) => boxWidth.setValue(e.nativeEvent.layout.width);

    return (
        <Animated.View style={[styles.base, { width, height, borderRadius }, style]} onLayout={handleLayout}>
            <Animated.View style={[styles.shimmer, { opacity: bandOpacity, transform: [{ translateX }] }]}>
                {/* Skew on an inner view: in the same transform as translateX it would warp
                    around the moving translate instead of just slanting the band. */}
                <View style={styles.shimmerSkew}>
                    <Svg width="100%" height="100%">
                        <Defs>
                            <LinearGradient id="shimmer" x1="0" y1="0" x2="1" y2="0">
                                <Stop offset="0" stopColor={COLORS.white} stopOpacity={0} />
                                <Stop offset="0.5" stopColor={COLORS.white} stopOpacity={0.65} />
                                <Stop offset="1" stopColor={COLORS.white} stopOpacity={0} />
                            </LinearGradient>
                        </Defs>
                        <Rect x="0" y="0" width="100%" height="100%" fill="url(#shimmer)" />
                    </Svg>
                </View>
            </Animated.View>
        </Animated.View>
    );
};

export default Skeleton;
```

```ts
// src/components/Skeleton/styles.ts
import { ScaledSheet } from 'react-native-size-matters/extend';
import { COLORS } from '@/theme';

export default ScaledSheet.create({
    base: { backgroundColor: COLORS.divider, overflow: 'hidden', position: 'relative' },
    // width = BAND_WIDTH_RATIO of the box, so no measuring needed.
    shimmer: { position: 'absolute', top: 0, bottom: 0, left: 0, width: '60%' },
    // Slants the band into a diagonal blade, tilted the way it sweeps.
    shimmerSkew: { flex: 1, transform: [{ skewX: '-20deg' }] },
});
```

</details>

### `useMinDuration(ms = Latency)`: `src/hooks/useMinDuration.ts`

Returns `false` until `ms` have passed since mount (`true` at once when `ms` is `0`). Screens always
call it with no argument.

```ts
import { useEffect, useState } from 'react';
import { Latency } from '@/lib/data';

const useMinDuration = (ms: number = Latency): boolean => {
    const [done, setDone] = useState(ms === 0);

    useEffect(() => {
        if (ms === 0) return;
        const id = setTimeout(() => setDone(true), ms);
        return () => clearTimeout(id);
    }, [ms]);

    return done;
};

export default useMinDuration;
```

Screens combine it with their data check:

```tsx
const skeletonDelayDone = useMinDuration();
const ready = skeletonDelayDone && items !== null;
```

### `Latency`: `src/lib/data.ts` (required, global)

The one value behind every skeleton's minimum display time. Create it first, before any skeleton:
a project with skeletons and no `Latency` is incomplete.

```ts
// React Native
// Dev knob: raise it to see every skeleton at once while testing. 0 in release builds,
// so no skeleton outstays its data. Typed `number` so TS doesn't narrow it to a literal.
export const Latency: number = __DEV__ ? 100 : 0;
```

```ts
// Web / Vite: `__DEV__` doesn't exist there
export const Latency: number = import.meta.env.DEV ? 100 : 0;
```

`useMinDuration` defaults to it, so no screen or skeleton re-declares it.

Never ship a non-zero value: it delays every skeleton screen by that much, even when the data is
already there (a screen reading the user from the store synchronously would still wait).

## Adding a skeleton to a screen

### 1. The skeleton component

Put it in the screen's `components/Skeletons/<Name>Skeleton/` folder: `index.tsx` + `styles.ts`,
the same split as every component. Reuse the **real** card's own styles (import its `styles.ts`)
for the container and fixed-size slots, so the placeholder is pixel-identical; fill text and image
slots with `Skeleton` blocks. Spacing tweaks go in the skeleton's `styles.ts`, not inline. If the
real card is shared (`src/components/*`) and so is its skeleton, the skeleton goes next to it in
`src/components/`.

```tsx
// src/modules/<Screen>/components/Skeletons/<Card>Skeleton/index.tsx
import Skeleton from '@/components/Skeleton';
import cardStyles from '../../<Card>/styles';
import styles from './styles';

const CardSkeleton: React.FC = () => (
    <View style={cardStyles.card}>
        <Skeleton width={cardStyles.icon.width} height={cardStyles.icon.height} borderRadius={8} />
        <View style={cardStyles.textBlock}>
            <Skeleton width="60%" height={16} style={styles.titleSkeleton} />
            <Skeleton width="70%" height={13} />
        </View>
    </View>
);
```

### 2. Render it

**List screens**: map a fixed count (3–5, `SKELETON_COUNT` in the screen) in a plain `View`, never
through `FlashList` / `FlatList` (a virtualizer can mis-measure a placeholder dataset, and there's
nothing to scroll). Use the same separator and content style as the real list so the gaps match:

```tsx
const SKELETON_COUNT = 4;

{items === null || !skeletonDelayDone ? (
    <View style={styles.listContent}>
        {Array.from({ length: SKELETON_COUNT }).map((_, index) => (
            <View key={index}>
                {index > 0 && <Separator />}
                <CardSkeleton />
            </View>
        ))}
    </View>
) : items.length > 0 ? (
    <FlashList data={items} … />
) : (
    <View style={styles.empty}>…</View> // empty state = a sibling View, not ListEmptyComponent
)}
```

**Single-card screens**: swap the one component:

```tsx
const ready = !!currentUser && skeletonDelayDone;
{ready ? <ProfileCard user={currentUser} /> : <ProfileSkeletonCard />}
```

**A whole detail page**: one page-level skeleton mirroring its sections; actions that need the
data (a "Contact" footer button) stay disabled meanwhile.

**A grid with a 1 / 2-column toggle**: the skeleton follows the toggle (pass `wide` / `compact`).

## Patterns worth knowing

- **Data that comes from the store, not a list fetch** (e.g. a user's sub-list inside `/me`):
  "loaded" is a `refreshed` flag set when the screen's refresh settles (success or failure), so a
  stale cached list doesn't show as final.
- **A horizontal pager of tabs, each with its own list**: the screen owns one `useMinDuration` and
  passes `showSkeleton={!skeletonDelayDone}`; each page shows its skeleton when
  `showSkeleton || (tab.loading && !tab.refreshing) || !tab.loaded`. Only an *initial* load brings
  the skeleton back: pull-to-refresh, silent reloads and "load more" keep the list on screen.
  Mount skeletons only on the active tab ±1.
- **Tabs whose content is swapped by the parent**: each tab's `Skeletons/` folder holds a row and a
  tab-level composite that maps N rows inside the tab's own container styles, with one
  `useMinDuration` per tab.
- **A dashboard of independent cards**: no layout branches on loading. A provider exposes
  `loading` (`!skeletonDelayDone || loadedFor !== audience`, so a role / account switch shows
  skeletons again instead of the previous account's figures); each card reads it and returns its
  own skeleton. Focus reloads are quiet; only the first answer per audience gates.
- **Inline media placeholders**: the bare `Skeleton` also covers a photo or video until it's
  ready (`onLoadEnd`, a generated poster frame, an upload in progress): no minimum duration there.

## Where it's implemented (fill in per project)

| Screen | Skeleton | Shown while |
| ------ | -------- | ----------- |
|        |          |             |

Keep this table current; list known gaps (screens still on an `ActivityIndicator`, places where
`?? []` can flash an empty state) under it.
