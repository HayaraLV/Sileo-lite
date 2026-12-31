# Upstream and source layout

- Lara F2: https://github.com/Ping-2o/lara-f2
- Updated baseline: upstream main `389e7ee` / v1.1.3.
- Reviewed `terminus-only` at `57f0b45` / v2.0.4; Larp carries its independent batched log UI change, while retaining the v1.1.3 runtime.
- Previous custom fork baseline: v1.0.27. Build 290 carries its cosmetic features onto v1.0.31.
- FlexClock source/artwork reference: https://github.com/tr3tol/FlexClock, commit `d83bab703d5ea2b99c4cbbc574a1ad53b43e4d55`.

The upstream runtime and profile handling are carried over through build 306. Larp retains its visible branding, customization UI, associated cosmetic modules, resources, documentation and build packaging.

## Custom modules

- `lara/Customization/NativeTweaks.m`: common bridge helpers and Dynamic Island glow.
- `Gravity.h`, `GravityMotion.h`: icon motion and return animation.
- `StatusBarPalette.h`, `StatusBarLive.h`: SpringBoard color preferences and refresh.
- `AnimeClock.h`: character-clock rendering and restoration.
- `HomeSnow.h`, `SnowAppearance.m`: Home Screen emitter attachment/removal, bounded particle settings and procedural snowflake.
- `ClockLayout.m`: screen-width fitting for four- or six-digit clocks.
- `ClockArtwork.m`: local image tint processing that preserves alpha and shading.
- `lara/Resources/FlexClock`: unchanged original digit GIFs and their notices.
- `lara/views/tweaks/RemoteView.swift`: user controls and saved preferences.

The `.h` implementation fragments are included once by `NativeTweaks.m`; they are not standalone compilation units. Existing internal session identifiers remain stable to avoid disrupting restoration of earlier customizations.

## Release preparation

Removed superseded cosmetic implementations, exported device diagnostics, prototype labels, obsolete build wrappers and upstream app-distribution feeds that referred to a different bundle. Internal error logging and original copyright notices remain. Device dumps, firmware extracts and old development packages are not part of this source snapshot.

The release remains device-dependent. A successful host build and image tests do not prove every cosmetic behavior works on a phone. Check clock scaling/tint, stock restore, island compact/expanded transitions, gravity shake/return, and any enabled status colors on the intended device before tagging a public release.

## Home Screen snow

Snow is attached above content in `SBRootFolderView`, with `SBIconContentView` as fallback. Only CALayers are added: no touch interception or extra window. Behind-icons placement was removed in build 289.

Native view visibility determines where it can be seen. There is no polling or app/lock lifecycle hook, and explicit emission suspension in hidden states is not claimed. Remove Snow detaches the layers; respring clears the effect. Reapply after Home Screen recreation or rotation if geometry changes. Build 286 was reported invisible on-device; visibility of this revised placement needs retesting.

Build 287 snow was confirmed visible but reported only in the upper part of the screen. Build 288 adds full-height rectangular emission (default), with the original top-edge mode available by disabling Fill whole screen. New geometry and reduced lifetime fading are covered by host tests; the new mode still needs device testing.

## Update to 1.0.31

A separate worktree preserves the build-289 source unchanged. The baseline's runtime, profile, font validation and ported feature implementations are unmodified. Larp changes branding, its customization declarations/modules, UI navigation, Drag Coefficient presentation, source documentation and packaging. New lifecycle calls from upstream are preserved in the app entry point. NiceBar is not exposed. See README for hidden duplicate entries.

## Glass Tint removal

Build 294 removes the custom Glass Tint UI, preferences, native adapter and its tests. The upstream material utilities remain unchanged. Respring clears any effect still running in memory from an earlier build.

## iPad Dock compatibility in build 296

The supplied device log stops at scene validation. Local iPhone15,2 / 24A446 metadata has no `SBMainWorkspace.mainWindowScene`; `SBWindowScene` exposes `isMainDisplayWindowScene`, `_abstractWindowSceneDelegate` and `homeScreenController`. The abstract delegate exposes `_sbWindowSceneContext`, and `SBWindowSceneContext` retains `setFloatingDockController:`. `SBHomeScreenController` exposes `createFloatingDockControllerIfSupportedForWindowScene:` instead of the older creator name.

The cosmetic adapter retains the legacy route, then searches connected scenes for a main-display SpringBoard scene, validates its context, and calls an available creator. Recovery uses the same scene resolver. No raw offsets or new runtime transport are added. Static metadata and a successful build do not establish on-device support; check enable, App Library, relayout and stock restore on the target device.

## iPad Dock construction in build 297

The device log confirms the build-296 scene route succeeds and the convenience creator returns nil. Inspection of the local 24A446 creator shows an early device-idiom check before allocation, independent of the existing floating-Dock capability methods. Its successful path allocates `SBFloatingDockController` using `initWithWindowScene:homeScreenContextProvider:applicationController:`, configures it through `SBHomeScreenController`, updates Home Screen trait overrides and registers it in `additionalFloatingDockControllers` (a weak NSHashTable).

The fallback follows that construction/registration sequence only when the convenience creator declines and all required methods and dependencies exist. It does not change UIDevice’s global idiom, add a transport, or remove framework checks. The allocation stays owned until the existing session persistence retains the controller. The actual iPhone layout, App Library and restoration behavior remain unverified on-device.

## Status clock in build 298

`StatusBarClock.h` formats the existing native aggregator date formatters and schedules its existing `_updateTimeItems` selector once per second only when the date format has an unquoted seconds/fractional-seconds field. Runtime ivar lookup validates formatter availability without unchecked KVC. The timer runs in main-run-loop common modes and is owned by an associated session on UIApplication. Reapply invalidates the old timer; Restore invalidates it and restores the originally captured formats. Respring discards the in-memory session. The original upstream formatting implementation is unchanged; Larp's controls call the custom wrapper.

The local 24A446 metadata confirms the aggregator, formatters and updater. Host tests cover quoted format fields and second/minute boundary formatting; native visual behavior remains pending device verification. The iPad Dock was confirmed working by the tester in build 297 and is exposed once on the main Tweaks page.

## Icon Shapes in build 299

`IconShapeArtwork.m` draws original circle and heart alpha masks locally. `IconShapes.h` locates loaded SBIconView instances, validates their `iconImageView` as SBIconImageView, reads its bounds and sets a CALayer mask on that image view’s layer. The local 24A446 SpringBoardHome metadata confirms this separate image view; labels and badges belong outside it. No icon artwork, icon cache, app bundle or system shape settings are edited.

The session records each layer, original mask and owned replacement. Restore only replaces a still-owned mask, preserving subsequent third-party changes. Partial application rolls back recorded entries. Discovery is bounded by node/icon counts and a time limit. There is no timer or hook for newly created views, so new pages, icon recreation or geometry changes may require reapplication. Original masks are retained until restoration or respring; host image tests do not establish visual behavior on-device.

## Upstream runtime update and supplied patch in build 306

Build 306 merges upstream main `389e7ee` (v1.1.3), including h12 null guards/fallback, the MTE read-only safe self-test and the v1.1.2 asset fix, along with the updated exploit/runtime, MTE auto-resume and init-timeout handling, the beta-hybrid Terminus gate, wide-VA sandbox support, dirtyZero 27, Terminus templates, offset handling, Tweak Loader and System Tweaks. Larp's custom SpringBoard modules and UI remain on top of that runtime. This is a major runtime change and needs on-device verification on the target build.

Applied the user's dirtyzero-empty-fix.patch to dirtyZeroTweakArray.swift and dirtyZeroView.swift. It updates the specified catalog version bounds from 26.9 to 27.9, switches the persisted catalog key to tweakArrayV2 and centralizes support filtering/counting. The new key initializes a fresh catalog instead of continuing to read stale saved entries; old selections under tweakArray are not migrated. Main’s additional empty-section filter is incorporated into the patched view. Version metadata does not verify that every listed tweak works on every included build.
