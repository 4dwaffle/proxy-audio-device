#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ! -d build/ProxyAudioDevice.driver ]]; then
  echo "build/ProxyAudioDevice.driver is missing. Run: bash scripts/build.sh" >&2
  exit 1
fi

# Administrator helpers cannot necessarily read Desktop under macOS privacy
# rules. Stage the already-built payload before requesting authentication.
STAGE=$(mktemp -d /private/tmp/focusrite-install.XXXXXX)
mkdir -p "$STAGE/build" "$STAGE/scripts"
ditto build/ProxyAudioDevice.driver "$STAGE/build/ProxyAudioDevice.driver"
cp scripts/install.sh "$STAGE/scripts/install.sh"

REPLACE_ARG=""
if [[ $# -gt 1 || ( $# -eq 1 && "${1:-}" != "--replace" ) ]]; then
  echo "Usage: bash scripts/install-macos.sh [--replace]" >&2
  exit 1
fi
if [[ "${1:-}" == "--replace" ]]; then
  REPLACE_ARG="--replace"
fi

osascript - "$STAGE/scripts/install.sh" "$REPLACE_ARG" <<'APPLESCRIPT'
on run argv
    set scriptPath to item 1 of argv
    set replaceArg to item 2 of argv
    set command to "/bin/bash " & quoted form of scriptPath
    if replaceArg is not "" then
        set command to command & " " & quoted form of replaceArg
    end if
    do shell script command with administrator privileges
end run
APPLESCRIPT
echo "Installer staging retained at $STAGE"
