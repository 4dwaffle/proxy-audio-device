# Validation

## Fork branch — 2026-12-07

- Rebased the Scarlett layer onto upstream `master` (1.1.0) in
  `4dwaffle/proxy-audio-device`, branch `scarlett-system-volume`.
- Direct-compiler build and routing tests pass; the Xcode `ProxyAudioDevice`
  scheme also builds.
- The bundle identifier in `Info.plist` matches `kPlugIn_BundleID`, and the
  driver passes `codesign --verify --strict`.
- The Scarlett was not connected during this build, so the hardware
  install/verify pass was not repeated on this branch.

## Follow-up review — 2026-12-06

- Reviewed the locally installed driver against the vendored source. The
  installed binary and `build/ProxyAudioDevice.driver` had the same SHA-256, so
  the running driver came from this tree.
- Found that output buffers were never cleared. The HAL does not guarantee
  zeroed buffers, so unused physical outputs could receive stale samples, and
  early returns (rate mismatch, underrun, disconnect) could replay old audio.
  Fixed by clearing every buffer at the start of the output IOProc.
- Changed the mix to overwrite rather than accumulate, which is safe now that
  buffers are always cleared, and kept writes limited to physical channels
  1–2. Routing tests now cover pre-filled buffers, silent unused channels, zero
  gain, and bounded frame counts.
- Replaced the fixed two-second wait after configuration writes with a bounded
  wait for the virtual device plus a short settle period.
- Added `--replace` upgrades that back up an existing driver.
- Gave the fork its own bundle identifier and version; device and plug-in UIDs
  remain upstream-compatible.
- The first 1.1.0 install crashed CoreAudio's driver helper during
  initialization: `kPlugIn_BundleID` inside the driver still named the upstream
  bundle, so `CFBundleGetBundleWithIdentifier` returned NULL and the localized
  name lookup dereferenced it. Corrected the constant, added a NULL guard, and
  made the build derive the Info.plist identifier from the header and fail if
  the binary does not embed it.
- Reinstalled 1.1.0 successfully: the driver loads, `configure` and `verify`
  pass, the device is the default output at 48 kHz with writable volume/mute,
  and an `afplay` test completed with no new crash reports.
- Rebuilt on macOS 27.3 arm64: routing tests and signature validation pass.
  CI builds successfully on GitHub's macOS runner.

## Original local validation — 2026-09-27

- macOS 27.2, Apple Silicon; Scarlett 4i4 USB connected at 48 kHz.
- Xcode first-launch repair succeeded; `xcodebuild -version` reports Xcode 26.6.
- Driver and setup utility compile with the local Apple compiler.
- Stereo routing tests pass under AddressSanitizer and UndefinedBehaviorSanitizer:
  interleaved four-channel output, separate mono buffers, stereo buffer pairs,
  zero gain, and bounded frame counts.
- Driver bundle passes `codesign --verify --strict` and plist validation.
- Installed driver loads in CoreAudio and exposes the configured virtual output.
- Virtual output is the default playback device at 48 kHz, initialized at 50%
  volume, unmuted. A later check read 100%; the cause of the change was not observed.
- Both stereo volume properties and the master mute property report writable.
- MacBook microphone remains the input; sound effects remain on MacBook speakers.
- A quiet `afplay` test completed successfully; the driver remained available
  afterward. Audible output has not been confirmed by the user.

Keyboard/Control Center interaction, audible quality, sleep/wake, reconnect,
and long-duration stability require user/hardware testing. Property checks do
not prove analog output quality or a particular headphone routing configuration.
