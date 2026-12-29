# Sileo-lite demo `.deb` tweaks

These are real JavaScript tweaks packaged as `.deb` files. They execute inside SpringBoard through Sileo-lite's Kernel R/W + RemoteCall runtime; they are not screenshots or console-only demos.

- **Sileo-lite Demo: Open App** (`com.hayaralv.demo.openapp`) — opens the configured app bundle ID, by default Settings. The app ID is editable in the tweak's configuration.
- **Sileo-lite Demo: Open Safari** (`com.hayaralv.demo.opensafari`) — opens Safari by default, also with an editable bundle ID.

The app bundles prebuilt copies under `DemoTweaks/Packages`. On the Runtime tab use **Demo .deb Tweaks** to review and install them, then enable the toggle in **Installed JS Tweaks**.

These demos are experimental and depend on private SpringBoard classes. They use `SBApplicationController` to find the target app and `SBUIController` to activate it. Make sure the target bundle ID is installed; failures are recorded in Sileo-lite's Logs.

Sources live under `DemoTweaks/Sources`. To rebuild:

```sh
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenApp DemoTweaks/Packages/DemoOpenApp-1.0.0.deb --depends "firmware (>= 27.0)"
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/OpenSafari DemoTweaks/Packages/DemoOpenSafari-1.0.0.deb --depends "firmware (>= 27.0)"
```

Both packages require a live Kernel R/W and SpringBoard RemoteCall session. Enabling one in Sileo-lite is an explicit action; installation alone does not execute it. Kernel R/W and RemoteCall may restart SpringBoard or cause a kernel panic in this beta.
