#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

DRIVER=build/ProxyAudioDevice.driver
BUNDLE_ID=$(sed -n 's/^#define kPlugIn_BundleID "\(.*\)"$/\1/p' proxyAudioDevice/ProxyAudioDevice.h)
if [[ -z "$BUNDLE_ID" ]]; then
  echo "Could not read kPlugIn_BundleID from ProxyAudioDevice.h" >&2
  exit 1
fi
mkdir -p "$DRIVER/Contents/MacOS" "$DRIVER/Contents/Resources"

xcrun clang++ -std=c++17 -fsanitize=address,undefined -IproxyAudioDevice \
  src/routing-test.cpp -o build/routing-test
build/routing-test

xcrun clang++ -std=c++17 -O2 -DDEBUG=0 -Wno-deprecated-declarations \
  -bundle -Ishared -IproxyAudioDevice -IproxyAudioDevice/PublicUtility \
  proxyAudioDevice/*.cpp proxyAudioDevice/PublicUtility/*.cpp \
  shared/AudioDevice.cpp \
  -framework CoreAudio -framework CoreFoundation -framework Carbon \
  -framework AppKit -framework IOKit \
  -o "$DRIVER/Contents/MacOS/ProxyAudioDevice"

cp proxyAudioDevice/DeviceIcon.icns "$DRIVER/Contents/Resources/"
ditto proxyAudioDevice/English.lproj "$DRIVER/Contents/Resources/English.lproj"

BUNDLE_ID="$BUNDLE_ID" python3 - <<'PY'
import os, plistlib
from pathlib import Path
p = plistlib.loads(Path('proxyAudioDevice/Info.plist').read_bytes())
p.update(CFBundleExecutable='ProxyAudioDevice', CFBundleIdentifier=os.environ['BUNDLE_ID'],
         CFBundleName='ScarlettSystemVolume', CFBundleIconFile='DeviceIcon',
         CFBundleShortVersionString='1.1.0', CFBundleVersion='1.1.0')
Path('build/ProxyAudioDevice.driver/Contents/Info.plist').write_bytes(plistlib.dumps(p))
PY

ACTUAL_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$DRIVER/Contents/Info.plist")
if [[ "$ACTUAL_ID" != "$BUNDLE_ID" ]]; then
  echo "Bundle identifier mismatch: plist=$ACTUAL_ID header=$BUNDLE_ID" >&2
  exit 1
fi
if ! strings -a "$DRIVER/Contents/MacOS/ProxyAudioDevice" | grep -Fq "$BUNDLE_ID"; then
  echo "Driver binary does not embed kPlugIn_BundleID=$BUNDLE_ID" >&2
  exit 1
fi

xcrun clang++ -std=c++17 -O2 -fobjc-arc -Wno-deprecated-declarations \
  src/focusrite-volume.mm -framework Foundation -framework CoreAudio -o build/focusrite-volume

codesign --force --sign - "$DRIVER"
codesign --verify --strict "$DRIVER"
echo "Built driver and setup tool in build/"
