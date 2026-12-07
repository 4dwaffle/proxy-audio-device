#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ $EUID != 0 ]]; then
  echo "Run with sudo: bash scripts/install.sh [--replace]" >&2
  exit 1
fi

REPLACE=0
for arg in "$@"; do
  case "$arg" in
    --replace) REPLACE=1 ;;
    *) echo "Unknown argument: $arg" >&2; exit 1 ;;
  esac
done

SOURCE="$PWD/build/ProxyAudioDevice.driver"
DEST=/Library/Audio/Plug-Ins/HAL/ProxyAudioDevice.driver
codesign --verify --strict "$SOURCE"
if [[ -e "$DEST" ]]; then
  if [[ $REPLACE != 1 ]]; then
    echo "A proxy driver is already installed; refusing to overwrite it." >&2
    echo "Rebuild and rerun with --replace to upgrade (the old bundle is backed up)." >&2
    exit 1
  fi
  BACKUP="/Library/Audio/ProxyAudioDevice.previous.$(date +%Y%m%d%H%M%S).driver"
  mv "$DEST" "$BACKUP"
  echo "Existing driver moved to $BACKUP"
fi
mkdir -p /Library/Audio/Plug-Ins/HAL
ditto "$SOURCE" "$DEST"
chown -R root:wheel "$DEST"
chmod -R go-w "$DEST"
killall coreaudiod || true
echo "Installed. CoreAudio is restarting. Run build/focusrite-volume configure as your normal user."
