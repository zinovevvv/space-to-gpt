#!/bin/bash
# Packages the current PNG as a macOS icon, or imports a replacement PNG.
# Usage: scripts/make-icon.sh [replacement.png]
set -euo pipefail
SOURCE="${1:-}"
if [[ -n "${SOURCE}" && "${SOURCE}" != /* ]]; then
  SOURCE="${PWD}/${SOURCE}"
fi
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
sips -s format png -z 1024 1024 "${SOURCE:-Resources/AppIcon-1024.png}" --out "${WORK}/icon_1024.png" >/dev/null
SET="${WORK}/AppIcon.iconset"
mkdir -p "${SET}"
for s in 16 32 128 256 512; do
  sips -z $s $s "${WORK}/icon_1024.png" --out "${SET}/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "${WORK}/icon_1024.png" --out "${SET}/icon_${s}x${s}@2x.png" >/dev/null
done
mkdir -p Resources
iconutil -c icns "${SET}" -o Resources/AppIcon.icns
if [[ -n "${SOURCE}" ]]; then
  cp "${WORK}/icon_1024.png" Resources/AppIcon-1024.png
fi
echo "==> Resources/AppIcon.icns"
