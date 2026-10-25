#!/bin/zsh
# Build KidneyKind, install it on the connected iPhone, launch it and stream its console.
# Usage: ./run.sh [device-name-or-udid]      (defaults to the first paired iPhone)
set -euo pipefail
cd "${0:A:h}"

TEAM="${KK_TEAM:-65347K55DT}"   # Apple Developer team used to sign device builds
BUNDLE_ID=com.kidney.kidney

devices=$(mktemp); trap 'rm -f "$devices"' EXIT
xcrun devicectl list devices -q --json-output "$devices"
read -r DEVICE UDID < <(jq -r --arg want "${1:-}" '.result.devices[]
  | select(.hardwareProperties.platform == "iOS" and .connectionProperties.pairingState == "paired")
  | select($want == "" or .deviceProperties.name == $want or .hardwareProperties.udid == $want or .identifier == $want)
  | "\(.identifier) \(.hardwareProperties.udid)"' "$devices" | head -1) || true
[[ -n "${UDID:-}" ]] || { echo "No paired iPhone found. Plug it in, unlock it, and trust this Mac." >&2; exit 1; }
# Mounts the developer disk image; fails fast (instead of an xcodebuild timeout) when the phone is locked.
xcrun devicectl device info ddiServices -q --device "$DEVICE" >/dev/null 2>&1 || { echo "Unlock your iPhone, then run again." >&2; exit 1; }

xcodegen generate --quiet
xcodebuild build -project KidneyKind.xcodeproj -scheme KidneyKind -configuration Debug \
  -destination "id=$UDID" -derivedDataPath .build/device -clonedSourcePackagesDirPath .spm \
  -skipMacroValidation -skipPackageSignatureValidation -allowProvisioningUpdates -quiet \
  DEVELOPMENT_TEAM="$TEAM" CODE_SIGN_STYLE=Automatic CODE_SIGN_IDENTITY="Apple Development"

xcrun devicectl device install app -q --device "$DEVICE" .build/device/Build/Products/Debug-iphoneos/KidneyKind.app
echo "Launching KidneyKind (Ctrl-C to stop)…"
xcrun devicectl device process launch --device "$DEVICE" --terminate-existing --console "$BUNDLE_ID"
