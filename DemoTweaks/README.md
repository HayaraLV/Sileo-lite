# Sileo-lite demo `.deb` tweaks

These are real JavaScript tweaks packaged as `.deb` files. They execute against SpringBoard through Sileo-lite's Kernel R/W + RemoteCall runtime; they are not screenshots or console-only demos.

- **Sileo-lite Demo: Gravity** (`com.hayaralv.demo.gravity`, 1.0.0, `activation: persistent`) — uses the checked-in lara Gravity Lite core through the `sileo_gravity_*` JS bridge. It applies real UIKit physics behaviors to Home Screen icons. Runtime keeps a switch and exposes Include Dock, Allows Rotation and sliders for magnitude, bounce, friction, resistance and angular resistance. `on_cleanup` calls `sileo_gravity_stop()` so toggling off, backgrounding or teardown restores icon positions.
- **Sileo-lite Demo: Open Settings** (`com.hayaralv.demo.openapp`, 1.2.0, `activation: action`) — asks SpringBoard's `UIApplication.openURL:options:completionHandler:` to open the Settings URL scheme by default. The URL is editable in the package's **Change** screen.
- **Sileo-lite Demo: Open Safari** (`com.hayaralv.demo.opensafari`, 1.2.0, `activation: action`) — opens the project page in Safari by default through the same `UIApplication.openURL:options:completionHandler:` bridge; the URL is editable.

The app bundles prebuilt copies under `DemoTweaks/Packages`. On the Runtime tab use **Bundled Demo Tweaks** to review and install them. One-shot actions then show **Run**; persistent Gravity shows an on/off switch. No switch is stored for one-shot actions, and they never replay automatically after a reconnect.

These demos are experimental. Open Settings/Safari uses SpringBoard's `UIApplication.openURL:options:completionHandler:` via lara RemoteCall; failures are recorded in Sileo-lite's Logs. A live opt-in test confirmed that this call launches MobileSafari. A live Gravity test confirmed 9 captured Home Screen icons, real physics behaviors and restoration through the JS cleanup hook.

Sources live under `DemoTweaks/Sources/<name>/SileoLite/` (`manifest.json` and `main.js`). To rebuild:

```sh
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/Gravity DemoTweaks/Packages/DemoGravity-1.0.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenApp DemoTweaks/Packages/DemoOpenApp-1.2.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenSafari DemoTweaks/Packages/DemoOpenSafari-1.2.0.deb --depends "firmware (>= 27.0)"
```

All three packages require a live Kernel R/W and SpringBoard RemoteCall session. Enabling or running one in Sileo-lite is an explicit action; installation alone does not execute it. Kernel R/W, RemoteCall and physical SpringBoard animations can restart SpringBoard, leave icons temporarily displaced or cause a kernel panic in this beta.

The same packages are published at [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/), together with `library.json` and a Debian-style repository. Rebuild that catalog with:

```sh
python3 Tools/build_library_site.py
```
