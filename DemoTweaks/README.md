# Sileo-lite demo `.deb` tweaks

These are real JavaScript tweaks packaged as `.deb` files. Visual demos call native SpringBoard code through Sileo-lite's `Kernel R/W + RemoteCall` runtime; they are not screenshots, local SwiftUI animations or console-only demos.

## Visual tweaks (persistent, `background: persist`)

| Package | ID | What it does |
|---|---|---|
| **Sileo-lite Demo: Gravity** 2.0.0 | `com.hayaralv.demo.gravity` | New Larp Gravity core: `tilt` (CoreMotion), `fall` or `shake` toggle; strength/bounce sliders. Live test: 35 Home Screen icons, `Tilt & Shake enabled`, cleanup restores them. |
| **Sileo-lite Demo: Snow** 1.0.0 | `com.hayaralv.demo.snow` | Native CAEmitter snowfall on the Home Screen; density, flake size, speed and full-screen spawning. |
| **Sileo-lite Demo: Icon Shapes** 1.0.0 | `com.hayaralv.demo.iconshapes` | Masks loaded Home Screen icons into `circle`, `heart` or `tripleDrop`; live test applied it to 13 icons and restored originals. |
| **Sileo-lite Demo: Icon Bounce** 1.0.0 | `com.hayaralv.demo.iconbounce` | Continuous staggered bounce/wiggle animation on Home Screen and Dock icons; `lift` slider. |
| **Sileo-lite Demo: Cylinder** 1.0.0 | `com.hayaralv.demo.cylinder` | Static cylinder perspective for Home Screen icons; rotation and reversed curve. |

All five register `on_cleanup` and remove their effect when the toggle is switched off. With `background: persist`, the native effect stays in SpringBoard while Sileo-lite is backgrounded, so it is actually visible on the Home Screen. RemoteCall and the kernel carrier are still detached safely. If the app is force-killed, native effects can remain until SpringBoard resprings; Gravity's `shake` mode restores icons on a second shake.

## One-shot actions

- **Sileo-lite Demo: Open Settings** 1.2.0 (`com.hayaralv.demo.openapp`, `activation: action`) — calls SpringBoard `UIApplication.openURL:options:completionHandler:` with a configurable URL.
- **Sileo-lite Demo: Open Safari** 1.2.0 (`com.hayaralv.demo.opensafari`, `activation: action`) — same path, opens the project page by default.

One-shot actions show **Run**; they never persist an enabled flag and never replay after reconnect.

## Install and use

The primary route is the embedded **Sileo-lite Library** source (`https://hayaralv.github.io/Sileo-lite/repo/`). Packages are installed after app installation through the normal repository/package UI. The IPA currently also includes these `.deb` files under **Runtime → Bundled Demo Tweaks** as a temporary test fallback.

For a persistent visual: install it, open **Runtime**, start Kernel R/W + RemoteCall, then switch the tweak on. Change parameters with **Change** in the package card or Sileo-lite Options. Go to the Home Screen to see the effect. For one-shot actions press **Run**.

## Sources and rebuild

Sources: `DemoTweaks/Sources/<Name>/SileoLite/` (`manifest.json` and `main.js`). Native C core: `Sileo-lite/Sources/Larp-iOS-main/lara/Customization/` and `.../lara/classes/TweakLoader.m` + `.../tweaks/`.

```sh
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/Gravity \
  DemoTweaks/Packages/DemoGravity-2.0.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/Snow \
  DemoTweaks/Packages/DemoSnow-1.0.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/IconShapes \
  DemoTweaks/Packages/DemoIconShapes-1.0.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/IconBounce \
  DemoTweaks/Packages/DemoIconBounce-1.0.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/Cylinder \
  DemoTweaks/Packages/DemoCylinder-1.0.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenApp \
  DemoTweaks/Packages/DemoOpenApp-1.2.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenSafari \
  DemoTweaks/Packages/DemoOpenSafari-1.2.0.deb --depends "firmware (>= 27.0)"
```

All require a live Kernel R/W + SpringBoard RemoteCall session. Installation alone does not execute them. Kernel R/W, RemoteCall and SpringBoard animation code can restart SpringBoard, leave icons temporarily displaced or cause a kernel panic in this beta.

Public library: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/). Rebuild the catalog with:

```sh
python3 Tools/build_library_site.py
```
