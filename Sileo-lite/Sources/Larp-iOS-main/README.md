# Larp for iOS

Larp is a personal iOS customization toolkit built on top of [Lara F2](https://github.com/Ping-2o/lara-f2). It provides a SwiftUI control app and SpringBoard tweaks for supported arm64e devices.

## Features

- Updated Lara F2 exploit/runtime integration, including the v1.1.3 h12 and MTE safety fixes.
- Dynamic Island glow and clock customization, including size, tint, layout, and seconds.
- Home Screen effects: Gravity, Snow, IconBounce, and other SpringBoard customizations.
- Custom icon shapes, including Circle, Heart, and Triple Drop.
- iPad-style floating Dock support where the active SpringBoard build exposes the required controller.
- Status bar, Home Screen, lock-screen, and system tweak controls.
- Live diagnostic logs with copy, share, and clear actions.
- Tweak Loader support for bundled and user-provided tweaks.

## Requirements

- A supported arm64e iPhone and iOS version compatible with the current Lara F2 runtime.
- Xcode with an iOS SDK installed.
- A valid signing setup for installing the app on your own device.

Compatibility is determined by the upstream runtime and the device build. A feature being visible in the UI does not guarantee that the current iOS build supports it.

## Building

```sh
./scripts/build-larp.sh
```

The script produces an unsigned IPA at `build/Larp-unsigned.ipa`. Sign it with your own certificate and provisioning profile before installing.

Run the local artwork and host checks with:

```sh
./scripts/test-artwork.sh
```

## Project layout

- `lara/` — the Larp control app and runtime integration.
- `tweaks/` — SpringBoard tweak modules.
- `tests/` — artwork and host-side tests.
- `scripts/` — build and validation helpers.
- `docs/` — implementation and porting notes.

## Safety and support

This project is for research and personal customization on devices you own or are authorized to modify. Low-level runtime changes can cause SpringBoard crashes or require a recovery/respring. Keep a recovery path and test on a secondary device when possible.

Please report reproducible issues with the device model, iOS build, Larp build, and the relevant log output. Do not include private device data or signing credentials.

## Credits and license

Larp is maintained by Lumid-Off. Lara F2 and its upstream contributors are credited in the project notices. See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for licensing information.
