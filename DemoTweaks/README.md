# Sileo-lite visual tweaks

These are real JavaScript tweaks packaged as `.deb` files. Visuals call native SpringBoard code through Sileo-lite's `Kernel R/W + RemoteCall` runtime; they are not screenshots, local SwiftUI animations or console-only demos.

The app bundle contains **no `.deb` files**. The six visuals below are built from these sources and published only through the **Sileo-lite Library** repository at [hayaralv.github.io/Sileo-lite/repo/](https://hayaralv.github.io/Sileo-lite/repo/).

## Visual tweaks (persistent, `background: persist`)

| Package | ID | What it does |
|---|---|---|
| **Sileo-lite Demo: Gravity** 2.0.1 | `com.hayaralv.demo.gravity` | Tilt with 20 Hz CoreMotion and upward shake impulses, one-way fall, or shake toggle; strength/bounce sliders. Live test (2.0.0): 35 Home Screen icons, `Tilt & Shake enabled`, cleanup restores them. |
| **Sileo-lite Demo: Snow** 1.0.0 | `com.hayaralv.demo.snow` | Native CAEmitter snowfall on the Home Screen; density, flake size, speed and full-screen spawning. |
| **Sileo-lite Demo: Icon Shapes** 1.0.0 | `com.hayaralv.demo.iconshapes` | Masks loaded Home Screen icons into `circle`, `heart` or `tripleDrop`; live test applied it to 13 icons and restored originals. |
| **Sileo-lite Demo: Icon Bounce** 1.0.0 | `com.hayaralv.demo.iconbounce` | Continuous staggered bounce/wiggle animation on Home Screen and Dock icons; `lift` slider. |
| **Sileo-lite Demo: Cylinder** 1.0.0 | `com.hayaralv.demo.cylinder` | Static cylinder perspective for Home Screen icons; rotation and reversed curve. |
| **Sileo-lite Visual: Sileo Orbit** 1.0.0 | `com.hayaralv.demo.sileoorbit` | Original Sileo-lite effect: the app's real icon is transferred into a touch-through SpringBoard overlay and drifts across the screen with two Core Animation paths. Travel time, icon size and screen coverage are configurable. |

All six register `on_cleanup` and remove their effect when the toggle is switched off. With `background: persist`, the native effect stays in SpringBoard while Sileo-lite is backgrounded, so it is visible on the Home Screen. RemoteCall and the kernel carrier are still detached safely. If the app is force-killed, native effects can remain until SpringBoard resprings; Gravity's `shake` mode restores icons on a second shake. Gravity 2.0.1 also records a cleanup that could not run while RemoteCall was detached and repeats it after reconnect; a disabled Gravity package is force-stopped on the next connection. Its tilt/shake path samples CoreMotion at 20 Hz, triggers above 0.5 g and pushes upward so icons visibly react even after they have settled at the bottom.

Sileo Orbit uses `SileoLiteOrbit.h`. The icon is loaded from the app's own bundle and sent to SpringBoard as PNG data, so SpringBoard never reads another process's sandbox. Its overlay window is non-interactive and its cleanup hides the window, drops the root controller and removes the retained session.

## Install and use

The only delivery path is the embedded **Sileo-lite Library** source (`https://hayaralv.github.io/Sileo-lite/repo/`). On a clean installation open **Packages** and install a visual from the catalog; the app itself ships no `.deb` resources.

The retired one-shot Open Settings/Open Safari packages and LumenCore/AuroraAccent fixtures were removed from the published repository. Sileo-lite automatically removes those known test-only packages if an earlier build installed them, and prunes queue actions for packages that no longer exist. Gravity 2.0.1 remains available as an update over an older installed Gravity.

For a persistent visual: install it, open **Runtime**, start Kernel R/W + RemoteCall, then switch the tweak on. Change parameters with **Change** in the package card or Sileo-lite Options. Go to the Home Screen to see the effect.

## Sources and rebuild

Sources: `DemoTweaks/Sources/<Name>/SileoLite/` (`manifest.json` and `main.js`). Native C core: `Sileo-lite/Sources/Larp-iOS-main/lara/Customization/` and `.../lara/classes/TweakLoader.m` + `.../tweaks/`; the original Sileo Orbit implementation is `.../Customization/SileoLiteOrbit.h`.

There are no checked-in build-output `.deb` files here. To compile one manually into a temporary directory:

```sh
mkdir -p build/package-output
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/SileoOrbit \
  build/package-output/DemoSileoOrbit-1.0.0.deb --depends "firmware (>= 27.0)"
```

To rebuild all six packages and publish them to the static repository:

```sh
python3 Tools/build_library_site.py
```

That script compiles each source, verifies the manifest and control metadata, writes `site/repo/Packages` and `site/repo/debs/`, updates `site/library.json`, and regenerates the package list on the repository landing page. Then publish `site/` to the `gh-pages` branch.

All visuals require a live Kernel R/W + SpringBoard RemoteCall session. Installation alone does not execute them. Kernel R/W, RemoteCall and SpringBoard animation code can restart SpringBoard, leave icons temporarily displaced or cause a kernel panic in this beta.

Public library: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).
