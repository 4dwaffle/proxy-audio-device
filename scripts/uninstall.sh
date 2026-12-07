#!/bin/bash
set -euo pipefail
if [[ $EUID != 0 ]]; then
  echo "Run with sudo after switching output back to Scarlett: bash scripts/uninstall.sh" >&2
  exit 1
fi
DEST=/Library/Audio/Plug-Ins/HAL/ProxyAudioDevice.driver
if [[ -d "$DEST" ]]; then
  # Keep a recoverable copy outside the HAL directory.
  BACKUP="/Library/Audio/ProxyAudioDevice.disabled.$(date +%Y%m%d%H%M%S).driver"
  mv "$DEST" "$BACKUP"
  killall coreaudiod || true
  echo "Driver disabled and saved at $BACKUP"
fi
