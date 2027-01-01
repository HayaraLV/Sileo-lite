# Sileo-lite visual tweaks

These are real JavaScript tweaks packaged as `.deb` files. Visuals call native SpringBoard code through Sileo-lite's `Kernel R/W + RemoteCall` runtime; they are not screenshots, local SwiftUI animations or console-only demos.

The app bundle contains **no `.deb` files**. The 12 visual package sources below are built only for the **Sileo-lite Library** repository at [hayaralv.github.io/Sileo-lite/repo/](https://hayaralv.github.io/Sileo-lite/repo/). The generated repository in this checkout and the live GitHub Pages copy contain **57 packages**: these 12 visual sources plus 45 ported Jinsb/Cyanide tweaks under [`Sources/Ports`](Sources/Ports) (see [`Docs/PORTED_TWEAKS.md`](../Docs/PORTED_TWEAKS.md)). Cylinder 2.0.0 requires Sileo-lite build `>=49`; SpringBoard Layout, Floating Dock, MilkyWay and all 45 ports require `>=45`; the public v1.3.0 app predates both gates, so do not install these packages on it.

**Support:** all devices on **iOS 27.0–27.2.1**. Tested on **iPhone 16 Pro and iPhone 14 Pro (both iOS 27.2.1)**.

## Visual tweaks (persistent, `background: persist`)

| Package | ID | What it does |
|---|---|---|
| **Sileo-lite Demo: Gravity** 2.0.1 | `com.hayaralv.demo.gravity` | Tilt with 20 Hz CoreMotion and upward shake impulses, one-way fall, or shake toggle; strength/bounce sliders. Live test (2.0.0): 35 Home Screen icons, `Tilt & Shake enabled`, cleanup restores them. |
| **Sileo-lite Demo: Snow** 1.0.0 | `com.hayaralv.demo.snow` | Native CAEmitter snowfall on the Home Screen; density, flake size, speed and full-screen spawning. Flakes now fall from the top down the screen. |
| **Sileo-lite Demo: Icon Shapes** 1.1.0 | `com.hayaralv.demo.iconshapes` | Masks loaded Home Screen icons into `circle`, `heart`, `square` or a custom PNG alpha mask; live tests applied built-in and custom shapes to icons and restored originals. |
| **Sileo-lite Visual: Sileo Orbit** 1.1.0 | `com.hayaralv.demo.sileoorbit` | Original Sileo-lite effect: the built-in Sileo icon or a custom PNG is transferred into a touch-through SpringBoard overlay and drifts across the screen with two Core Animation paths. Travel time, icon size and screen coverage are configurable. Custom PNGs are normalized to a 512×512 square, so their source dimensions never change the displayed icon size; only **Icon Size** does. |
| **Sileo-lite Visual: AniTime** 1.0.0 | `com.hayaralv.demo.anitime` | Lock-screen anime-character clock from Larp's AnimeClock/FlexClock implementation; animated or static digits, seconds, clock height, vertical offset and optional tint. |
| **Sileo-lite Visual: Status Clock** 1.0.0 | `com.hayaralv.demo.statusclock` | Customizes the SpringBoard status-bar clock format (default `HH:mm:ss`) and restores the original format on cleanup. |
| **Sileo-lite Visual: Status Bar Colors** 1.0.0 | `com.hayaralv.demo.statusbarcolors` | Recolors the Wi‑Fi, cellular, network-activity and battery glyphs in the Home Screen status bar; original colors restored on cleanup. |
| **Sileo-lite Visual: Island Glow** 1.0.0 | `com.hayaralv.demo.islandglow` | Adds a controlled glow to the Dynamic Island with color, radius and intensity, optionally kept visible while the Island changes shape. Requires Dynamic Island; original layer values restored on cleanup. |
| **Sileo-lite Visual: SpringBoard Layout** 1.0.0 | `com.hayaralv.demo.sblayout` | **Included in the current library; requires build `>=45`; native apply/restore not re-verified in the build 49 run.** Uses Cyanide SBCustomizer to set Dock icons 4–7, Home Screen columns 3–7, rows 4–8 and optionally hide labels. Counts are `integer` fields and reject fractional values such as 5.33/6.78. Disabling restores stock Dock 4, a 4×6 grid and visible labels. |
| **Sileo-lite Visual: Floating Dock** 1.0.0 | `com.hayaralv.demo.floatingdock` | **Experimental; included in the current library, requires build `>=45`; not re-verified in build 49.** Enables Cyanide's iPad-style Floating Dock on iPhone via `CHFloatingDock`, with optional recent-app and App Library pods. The native path patches SpringBoard capability gates and App Library preference; cleanup restores the stock Dock, with a respring fallback if cleanup is partial. |
| **Sileo-lite Visual: MilkyWay Windows** 1.0.0 | `com.hayaralv.demo.milkyway` | **Experimental closed test; included in the current library, requires build `>=45`; not re-verified in build 49.** Hosts up to four live app scenes in SpringBoard UIWindows through RemoteCall-only stagestrip helpers, with draggable title bars, close controls, scale/radius fields and bundle-ID selection. No dylib injection, SpringBoard hooks or SPTM bypass. While enabled, a silent-audio background hold keeps RemoteCall and the pan-polling loop alive. See [`Docs/MILKYWAY.md`](../Docs/MILKYWAY.md). |
| **Cylinder** 2.0.0 | `com.hayaralv.demo.cylinder` | Full Jinsb/ios-cylinder page-swipe engine: 71 effects (9 built-in + 62 Lua), including Cube, Cylinder, Vortex, Rubik's Cube and Turn. Core Animation/UIUpdateLink is installed in SpringBoard through RemoteCall; no code is injected. Requires build `>=49`. Live-verified: Cube and `ViktorX11/Turn`, including cleanup. |

All native visuals register `on_cleanup` and `onPrefs` (their parameters apply live while dragging sliders) and remove their effect when the toggle is switched off. With `background: persist`, the native effect stays in SpringBoard while Sileo-lite is backgrounded, so it is visible on the Home Screen or Lock Screen. RemoteCall and the kernel carrier are still detached safely, **except MilkyWay**: its window session deliberately keeps them alive with a silent-audio hold so title-bar dragging can continue. If the app is force-killed, native effects can remain until SpringBoard resprings; Gravity's `shake` mode restores icons on a second shake. Gravity 2.0.1, AniTime, Snow, Icon Shapes, Status Clock, Status Bar Colors, Island Glow, SpringBoard Layout, Floating Dock, MilkyWay and Cylinder record cleanup that could not run while RemoteCall was detached and repeat it after reconnect; a disabled package is force-stopped on the next connection. The lifecycle fix also prevents a `connect`/`suspend` race that previously left the RemoteCall session unusable after a quick background/foreground cycle and blocked AniTime/Gravity cleanup. Gravity's tilt/shake path samples CoreMotion at 20 Hz, triggers above 0.5 g and pushes upward so icons visibly react even after they have settled at the bottom.

Cylinder 2.0.0 is a **full engine port**, not one of the JavaScript compatibility ports. The target compiles the ios-cylinder `cylinder.m`, `cylinder_recorder.m`, Lua 5.5.1 and the embedded 74-entry script bundle; the package only chooses one of the 71 effects. The engine contacts SpringBoard over `CHRemote`, records or bakes the effect, and installs Core Animation keyframes with `UIUpdateLink`. No code runs inside SpringBoard's process and no Jinsb assembly runtime is involved. The effect is installed once and stays while Sileo-lite is backgrounded; it is removed by disabling the tweak, by a respring, or by the reconnect force-stop fallback. The Jinsb in-SpringBoard driver's automatic relayout/multi-display logic is not ported, so a changed Home Screen layout can require re-applying the tweak. Only Cube and `ViktorX11/Turn` were applied live in build 49; the other 69 effects were compiled and their catalog was tested, not individually rendered on the device.

Sileo Orbit uses `SileoLiteOrbit.h`. With an empty `customPNG` it loads the app's own icon; otherwise it uses the normalized PNG chosen in **Change → Custom PNG**. `SileoImageStorage` checks the PNG, downsamples and fits it into a transparent 512×512 canvas, so source pixels or aspect ratio never affect the displayed frame; only the built-in `size` slider does. The bytes are sent to SpringBoard as PNG data, so SpringBoard never reads another process's sandbox. Its overlay window is non-interactive and its cleanup hides the window, drops the root controller and removes the retained session.

AniTime uses `AnimeClock.h` from Larp. It finds `CSProminentDisplayView`/`CSProminentTimeView`, overlays the bundled FlexClock GIF digits and updates them with a native timer; system time is not modified. The 22 original GIFs and their notice/license are bundled from Larp's `FlexClock` folder. Apply, then lock the phone to see it; cleanup restores native time rendering.


## Install and use

The only delivery path is the embedded **Sileo-lite Library** source (`https://hayaralv.github.io/Sileo-lite/repo/`). On a clean installation open **Packages** and install a visual from the catalog; the app itself ships no `.deb` resources.

The retired one-shot Open Settings/Open Safari packages, LumenCore/AuroraAccent fixtures and the experimental Icon Bounce visual were removed from the published repository and sources. Sileo-lite automatically removes those known packages if an earlier build installed them, and prunes queue actions for packages that no longer exist. Cylinder was restored in build 49 as a full native engine port and is no longer in that retired set. Gravity 2.0.1 remains available as an update over an older installed Gravity, and Icon Shapes 1.1.0 replaces 1.0.0.

For a persistent visual: install it, start Kernel R/W + RemoteCall in **Runtime**, then switch the tweak on in its **Packages** card. Change parameters with **Change** in the package card or Sileo-lite Options. Go to the Home Screen (or Lock Screen for AniTime) to see the effect.

## Sources and rebuild

Sources: `DemoTweaks/Sources/<Name>/SileoLite/` (`manifest.json` and `main.js`). Native C core: `Sileo-lite/Sources/Larp-iOS-main/lara/Customization/` and `.../lara/classes/TweakLoader.m` + `.../tweaks/`; the original Sileo Orbit implementation is `.../Customization/SileoLiteOrbit.h`; AniTime is `.../Customization/AnimeClock.h` with GIF resources under `.../lara/Resources/FlexClock`. Cylinder's full engine, Lua 5.5.1 and `CylinderScripts.json` are under `Sileo-lite/Sources/ios-cylinder-main/Cyanide/tweaks/`; its only Sileo-lite adapter is `SileoLiteCylinderCompat.h`.

There are no checked-in build-output `.deb` files here. To compile one manually into a temporary directory:

```sh
mkdir -p build/package-output
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/SileoOrbit \
  build/package-output/DemoSileoOrbit-1.1.0.deb --depends "firmware (>= 27.0)"
```

To rebuild all 57 package sources into the static repository:

```sh
python3 Tools/build_library_site.py
```

That script compiles each source, verifies the manifest and control metadata, writes `site/repo/Packages` and `site/repo/debs/`, updates `site/library.json`, and regenerates the package list on the repository landing page. Then publish `site/` to the `gh-pages` branch.

All visuals require a live Kernel R/W + SpringBoard RemoteCall session. Installation alone does not execute them. Kernel R/W, RemoteCall and SpringBoard animation code can restart SpringBoard, leave icons temporarily displaced or cause a kernel panic. v1.0.0 is stable for tested workflows; known lara limitations remain.

Public library: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).
