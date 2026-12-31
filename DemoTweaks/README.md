# Sileo-lite visual tweaks

These are real JavaScript tweaks packaged as `.deb` files. Visuals call native SpringBoard code through Sileo-lite's `Kernel R/W + RemoteCall` runtime; they are not screenshots, local SwiftUI animations or console-only demos.

The app bundle contains **no `.deb` files**. The 13 packages below are built from these sources and published only through the **Sileo-lite Library** repository at [hayaralv.github.io/Sileo-lite/repo/](https://hayaralv.github.io/Sileo-lite/repo/).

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

All native visuals register `on_cleanup` and `onPrefs` (their parameters apply live while dragging sliders) and remove their effect when the toggle is switched off. With `background: persist`, the native effect stays in SpringBoard while Sileo-lite is backgrounded, so it is visible on the Home Screen or Lock Screen. RemoteCall and the kernel carrier are still detached safely. If the app is force-killed, native effects can remain until SpringBoard resprings; Gravity's `shake` mode restores icons on a second shake. Gravity 2.0.1, AniTime, Snow, Icon Shapes, Status Clock, Status Bar Colors and Island Glow record cleanup that could not run while RemoteCall was detached and repeat it after reconnect; a disabled package is force-stopped on the next connection. The lifecycle fix also prevents a `connect`/`suspend` race that previously left the RemoteCall session unusable after a quick background/foreground cycle and blocked AniTime/Gravity cleanup. Gravity's tilt/shake path samples CoreMotion at 20 Hz, triggers above 0.5 g and pushes upward so icons visibly react even after they have settled at the bottom.

Sileo Orbit uses `SileoLiteOrbit.h`. With an empty `customPNG` it loads the app's own icon; otherwise it uses the normalized PNG chosen in **Change → Custom PNG**. `SileoImageStorage` checks the PNG, downsamples and fits it into a transparent 512×512 canvas, so source pixels or aspect ratio never affect the displayed frame; only the built-in `size` slider does. The bytes are sent to SpringBoard as PNG data, so SpringBoard never reads another process's sandbox. Its overlay window is non-interactive and its cleanup hides the window, drops the root controller and removes the retained session.

AniTime uses `AnimeClock.h` from Larp. It finds `CSProminentDisplayView`/`CSProminentTimeView`, overlays the bundled FlexClock GIF digits and updates them with a native timer; system time is not modified. The 22 original GIFs and their notice/license are bundled from Larp's `FlexClock` folder. Apply, then lock the phone to see it; cleanup restores native time rendering.


## Cyanide / Lightsaber JS tweaks (adapted)

These five ready-made scripts are ported from MinePlayer16/Lightsaber with their original authorship and versions, packaged as regular Sileo-lite `.deb` packages:

| Package | ID | What it does |
|---|---|---|
| **Hide Dock** 1.0.5 | `lightsaber.hide-dock` | Hides the dock background on the Home Screen (also hides dock icons; respring to restore). |
| **Dock Color** 1.0.0 | `lightsaber.dock-color` | Colors the dock background; the `dockColor` color field applies live. |
| **Hide Search Pill** 1.0.6 | `lightsaber.hide-search-pill` | Hides the Home Screen search pill on legacy paths; logs when the view is absent on newer iOS. |
| **Floating Icons** 1.0.1 | `lightsaber.floating-icons` | Adds Core Animation floating motion to Home Screen and dock icons; four sliders apply live. |
| **Dump Views** 1.0.0 | `lightsaber.dump-views` | Diagnostic: after a configurable delay writes visible SpringBoard window trees to `/tmp`. |

The upstream **Hide Home Bar** script is intentionally not published: it calls `dz_zero_system_file_page`, which Sileo-lite's static analyzer blocks (VFS page zeroing is disabled). These tweaks require the same active Kernel R/W + RemoteCall session as the native visuals.

## Install and use

The only delivery path is the embedded **Sileo-lite Library** source (`https://hayaralv.github.io/Sileo-lite/repo/`). On a clean installation open **Packages** and install a visual from the catalog; the app itself ships no `.deb` resources.

The retired one-shot Open Settings/Open Safari packages, LumenCore/AuroraAccent fixtures and the experimental Icon Bounce/Cylinder visuals were removed from the published repository and sources. Sileo-lite automatically removes those known packages if an earlier build installed them, and prunes queue actions for packages that no longer exist. Gravity 2.0.1 remains available as an update over an older installed Gravity, and Icon Shapes 1.1.0 replaces 1.0.0.

For a persistent visual: install it, start Kernel R/W + RemoteCall in **Runtime**, then switch the tweak on in its **Packages** card. Change parameters with **Change** in the package card or Sileo-lite Options. Go to the Home Screen (or Lock Screen for AniTime) to see the effect.

## Sources and rebuild

Sources: `DemoTweaks/Sources/<Name>/SileoLite/` (`manifest.json` and `main.js`). Native C core: `Sileo-lite/Sources/Larp-iOS-main/lara/Customization/` and `.../lara/classes/TweakLoader.m` + `.../tweaks/`; the original Sileo Orbit implementation is `.../Customization/SileoLiteOrbit.h`; AniTime is `.../Customization/AnimeClock.h` with GIF resources under `.../lara/Resources/FlexClock`.

There are no checked-in build-output `.deb` files here. To compile one manually into a temporary directory:

```sh
mkdir -p build/package-output
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/SileoOrbit \
  build/package-output/DemoSileoOrbit-1.1.0.deb --depends "firmware (>= 27.0)"
```

To rebuild all 13 packages and publish them to the static repository:

```sh
python3 Tools/build_library_site.py
```

That script compiles each source, verifies the manifest and control metadata, writes `site/repo/Packages` and `site/repo/debs/`, updates `site/library.json`, and regenerates the package list on the repository landing page. Then publish `site/` to the `gh-pages` branch.

All visuals require a live Kernel R/W + SpringBoard RemoteCall session. Installation alone does not execute them. Kernel R/W, RemoteCall and SpringBoard animation code can restart SpringBoard, leave icons temporarily displaced or cause a kernel panic. v1.0.0 is stable for tested workflows; known lara limitations remain.

Public library: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).
