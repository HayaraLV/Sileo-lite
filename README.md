<p align="center">
  <img src="site/assets/icon.png" width="132" alt="Sileo-lite">
</p>

<h1 align="center">Sileo-lite</h1>
<p align="center">🌐 <b>English</b> · <a href="README_RU.md">Русский</a></p>

<p align="center"><b>Your iPhone. Your rules. Your iOS 27.</b></p>
<p align="center">A native tweak manager, a JavaScript runtime, and real SpringBoard control — all in one app.</p>

<p align="center">
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/tag/v2.1.0"><img src="https://img.shields.io/badge/release-v2.1.0-2CB1BE?style=for-the-badge" alt="Release"></a>
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/tag/v2.1.0"><img src="https://img.shields.io/badge/build-58-7C5CFF?style=for-the-badge" alt="Build 58"></a>
  <img src="https://img.shields.io/badge/iOS-27-111827?style=for-the-badge&logo=apple&logoColor=white" alt="iOS 27">
  <img src="https://img.shields.io/badge/tests-136%20passed-22C55E?style=for-the-badge" alt="136 tests passed">
</p>

<p align="center">
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/download/v2.1.0/Sileo-lite-v2.1.0-build58-unsigned.ipa">⬇️ Unsigned IPA</a>
  &nbsp;·&nbsp;
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/download/v2.1.0/Sileo-lite-v2.1.0-build58-unsigned.ipa.sha256">🔐 SHA-256</a>
  &nbsp;·&nbsp;
  <a href="CHANGELOG.md">📖 Changelog</a>
  &nbsp;·&nbsp;
  <a href="Docs/ROADMAP.md">🗺️ Roadmap</a>
</p>

> [!WARNING]
> **Unsigned IPA.** The file is not signed: install it with your own signing/sideloading workflow. Kernel features can cause a respring or a panic; use a test device and backups. The base repository contains **58 packages** — 12 visuals, 45 ports and the Cask 3 native plugin; not every one has been individually live-tested.

> [!NOTE]
> **2.3.6 (build 66) Tester Build Reborn** is a local build for the tester devices. It is documented in the [changelog](CHANGELOG.md), but its IPA is not attached to a GitHub Release; the public download remains **2.1.0 (build 58)**.

## ✨ What's new in 2.1.0

- **Ultimate Access, refined.** Developer Studio, Premium Library, advanced tools and early features now feel like one clear layer. Ultimate and Ultimate Pro unlock it; Tester gets the complete feature set.
- **Easy access for everyone.** Non-owners now have a direct **Import License** row in Settings → About. The owner gets a dedicated access manager to issue, list and revoke access without leaving the app.
- **Access manager, finished.** The owner sees every access code in full with **FREE / USED / REVOKED** labels and usage counts, can copy one with a tap, use **Copy All**, or share and revoke from the same screen.
- **Fresh Featured feed.** The first tab now opens on the 2.1.0 editorial layout: SystemUI, Developer Studio, Premium Library and the classic visual catalogue.
- **Folder-picker fix included.** Existing Project… and Import Folder work reliably on iOS 27.
- **Verified.** Signed Debug, unsigned Release and the test target build cleanly; **136 unit tests** on iPhone 14 Pro, 13 opt-in live tests skipped, **0 failures**.

## 🧩 What Sileo-lite can do

| | Capability |
|---|---|
| 🧪 | **Kernel R/W + RemoteCall** — real SpringBoard calls, cleanup and a safe lifecycle. |
| 🧑‍💻 | **Developer Studio** — projects, file browser, editor, `.deb` building and auto-install. |
| ✨ | **SystemUI** — Control Center, Dynamic Island, Lock Screen, Dock, Status Bar and Core Animation. |
| 🎨 | **58 ready packages** — 12 visuals, 45 ports and the Cask 3 native port for iOS 27: Gravity, Snow, Cylinder, Cask and more. |
| 🛡️ | **AppIntegrityGuard** — debug/instrumentation checks and paid-feature revocation on tamper. |
| ⚡ | **Featured** — a native feed that can be updated without rebuilding the app. |
| 📦 | **Built-in library** — 58 packages, install order and transparent compatibility limits. |
| 🪄 | **Cask 3** — Ryan Nair’s table animation port: 16 styles, duration and animate-while-scrolling; in-process engine for Sileo-lite tables. |
| 💎 | **Ultimate / Ultimate Pro** — additional tools, Premium Library and future experimental features. |

## 📚 Documentation

- [🧑‍💻 Tweak Authoring Guide](Docs/TWEAK_AUTHORING.md)
- [🧩 SystemUI API](Docs/SYSTEM_UI_API.md)
- [🧰 Developer Studio](Docs/DEVELOPER_STUDIO.md)
- [🔑 Ultimate Access](Docs/ULTIMATE_ACCESS.md)
- [🧪 Testing and Limitations](Docs/TESTING.md)
- [🗺️ Roadmap](Docs/ROADMAP.md)

**Support:** all devices on **iOS 27.0–27.2.1** (arm64). Build 66 was verified on **iPhone 14 Pro**; iPhone 16 Pro was not tested in this run. Public library and welcome site: [hayaralv.github.io/Sileo-lite](https://hayaralv.github.io/Sileo-lite/). Base repository: **58 packages** (12 visuals + 45 ports + Cask 3); not every ported tweak has been individually verified. **Developer — HayaraLV.**

## For Tweak Developers

**All tweak-authoring documentation is in [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).** It covers every supported approach and feature:

- `action` and `persistent` JavaScript tweaks, `config`, `on_cleanup` and `background: persist`;
- **background interactive overlay** — `"background": "hold"` keeps the process and RemoteCall alive while a JS overlay is needed on the Home Screen or over apps; closing it calls `backgroundHold(false)`. Build 47 live check, contract and limitations — in [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md);
- **Ultimate Access** — unlocks Developer Studio, Premium Library and additional tools; import a licence in Settings → About → Import License — [`Docs/ULTIMATE_ACCESS.md`](Docs/ULTIMATE_ACCESS.md);
- **Developer Studio (Ultimate / Ultimate Pro)** — local projects, file tree, text editor with manifest JSON validation and real `.deb` builds; details and limitations — [`Docs/DEVELOPER_STUDIO.md`](Docs/DEVELOPER_STUDIO.md);
- all native visual bridge functions: Gravity (tilt/fall/shake), Snow, Icon Shapes (circle/heart/square/custom PNG mask), Sileo Orbit (including custom PNG), AniTime, Status Clock, Status Bar Colors, Island Glow, plus SpringBoard Layout (Dock/grid/labels via Cyanide SBCustomizer), experimental iPad-style Floating Dock and MilkyWay Windows (RemoteCall-only draggable windows) — with parameters and ranges;
- **dragging an object on SpringBoard** — a documented RemoteCall-only path: MilkyWay creates real `UIWindow`s with an app scene, drags a window by its title bar and releases it without dylib injection; recipe, JS bridge and limitations — in [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md) and [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md). This is a closed experimental path, not a stable public API;
- integer `config` fields (`integer`) for counters: fractional values such as `5.33`/`6.78` are rejected by manifest/config validation;
- crash recovery after a detected Runtime failure, explicit **Disable All Tweaks / Enable All Tweaks**, and immediate application of the chosen accent — in the current unreleased branch after v1.3.0;
- custom visuals through `r_msg2`/RemoteCall;
- `.deb` building, installation from the built-in source or locally, and publishing to the library;
- tests, limitations and the pre-release checklist.

Ready-made examples with manifest and `main.js`: [`DemoTweaks/Sources`](DemoTweaks/Sources). Ported packages with sources, provenance and limitations — [`DemoTweaks/Sources/Ports`](DemoTweaks/Sources/Ports) and [`Docs/PORTED_TWEAKS.md`](Docs/PORTED_TWEAKS.md). If you only need a finished effect, use a native visual bridge; if you need your own logic, use JavaScript + RemoteCall.

## What Actually Works

- **Kernel R/W** — `KernelRWBridge` calls lara-f2 `ds_run()` / `ds_is_ready()` from `Engine/lara/kexploit`; signed offset profiles are loaded through `RemoteProfileUpdater`.
- **RemoteCall** — `RemoteCallBridge` creates a real `RemoteCall(process: "SpringBoard")` session, verifies it with a `getpid` call, serializes commands, applies timeouts, supports cancelling pending commands, idempotency keys and one limited recovery.
- **JavaScript tweaks** — uses lara `JSTweakEngine` / `JSTweakParams` (JavaScriptCore → RemoteCall). The manifest defines `activation`: `persistent` (switch, parameters, `on_cleanup`) or `action` (Run button, one-shot execution and engine release), plus `background`: `restore`, `persist` or `hold`. `config` parameters are compiled and passed into the runtime. Inline-script feeds get compatible APIs `cls`, `views`, `hook`, `always`, `onPrefs`, `onSwitch`, `backgroundHold`, `after`, `every`, `whenGone`, `pref` and `device`; method calls are proxied through a typed NSInvocation RemoteCall bridge.
- **Interactive background (`background: "hold"`)** — for JS overlays that need drag/buttons on the Home Screen. A named audio hold keeps the Sileo-lite process and RemoteCall alive; when the app goes to the background, only unaffected tweaks stop. Closing with `backgroundHold(false)` and disabling the package release the owner; if audio fails, the normal safe suspend is used. Live-verified on build 47: timers and coordinates kept changing in the background, returning to the app did not recreate the engine, and disabling/JS release confirmed `RemoteCall suspended for background`. This is not SpringBoard injection. See [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).
- **Jinsb/Cyanide sources** — JSON with `packages[].script`, per-package JSON (`file`) and `tweaks[]`/`scriptURL` are accepted as input and packaged into real `.deb` files with manifest and control before verification/installation; bare source URLs automatically find `repo.json`/`stable.json`. Supported `prefs` kinds: `switch`, `slider`, `number`, `integer`, `text`, `color`, `choice`, `note`. Compatibility: `always` is a real remote class_replaceMethod override (constant YES/NO IMP with turn/restore). Full method interception in `hook`, global `filter` and per-app injection are not implemented yet — some scripts may work only partially. Upstream `Hook/Inject/Pump/Bridge` sources now compile as the separate `JinsbEngine` target with a lara KRW adapter, but that library is not linked or armed.
- **Ported tweaks** — 57 entries from 8 listed sources are consolidated into 45 unique packages, each built as a standard `.deb` with manifest, config and `supportedBuilds: [">=45"]`. Import verifies published upstream SHA-256 hashes, keeps provenance and runs Esprima syntax checks on all scripts. These are packaging/metadata ports: scripts that depend on real SpringBoard hooks, `always`, or continuous background operation may work partially. Full list — [`Docs/PORTED_TWEAKS.md`](Docs/PORTED_TWEAKS.md).
- **Cylinder 2.0.0 (full Jinsb/ios-cylinder port)** — `cylinder.m`, `cylinder_recorder.m`, Lua 5.5.1 and `CylinderScripts.json` (74 entries: 62 Lua effects and 12 include modules) are built into the base target. The `com.hayaralv.demo.cylinder` package provides **71 effects** (9 built-in + 62 Lua), including Cube, Cylinder, Vortex, Rubik's Cube and Turn; choose one in **Change**. The engine bakes the effect into Core Animation keyframes and installs them in SpringBoard through `CHRemote`/RemoteCall with `UIUpdateLink`; no user code is injected into SpringBoard. The effect remains after the app goes to the background and is removed by disabling the tweak or a respring. Requires build `>=49`; Cube and Lua `ViktorX11/Turn` were live-verified. The other 69 effects were not individually tested. Sources and licenses are in `Sources/ios-cylinder-main`.
- **MilkyWay Windows (closed test)** — the `com.hayaralv.demo.milkyway` package opens up to four apps as real floating SpringBoard `UIWindow`s. A window is dragged by its title bar, has the real installed-app icon, minimizes to a pill with `–`, can be resized through `SystemUI.milkyway.resize`, focused for keyboard input, closed independently with `×`, and reopened with `open(index)`. RemoteCall-only implementation: no dylib injection, MobileSubstrate hooks or SPTM. While windows are active, a silent audio hold prevents iOS from sleeping the polling loop; details and limitations — [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md). Requires app build 42 or newer.
- **Ultimate Access (closed test)** — unlocks Developer Studio, Premium Library and future advanced tools; import a licence from Settings → About. Details — [`Docs/ULTIMATE_ACCESS.md`](Docs/ULTIMATE_ACCESS.md).
- **AppIntegrityGuard (build 49)** — sets `PT_DENY_ATTACH` at launch, checks tracing, `DYLD_INSERT_LIBRARIES`, the XCTest environment, loaded images and frida/substrate/ellekit paths. Tampering revokes paid Ultimate capabilities (free package management remains available); owner debugging is allowed with `SILEO_ALLOW_DEBUGGER=1`, and debug tamper simulation with `SILEO_SIMULATE_TAMPER=1`. This raises the cost of an attack; it is **not** absolute protection against dumping/decrypting or kernel-level patching.
- **Developer Studio (Ultimate / Ultimate Pro)** — tweak projects in `Application Support/SileoLite/developer-projects`, tree browsing, file creation, a UTF-8 editor with `manifest.json` validation, and `.deb` builds in Documents with auto-install into Packages. The built package is installed through local import; live preview and cloud features are future stages. Details — [`Docs/DEVELOPER_STUDIO.md`](Docs/DEVELOPER_STUDIO.md).
- **Live Sandbox** — a 45-second isolated run of one tweak with auto-disable and panic/respring/interrupted capture. Details — [`Docs/SANDBOX.md`](Docs/SANDBOX.md).
- **Third-party `.dylib` (closed test)** — `NativePluginHost` loads one schema 2 `.dylib` package via `dlopen` inside the Sileo-lite process, with a versioned C ABI, required `start`/`stop`, logging and app-local config. This is not SpringBoard/SPTM/MobileSubstrate injection; iOS still checks code signing. The plugin is disabled after installation, enabled only by the user, does not require RemoteCall and is restored on a normal launch under the failure guard. **On iOS 18+ `dlopen` of a dylib from the app data container is rejected as `code signature invalid` even with a valid development signature.** Cask 3 is therefore served by a compiled-in engine through a schema-2 package wrapper; its payload dylib is kept for a future injected loader. Contract and boundaries — [`Docs/NATIVE_PLUGINS.md`](Docs/NATIVE_PLUGINS.md).
- **Runtime in the “avatar” menu and the DEV tab** — the bottom Runtime tab and the unused News tab are gone; base tabs are Featured, Sources, Packages and Search. With the `developer-studio` capability (Developer Mode is not required since build 50), a separate bottom **Develop** tab (hammer) is added with projects/editor/`.deb` building; without the capability the tab is hidden. The tab refreshes at launch and on DeveloperMode/Ultimate notifications; the old Developer Studio item in **Settings → Sileo-lite** remains as a second entry point. In the Featured avatar menu only the **Runtime** section remains at the bottom: preflight checks already running Kernel R/W/RemoteCall and does not run `ds_run` again. Tweaks themselves are not shown here — enabling, disabling, running and configuring are in the package card in the **Packages** tab.
- **All Tweaks and accent** — the **All Off / All On** button is in the navigation bar of the **Packages** tab (and duplicated in Settings → Sileo-lite) with confirmation; disabling removes native effects even without a live JS engine. Changing the accent updates the window, navigation bars, buttons/cells and Featured cards immediately, without a restart; slider values are preserved when leaving the screen and when backgrounding.
- **First launch and languages** — the welcome sheet appears once after a successful bootstrap (not over an emergency alert); 35 Sileo language resources are added to the target with an English Base fallback.
- **Featured feed without an app update** — the first tab is filled from `site/featured.json` in the GitHub main branch: title, banners, announcements, repository cards, selected tweaks and buttons. The app fetches the JSON from a fixed URL with cache-busting, keeps the last successful copy in UserDefaults and shows a bundled fallback if there is no network. Announcements and links can be changed through GitHub without rebuilding the IPA; banners and icons live in `site/assets`. The original Featured view classes are now found correctly in the `Sileo_lite` module (the earlier lookup looked for `Sileo.` and left the tab empty). Format and examples — [`site/featured.json`](site/featured.json).
- **Lifecycle and kernel panic** — before respring/terminate and on background, an ordered teardown/disconnect of RemoteCall and `ds_fini()`/`ds_suspend_carrier()` is performed. After background, the carrier is restored via `ds_resume_carrier()`, RemoteCall is recreated, and `ds_run()` is not run again. Tweaks with `background: persist` (visuals) intentionally leave the native effect in SpringBoard so it is visible on the Home Screen; the others stop with `on_cleanup`. No uncontrolled synthetic SpringBoard worker/socket carrier is left when the app closes. **Safe Mode build 49:** the report shows the most recent tweak operation and a separate list of up to 12 recently active/affected tweaks; the text explicitly warns that the last operation is not proof of cause. Older records without a candidate list remain unchanged.
- **Sources pull-to-refresh** — fixed the iOS 27 crash caused by private KVC (`value(forKey: "_badge")`): refresh now uses only public `badgeValue`/`UIRefreshControl`. Also, `RepoManager` no longer crashes on duplicate package IDs: the catalog collapses by source+package, keeping the newest version. Verified with a real refresh path on the device.
- **Repositories** — HTTPS indexes: flat Debian `Packages` (plain/gzip/bzip2) and signed Sileo-lite `index.json` + detached Ed25519 `index.json.sig`. Real packages are parsed from the server response; the index cache is available offline.
- **Packages** — metadata, versions, dependencies/conflicts/Provides, SHA-256, `.deb` extraction (ar + tar, plain/gzip/bzip2), manifest verification, source, signature, architecture and minimum iOS.
- **Local `.deb` files** — **Settings → Sileo-lite → Import Local .deb…**: choose a file in Files or open it via AirDrop / “Open in Sileo-lite”. A `.deb` can also be placed in **Files → On My iPhone → Sileo-lite** and will appear in the same list. A local file goes through the same structural/manifest/static checks and mock sandbox; its SHA-256 is computed for the transaction and it is installed by the same transaction with backup/rollback. The source of a local file is always **Unknown**, installation requires explicit confirmation; Suspicious has a separate “Install Anyway”, Blocked is forbidden. The `.deb` itself is not downloaded from the network; missing dependencies are taken from installed packages or configured repositories.
- **Visual tweaks** — verified native bridges to real SpringBoard effects. The current branch’s standard repository contains twelve visual tweaks: **Gravity 2.0.1** (fall/tilt/shake-toggle via Larp CoreMotion/NSInvocation core; 20 Hz, upward shake impulses from 0.5 g), **Snow 1.0.0** (snow now falls from top to bottom across the full screen height instead of flying along the top edge), **Icon Shapes 1.1.0** (circle/heart/square/custom PNG mask; custom masks use the PNG alpha channel), **Sileo Orbit 1.1.0** (including custom PNG), **AniTime 1.0.0** (lock-screen character clock), **Status Clock 1.0.0** (status bar time format, including seconds), **Status Bar Colors 1.0.0** (Wi-Fi, cellular, network activity and battery colours), **Island Glow 1.0.0** (Dynamic Island glow colour, radius and intensity; requires Dynamic Island), **SpringBoard Layout 1.0.0** (Dock, grid and labels via Cyanide SBCustomizer), experimental **Floating Dock 1.0.0** (iPad-style Dock on iPhone), **MilkyWay Windows 1.0.0** (draggable app windows) and **Cylinder 2.0.0** (71 page-turn effects; full ios-cylinder/Jinsb engine on Lua 5.5.1, build `>=49`). Sileo Orbit moves an icon into a separate SpringBoard window and animates it across the screen with Core Animation; speed, size and coverage are configurable. Choosing **PNG** in Change now works by tapping the field row: an empty field opens the PNG picker, a filled one opens a replace/reset menu. The file is validated and normalized to a transparent 512×512 square preserving aspect ratio; only **Icon Size** (40–110 pt) sets its on-screen size. AniTime supports animated or static digits, seconds, height 40–200 pt, offset −100…+140 pt and tint. Every effect applies to real SpringBoard elements, has config parameters and `on_cleanup`, and survives the app going to the background. Cleanup is not lost when RemoteCall is disconnected: it is remembered and retried on the next connection; when the package is disabled, the stale effect is additionally removed by force-stop. Fixed the RemoteCall `connect`/`suspend` race that prevented AniTime and Gravity cleanup from reaching SpringBoard after a quick background/foreground cycle. Most effects’ original C code comes from `Sources/Larp-iOS-main`; Cylinder from `Sources/ios-cylinder-main` (full Jinsb port); Sileo Orbit is implemented in Sileo-lite through the same RemoteCall bridge. MilkyWay uses RemoteCall-only scene hosting and title polling, not SpringBoard hooks; see [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).
- **Queue like the original** — by default, installation, updates and Update All from the repository go through Sileo’s original confirmation queue instead of applying instantly. After a successful transaction, freshly installed persistent JS tweaks are enabled automatically; if Runtime is not running, the enabled flag is saved and the effect starts on the next connection. For the old manual-enable behaviour, choose **Settings → Sileo-lite → Tweak Activation → Package card switches**. Package card switches remain available in both modes.
- **Repository only** — the IPA no longer contains `.deb` files. The public v1.3.0 (build 34) shipped **13** packages: eight visuals and five adapted JS tweaks; those five were removed from the standard repository in the current branch. Public gh-pages and the local rebuild of the current branch contain **57** packages: **12** visuals and **45** ports. Cylinder returned in build 49 as a full engine port and requires `>=49`; SpringBoard Layout, Floating Dock, MilkyWay and all earlier ports require `>=45`. The old one-shot Open Settings/Open Safari demos, Lumen/Aurora test fixtures and **Icon Bounce** demo were removed from the repository and sources; packages installed by earlier builds are removed automatically on update. `Cylinder` is excluded from that retired list so the new version can update over the old one. Obsolete queue actions for vanished packages are dropped with a log entry. Sources, manifests and build commands — [`DemoTweaks`](DemoTweaks/README.md).
- **Built-in library** — the **Sileo-lite Library** source (`https://hayaralv.github.io/Sileo-lite/repo/`) is preconfigured and refreshes at launch; an HTML repository page is available at that address. In `Sileo install queue` mode (default), Install/Update/Replace and Update All go through the original Downloads popup with Confirm; in `Package card switches` mode the built-in buttons apply the action immediately without a popup. Other pending queue actions remain in both modes. The **Packages** tab and repository categories show every package in the catalog, including installed ones, without duplication. When the built-in library updates, its unsigned SHA pin refreshes automatically; user JSON sources with inline scripts (`packages[].script`, inline-script) are re-pinned the same way because their entire payload is in the index. For other user sources, a digest change still requires verification. The [site](https://hayaralv.github.io/Sileo-lite/) contains safe `.deb`s, `library.json` and `repo/Packages`. The welcome screen gets its greeting and list from the site and keeps a fallback without a network. Welcome installs nothing and starts no kernel. Any installed tweak with `config` gets a **Change** button; `color` uses the system color well, and `image` opens a PNG picker from Files with 512×512 normalization. For JS tweaks with `onPrefs`, parameters are applied live while dragging sliders; fields without a callback are saved on **Save**.
- **Transactions** — download, verification, analysis and extraction into staging before any changes; journal, atomic directory replacement, rollback and recovery on the next launch.
- **Security** — Esprima AST analysis of JavaScript and a separate mock sandbox on JavaScriptCore with a step limit. Verified / Trusted / Unknown / Suspicious / Blocked levels are not assigned merely from a repository’s name.
- **Screens** — the original Featured, Sources, Installed/Packages, Search, Package Details, Settings and the Downloads/Sileo queue popup. Runtime moved to the **Runtime** section of the Featured avatar menu. Tweaks are controlled from the installed package card in **Packages**: an enable/disable switch for persistent tweaks (if Runtime is not running, the app offers to start it), **Run** for action tweaks and **Change** for parameters. With the `developer-studio` capability (Developer Mode is not required since build 50), a fifth **Develop** tab appears (projects, editor, `.deb` builds); it lives outside Settings, but the same screen remains available in `Settings → Sileo-lite`. Settings retains the `Sileo-lite` section: Import Local .deb…, System Console, Logs, Security & Install Policy, Package Queue. The package menu contains `Sileo-lite: Inspect Security & Sandbox`, `Change Configuration` and `Sileo-lite Options` (configuration, verification report). In About, `Developer & Thanks` opens local acknowledgements without contacting Sileo servers. Everything uses the original Sileo tables, colours and icons.
- **Alternate icons** — the **Alternate Icons** button in the same menu now works: 26 official Sileo variants from the sources plus two variants based on 1024×1024 Larp/Terminus assets, for 28 switchable icons in total.
- **Branding** — visible Sileo labels are changed to Sileo-lite; internal class names are kept for compatibility with the original UI.
- **Logs** — categories, levels, timestamps, search, filters, details and text export.

## Build and Validation

Requires Xcode 26.6+ and a connected iPhone on **iOS 27.0–27.2.1** with a trusted developer certificate. Historically tested on iPhone 16 Pro and iPhone 14 Pro (both on iOS 27.2.1); build 60 was verified on the iPhone 14 Pro (SE 2 and iPhone Air are tester devices and were not connected for this run).

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived \
  -allowProvisioningUpdates build

xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived \
  -allowProvisioningUpdates build-for-testing
```

> [!CAUTION]
> **Do not run `xcodebuild test` with active Kernel R/W/RemoteCall or with tweaks enabled.** Installing the test runner over a live session has caused an `sbflush` panic and a device reboot. `build-for-testing` is safe for compilation but does not execute tests. Before a real test run, disable all tweaks and Runtime, wait for `RemoteCall suspended for background`, close the app, and use a clean device or a fresh install. The complete safe procedure is in [`Docs/TESTING.md`](Docs/TESTING.md).

The project has two apps (`Sileo-lite`, `Sileo-liteClassic`), two static Jinsb engine targets (`JinsbEngine`, `JinsbAppEngine1`) and the `Sileo-liteTests` bundle; the Simulator target was removed. Supported devices are all on iOS 27.0–27.2.1. For **build 66**, Reborn and Classic Release builds succeed; signed Debug build 66 installed. Cask 3 (Ryan Nair, Apache-2.0) is ported as an in-process table animation engine with all original styles; the 58th base-repo package enables it. On iPhone 14 Pro the engine started (stretch, 0.4 s, animateAlways=true) and animated 6 cells in the Develop table (counter 116→122), with no crash. Cask animates Sileo-lite/Classic tables only; app/SpringBoard injection is still unfinished. The last device unit-test run was **138 tests, 13 opt-in live tests skipped, 0 failures** on build 62. Panic counter is **86**; the newest panic belongs to **RecPlayJailbreak**, not Sileo-lite. iPhone 16 Pro was not used.

> Important: the app does not run the kernel exploit automatically. Open the Featured avatar menu → **Runtime** → **Verify / Start Runtime** and confirm. Live verification on this iPhone confirmed real `ds_run()`/libkrw (`selftest rc=0`) and a SpringBoard RemoteCall session. Preflight does not rerun already-ready components. If no suitable signed profile/device/build is available, the state honestly becomes an error; there is no simulated success. Creating a `UIAlertController` from SpringBoard through the current JS bridge proved unstable and was removed from the demos; safe demos open apps.

## Structure

| Path | Purpose |
|---|---|
| `Sileo-lite/Core/` | models, repository/package managers, verifier, analyzer, sandbox, local `.deb` import, bridges, runtime, settings, diagnostics, logs |
| `Sileo-lite/SileoUIKit/UI` | all original UIKit UI from `Sources/Sileo/UI` + XIBs |
| `Sileo-lite/SileoUIKit/Contrib` | original Sileo UI helpers (Dusk, WhiteBlur, etc.) |
| `Sileo-lite/SileoCompat` | adapters from the original UI to the Sileo-lite core, Import/System/Logs/Policy/Options menus and local acknowledgements |
| `Sileo-lite/SileoCompat/SileoLiteHubViewController.swift` | Runtime helper UI, removal of the unused News tab and the DEV Develop tab (`developer-studio` capability; Developer Mode is not required since build 50); Runtime row in the avatar menu, tweak control in Packages |
| `Sileo-lite/SileoCompat/SileoLiteWelcomeViewController.swift` | welcome screen with greeting and catalog from GitHub Pages |
| `Sileo-lite/App/` | UIKit AppDelegate, original `Main.storyboard` as the window root, core synchronization, handling of opened `.deb` files |
| `Sileo-lite/Info.plist` | explicit Info.plist: Files sharing, in-place Documents, `.deb` UTI/document type |
| `Sileo-lite/LegacyUI_SwiftUI` | previous custom SwiftUI UI; not part of the target |
| `Sileo-lite/Engine/lara/` | real lara-f2 mechanisms: libkrw/ANE F2, offsets, RemoteCall, VFS/SBX/APFS, JSC bridge, respring |
| `Sileo-lite/EngineSupport/` | compact `laramgr` session-owner adapter for the unmodified `JSTweakEngine` |
| `Sileo-lite/Sources/` | upstream source trees, not compiled into the target |
| `Sileo-lite/Resources/JavaScript/` | Esprima 4.0.1 (BSD-2-Clause) and its license |
| `TestFixtures/` | generator and ready test `.deb`s, signed index, public key |
| `DemoTweaks/` | sources for 12 visuals (Gravity 2.0.1 / Snow 1.0.0 / Icon Shapes 1.1.0 / Sileo Orbit 1.1.0 / AniTime 1.0.0 / Status Clock 1.0.0 / Status Bar Colors 1.0.0 / Island Glow 1.0.0 / SpringBoard Layout 1.0.0 / Floating Dock 1.0.0 / MilkyWay Windows 1.0.0 / Cylinder 2.0.0 — Cylinder requires build `>=49`, SpringBoard Layout/Floating Dock/MilkyWay — `>=45`); five previous adapted JS packages were removed. The public repository contains 58 packages (including Cask 3). `.deb`s are built into `site/repo/` |
| `Sileo-lite/Sources/Larp-iOS-main/` | upstream native visual core sources moved into the target: `NativeTweaks.m`, `Gravity*.h`, `AnimeClock.h` + FlexClock GIF assets, `HomeSnow.h`, `IconShapes.h`, `TweakLoader.m` and more; the local `SileoLiteOrbit.h` adds Sileo Orbit |
| `site/` | GitHub Pages library sources; `library.json`, `welcome.json`, `repo/Packages` are generated by `Tools/build_library_site.py` |
| `Sileo-liteTests/` | unit tests, including `FailureGuardTests` and checks for `sileo_sb_layout_*`/`sileo_floating_dock_*`, plus 13 opt-in live tests (one destructive respring) |
| `Docs/ARCHITECTURE.md`, `Docs/TESTING.md` | architecture, boundaries and verification matrix |
| `Docs/TWEAK_AUTHORING.md` | complete developer guide: every tweak type and capability, native visual bridge, manifest/config, cleanup, build, install, publishing, tests |
| [`Sileo_deb_Porter_Ultra.py`](Sileo_deb_Porter_Ultra.py), [`Docs/PORTER_ULTRA.md`](Docs/PORTER_ULTRA.md) | one repository link → rank heavy tweaks → JavaScript port → Sileo-lite `.deb`; native binaries are reported, not faked |
| `Docs/NATIVE_PLUGINS.md` | native plugin ABI 1: manifest, C contract, code signing, limits and groundwork for future SpringBoard/SPTM injection |
| `Docs/TWEAK_AUTHORING.md` | also covers MilkyWay Windows and interactive background overlays (`background: "hold"`) |
| [`Docs/CLASSIC_UI.md`](Docs/CLASSIC_UI.md) | Classic Sileo UI companion app, Reborn switch and shared Plan |
| `Docs/ULTIMATE_ACCESS.md` | what Ultimate Access unlocks and how to activate it |
| `Docs/DEVELOPER_STUDIO.md` | Ultimate / Ultimate Pro: projects, folder import and `.deb` builds |
| `Docs/SANDBOX.md` | live sandbox: launch, result criteria and limitations |
| `Docs/PORTED_TWEAKS.md` | 45 ported Jinsb/Cyanide packages, sources, config and compatibility limits |
| `Examples/NativePlugin/` | minimal third-party `.dylib` and Makefile for ABI 1 verification |
| `Docs/ROADMAP.md` | public v1.3.0 release, current 2.1.0 release branch (57-package public library), v2.1.0 expectations and deferred work |
| [`CHANGELOG.md`](CHANGELOG.md) | changes, verification and known limitations of v2.1.0 Ultimate |
| `Docs/CREDITS.md` | developer and full list of used projects and authors |

## Boundaries We Do Not Hide

- **Installation formats.** The installer is a custom data manager, not dpkg. `control.tar` is read, but maintainer scripts (`preinst`/`postinst`/`prerm`/`postrm`) are not executed. Packages with an explicit `SileoLite/manifest.json` are supported for JavaScript, app-local resources, configuration and experimental in-process native plugins. `native-library` is allowed only as schema 2 `native_plugin` with ABI 1; SpringBoard extensions, fat dylibs and unknown runtimes are rejected. `.dylib` is not injected into SpringBoard, code signing is not bypassed, and SPTM is not used. Built-in native visuals (Gravity/Snow/Icon Shapes/Sileo Orbit/AniTime/Status Clock/Status Bar Colors/Island Glow) are verified C code inside the app, available only through fixed JS bridge functions. `.deb` files themselves are not included in the IPA.
- **Local import.** Import Local .deb… accepts Sileo-lite-compatible packages (an explicit `SileoLite/manifest.json` is required). It is not a universal installer for arbitrary Cydia/Sileo jailbreak tweaks: MobileSubstrate `.dylib`s, SpringBoard extensions and native payloads without ABI 1 are still rejected. An in-process native plugin can be imported locally, but it receives Suspicious because of `native.unreviewed` and requires separate confirmation. A local artifact has no repository signature, so its trust intentionally remains Unknown even after successful checks. An active queue no longer blocks the Install button: local installation is available if the package is not Blocked and no transaction is running. After success, only queue actions for packages changed by that installation are removed; the rest of the queue is preserved. On the device, Gravity and Sileo Orbit were installed locally with a four-action queue; after each installation only the corresponding action was removed, and the others remained.
- **Where files live.** Payload is extracted only into `Application Support/SileoLite`. System directories are not changed via VFS. The dangerous `dz_zero_system_file_page` is intentionally disabled and blocked by the analyzer.
- **Compression.** Plain, gzip and bzip2 are supported. XZ and zstd are not implemented and are rejected. The XZ decoder was disabled after an emergency test on a physical device; code must not call liblzma.
- **Signatures.** A repository can be Verified only with a verified Ed25519 signature of the index from a pinned key. An unsigned HTTPS index is at most Trusted (TOFU pinning of the first digest). PGP/InRelease and `.deb` signatures are not implemented; the UI shows the absence of a verified signature.
- **Sandbox.** It is a separate JSContext with mocks and JS-only capabilities, with no C bridge to RemoteCall/libkrw/VFS/files. It is not a separate process, VM or antivirus. The step limit is cooperative (instrumented loops/functions); memory is not hard-limited by the OS. Score and Kernel Risk are estimates, not a prediction of kernel panic.
- **Live JS demos.** The project has verified real `ds_run()`, libkrw selftest, RemoteCall, JS execution in SpringBoard, launching MobileSafari through `UIApplication.openURL:options:completionHandler:`, Gravity (physics + Tilt & Shake), AniTime, Sileo Orbit and its custom PNG, Snow, Icon Shapes (including square and custom PNG mask), Status Clock, Status Bar Colors and Island Glow. Every native effect is removed by its own `on_cleanup`, and a visual effect with `background: persist` survives RemoteCall suspension. Creating and showing a `UIAlertController` from SpringBoard through the current bridge caused a SpringBoard restart during a live test, so that demo was removed. The old built-in one-shot Open Settings/Open Safari demos were removed from the distribution and repository.
- **iOS 27 SDK.** The environment has Xcode 26.6 with the iOS 26.5 SDK. The project deployment target is 26.5. Supported devices are all on iOS 27.0–27.2.1; tests and live runs were performed on iPhone 16 Pro and iPhone 14 Pro (both iOS 27.2.1), with the physical-device checks in this session done on the iPhone 14 Pro. lara profiles and the backend target iOS 27.0–27.2.1; this does not make SDK 26.5 “SDK 27”.
- **Respring.** Respring is centralized; there is no automatic respring. An explicitly confirmed respring shows the real WebKit payload from `Engine/lara/views/other/respring.swift` only after stopping tweaks, `on_cleanup`, RemoteCall destruction and `ds_fini()`. The background cycle and teardown were live-verified; success of the WebKit payload itself still depends on SpringBoard and is not guaranteed.
- **Package compatibility.** `firmware`/`ios` and `sileo-lite` are virtual dependencies; versions are compared with a Debian-compatible algorithm. Installing an incompatible or conflicting set is rejected before any changes.

## Quick Start

1. Connect the phone, build and install `Sileo-lite` (Team is already configured in `project.yml`).
2. **Sources**: the **Sileo-lite Library** source is built in. You can add other HTTPS indexes via **+**; for a signed Sileo-lite JSON index, also enter the Ed25519 public key.
3. **Search / Packages** → choose a package → `More` menu → `Sileo-lite: Inspect Security & Sandbox` to inspect before installation.
4. Featured avatar menu → **Runtime** → **Verify / Start Runtime** → confirm. Preflight reuses ready Kernel R/W/RemoteCall components and does not run them again.
5. In a repository, press **Install/Update** or **Update All** — by default the action enters the original queue and applies after **Confirm** in the Downloads popup. For immediate application, choose `Package card switches` in **Settings → Sileo-lite → Tweak Activation**. Installation/update/removal run as one Sileo-lite core transaction.
6. Install a visual tweak from **Sileo-lite Library** (the **Packages** tab shows the whole catalog). By default a freshly installed persistent tweak enables automatically after the transaction (if Runtime is ready; otherwise the enabled flag waits for the next connection). The manual switch in the package card remains available in both modes. **Gravity 2.0.1** supports `tilt`/`fall`/`shake`, strength and bounce; **Snow 1.0.0** — density/size/speed/fillScreen and falls from top to bottom; **Icon Shapes 1.1.0** — circle/heart/square/custom PNG mask; **Sileo Orbit 1.1.0** — travel time, icon size, screen coverage and Custom PNG; **AniTime 1.0.0** — animated/static digits, seconds, height, offset and tint (visible on Lock Screen); **Status Clock 1.0.0** — time format; **Status Bar Colors 1.0.0** — status bar element colours; **Island Glow 1.0.0** — Dynamic Island glow colour/radius/intensity. Settings are changed via **Change**. For Orbit and Icon Shapes a custom PNG is normalized to 512×512; Icon Shapes uses the selected image’s alpha channel.
7. **Settings → Sileo-lite → Import Local .deb…** → select a `.deb` via Files / AirDrop → inspect the report → **Install** / **Replace** → confirm. Installed JS tweaks appear in **Packages**; the switch/Run and **Change** are in the package card. Any installed package with `config` gets a **Change** button; `color` is edited with the system color well.
8. **Settings → Sileo-lite → Logs** for investigation; export logs to a file.

Test materials and intentionally dangerous scenarios are in [`TestFixtures/README.md`](TestFixtures/README.md).

For local testing, the project root contains `LumenCore-1.3.0.deb` and `AuroraAccent-2.1.0.deb`; import LumenCore first, then AuroraAccent. To build your own package with dependencies in `control`, see [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).

## Developer and Thanks

Sileo-lite is developed by **HayaraLV**. The original interface belongs to **Sileo Team** and Sileo contributors; the engine — **lara-f2 (Ping-2o)**, **lara (rooootdev)**, **MinePlayer16 / JavaScript engine** and **Terminus / Revealer Team**; work from **opa334**, **Alfie CG**, **Siguza**, **kolbicz / Cyanide**, **Lumid-Off / Larp-iOS**, **tr3tol / FlexClock**, **yandevelop / AniTime**, **RomashkaTea / Fluidity**, **ryannair05 / Cylinder-Reborn**, **PUC-Rio / Lua** and the UI library authors is also used. The full list with links is available in the app: **Settings → About → Developer & Thanks → Acknowledgements & Licenses**, and in [`Docs/CREDITS.md`](Docs/CREDITS.md). The acknowledgements screen is fully local and does not contact `sileo-team.json` or other Sileo servers.
