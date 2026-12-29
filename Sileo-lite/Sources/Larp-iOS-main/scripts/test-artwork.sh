#!/bin/bash
set -euo pipefail
LARP_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$LARP_ROOT/build/tests"
clang -fobjc-arc -framework Foundation -framework CoreGraphics -framework ImageIO \
  "$LARP_ROOT/tests/ClockArtworkTests.m" "$LARP_ROOT/lara/Customization/ClockArtwork.m" \
  -o "$LARP_ROOT/build/tests/ClockArtworkTests"
"$LARP_ROOT/build/tests/ClockArtworkTests" "$LARP_ROOT/lara/Resources/FlexClock"
clang -fobjc-arc -framework Foundation -framework CoreGraphics \
  "$LARP_ROOT/tests/ClockLayoutTests.m" "$LARP_ROOT/lara/Customization/ClockLayout.m" \
  -o "$LARP_ROOT/build/tests/ClockLayoutTests"
"$LARP_ROOT/build/tests/ClockLayoutTests"
clang -fobjc-arc -framework Foundation -framework CoreGraphics -framework QuartzCore \
  "$LARP_ROOT/tests/SnowAppearanceTests.m" "$LARP_ROOT/lara/Customization/SnowAppearance.m" \
  -o "$LARP_ROOT/build/tests/SnowAppearanceTests"
"$LARP_ROOT/build/tests/SnowAppearanceTests"
clang -fobjc-arc -framework Foundation \
  "$LARP_ROOT/tests/StatusClockFormatTests.m" \
  -o "$LARP_ROOT/build/tests/StatusClockFormatTests"
"$LARP_ROOT/build/tests/StatusClockFormatTests"
clang -fobjc-arc -framework Foundation -framework CoreGraphics -framework ImageIO \
  "$LARP_ROOT/tests/IconShapeArtworkTests.m" "$LARP_ROOT/lara/Customization/IconShapeArtwork.m" \
  -o "$LARP_ROOT/build/tests/IconShapeArtworkTests"
"$LARP_ROOT/build/tests/IconShapeArtworkTests"
