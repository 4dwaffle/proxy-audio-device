# Scarlett System Volume

[![scarlett-build](https://github.com/4dwaffle/proxy-audio-device/actions/workflows/scarlett-build.yml/badge.svg?branch=scarlett-system-volume)](https://github.com/4dwaffle/proxy-audio-device/actions/workflows/scarlett-build.yml)

A macOS CoreAudio HAL driver plus command-line setup tool that gives
class-compliant Focusrite Scarlett interfaces working system volume and mute
controls, including the volume keys on a Mac keyboard.

This branch is a **personal fork** of
[Proxy Audio Device](https://github.com/briankendall/proxy-audio-device) by
Brian Kendall. The upstream project is the actual driver; this branch adds a
Scarlett-oriented setup CLI, reproducible build/install scripts, tests, and a
few local fixes. It is not affiliated with Focusrite or Apple.

The driver presents a stereo virtual output named
**Scarlett 4i4 — System Volume**. macOS applies its normal volume UI and
keyboard shortcuts to that output; the driver applies the gain in software and
forwards playback to outputs 1–2 of the physical Scarlett. No kernel extension
and no background app intercepting key presses are involved.

## Differences from upstream

- `src/focusrite-volume.mm` — CLI that finds one connected Scarlett, configures
  the virtual device, selects it as default output, and verifies its controls.
- `scripts/` — direct-compiler build, install, upgrade, and uninstall scripts.
- `src/routing-test.cpp` and `proxyAudioDevice/StereoRouting.h` — stereo
  routing to physical channels 1–2 with output buffers cleared first.
- A distinct bundle identifier (`io.github.4dwaffle.ScarlettSystemVolume`) so
  it is clear this is not the upstream package. The device UID and plug-in
  factory UUID remain upstream-compatible, so do not install this alongside
  another Proxy Audio Device build.
- The UTF-8 conversion fix from
  [upstream PR #83](https://github.com/briankendall/proxy-audio-device/pull/83).

## Requirements

- macOS with CoreAudio HAL plug-in support (tested on macOS 27.2 and 27.3,
  Apple Silicon).
- Xcode command-line tools (`xcrun clang++`, `codesign`).
- A class-compliant Scarlett interface. The setup tool currently matches the
  name `Scarlett 4i4`; adapt `src/focusrite-volume.mm` for other models.
- The physical Scarlett must be connected when running `configure`.

## Build

```sh
bash scripts/build.sh
```

This builds the driver bundle and the `focusrite-volume` tool, runs the stereo
routing tests under AddressSanitizer and UndefinedBehaviorSanitizer, validates
that the bundle identifier in `Info.plist` matches the one compiled into the
driver, and ad-hoc signs the driver. The result is in `build/`. Binaries target
the Mac they are built on and are not Developer ID signed or notarized.

## Install

```sh
bash scripts/build.sh
bash scripts/install-macos.sh
```

The installer asks for an administrator password, copies the driver to
`/Library/Audio/Plug-Ins/HAL/ProxyAudioDevice.driver`, validates its signature,
and restarts CoreAudio. Audio is interrupted briefly.

If a driver is already installed, the installer refuses to overwrite it. To
upgrade, rebuild and run:

```sh
bash scripts/install-macos.sh --replace
```

The previous bundle is moved to a timestamped backup under `/Library/Audio/`.

After CoreAudio is back, run the tool as your normal user:

```sh
build/focusrite-volume configure
build/focusrite-volume verify
```

`configure` selects the virtual device as the default output, names it
`Scarlett 4i4 — System Volume`, sets a 512-frame buffer, and starts at 50%
software volume. Use the normal keyboard volume keys, Control Center, or the
Sound slider from then on.

## Commands

```sh
build/focusrite-volume status      # list devices; * marks the default output
build/focusrite-volume configure   # select and initialize the virtual output
build/focusrite-volume verify      # check volume/mute/sample-rate properties
build/focusrite-volume disable     # return playback to the physical Scarlett
```

`configure` requires exactly one connected device whose name contains
`Scarlett 4i4`. `disable` also resets the virtual device to 100% so a later
manual switch does not unexpectedly attenuate playback.

## How it works

`proxyAudioDevice/` implements an `AudioServerPlugIn`. Its virtual device
advertises two output channels and native volume/mute controls. In its output
IOProc, the driver clears the host-provided output buffers, mixes the stereo
system stream into physical output channels 1 and 2, and applies the volume
factor. Unused physical outputs (3–4 on a 4i4) stay silent even after
underruns, device disconnects, or sample-rate mismatches.

Configuration is passed through a documented-in-code hack in the upstream
driver: the setup tool writes `setting=value` strings to the plug-in's box
`Name` property after identifying itself with the box `Identify` property.
Settings persist in CoreAudio driver storage. The virtual device hides itself
when the selected physical device is unavailable.

## Limitations

- Only system playback is affected. Audio sent directly to the physical
  Scarlett by a DAW, and hardware direct monitoring, bypass the software gain.
- System playback goes to physical outputs 1–2. Headphone audibility depends
  on the routing configured in Focusrite Control. Edit
  `proxyAudioDevice/StereoRouting.h` if you need a different pair.
- The 512-frame buffer adds latency and is unsuitable for live software
  monitoring.
- Input selection and the separate sound-effects output are unchanged.
- HAL plug-ins are tied to macOS internals. Test after major macOS updates.

## Disable and uninstall

Lower the physical knob before returning to direct output: software
attenuation is bypassed and the result can be louder.

```sh
build/focusrite-volume disable
sudo bash scripts/uninstall.sh
```

The uninstall script moves the driver out of the HAL directory to a dated
backup and restarts CoreAudio. If the Scarlett is disconnected, first select
the MacBook speakers in Sound settings, otherwise the current default output
disappears.

## Upstream and licensing

- Upstream: `briankendall/proxy-audio-device`, Unlicense/public domain. See
  `LICENSE` and the upstream README.
- This branch: also released under the Unlicense. See
  `SCARLETT_VALIDATION.md` for validation notes.
