# Cosmetic tests

Run `./scripts/test-artwork.sh` on macOS. These tests exercise the actual local CoreGraphics artwork and layout implementations; they do not use a phone or access another process.

- Black/white details, luminosity, tint, immutable source pixels and invalid input handling.
- All 22 GIF assets and all 102 frames decode successfully and retain exact alpha and dimensions after tinting.
- Four- and six-digit row layout stays within portrait widths across the supported size range.
- Snow: 150 parameter combinations, bounded particle count, native CAEmitterCell settings, transparent procedural texture, layer insertion order and removal, full-height emission geometry and lifetime opacity.
- HHmmss formatting crosses 23:59:59 to 00:00:00 correctly.


These checks do not establish on-device glow stability, timer scheduling, SpringBoard status colors lock-screen behavior or snow placement in the actual Home Screen hierarchy or the visual behavior of CoreMaterial on iOS 27. Check those separately on the intended device before publishing a final release.

- Status clock: quoted seconds fields, fractional seconds, minute rollover and minute-only formatting. Host tests do not verify native status-bar rendering.

- Icon shapes: transparent corners, opaque interior, left/right symmetry, antialiased boundaries and upright heart orientation at three resolutions; invalid shape and size rejection. Native icon rendering/restoration still needs device testing.
