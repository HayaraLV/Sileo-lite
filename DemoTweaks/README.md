# Sileo-lite demo `.deb` tweaks

These are real JavaScript tweaks packaged as `.deb` files. They execute inside SpringBoard through Sileo-lite's Kernel R/W + RemoteCall runtime; they are not screenshots or console-only demos.

- **Sileo-lite Demo: Open Settings** (`com.hayaralv.demo.openapp`) — asks SpringBoard's `UIApplication.openURL:options:completionHandler:` to open the Settings URL scheme by default. The URL is editable in the tweak's configuration.
- **Sileo-lite Demo: Open Safari** (`com.hayaralv.demo.opensafari`) — opens the project page in Safari by default through the same `UIApplication.openURL:options:completionHandler:` bridge; the URL is editable.

The app bundles prebuilt copies under `DemoTweaks/Packages`. On the Runtime tab use **Demo .deb Tweaks** to review and install them, then enable the toggle in **Installed JS Tweaks**.

These demos are experimental. They use SpringBoard's `UIApplication.openURL:options:completionHandler:` via lara RemoteCall; failures are recorded in Sileo-lite's Logs. A live opt-in test confirmed that this call launches MobileSafari.

Sources live under `DemoTweaks/Sources`. To rebuild:

```sh
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenApp DemoTweaks/Packages/DemoOpenApp-1.1.1.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenSafari DemoTweaks/Packages/DemoOpenSafari-1.1.1.deb --depends "firmware (>= 27.0)"
```

Both packages require a live Kernel R/W and SpringBoard RemoteCall session. Enabling one in Sileo-lite is an explicit action; installation alone does not execute it. Kernel R/W and RemoteCall may restart SpringBoard or cause a kernel panic in this beta.
