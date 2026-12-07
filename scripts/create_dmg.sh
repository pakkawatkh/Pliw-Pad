#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${PROJECT_DIR}"

echo "🔨 Ensuring latest release build of Pliw Pad.app..."
./scripts/build_app.sh

if [ -d "$(cd "${PROJECT_DIR}/.." && pwd)/public" ]; then
    PLIW_PORTAL_DIR="$(cd "${PROJECT_DIR}/.." && pwd)/public/public/pliw-pad"
else
    PLIW_PORTAL_DIR="$(cd "${PROJECT_DIR}/.." && pwd)/Pliw-App/pliw-pad"
fi
mkdir -p "${PLIW_PORTAL_DIR}"

DMG_TMP="$(mktemp -d)"
trap 'rm -rf "${DMG_TMP}"' EXIT
DMG_OUTPUT="${PLIW_PORTAL_DIR}/pliw-pad-Installer.dmg"
ZIP_OUTPUT="${PLIW_PORTAL_DIR}/pliw-pad.zip"

echo "📦 Preparing DMG installer directory structure..."
mkdir -p "${DMG_TMP}"

cp -R "${PROJECT_DIR}/Pliw Pad.app" "${DMG_TMP}/Pliw Pad.app"
ln -s /Applications "${DMG_TMP}/Applications"

cat << 'EOF' > "${DMG_TMP}/How to Install.txt"
===================================================
  Pliw Pad — Trackpad Edge Sliders, Middle-Click & Autoscroll
===================================================

1. INSTALLATION:
   Drag "Pliw Pad.app" into the "Applications" shortcut icon.

2. FIRST-TIME OPEN (macOS Gatekeeper):
   If macOS warns "cannot be opened because the developer cannot be verified":
   - Open System Settings > Privacy & Security, click "Open Anyway", OR
   - Run in Terminal: xattr -cr "/Applications/Pliw Pad.app"

3. ACCESSIBILITY PERMISSION:
   - Enable Pliw Pad in System Settings > Privacy & Security > Accessibility.

4. USAGE:
   - Trackpad Edges: Slide along any of the 4 edges (1 or 2 fingers independently)
     for volume, screen brightness, keyboard backlight, mouse side Forward/Back, or custom shortcuts.
   - Trackpad Middle-Click: 3-finger Click or Tap = Middle Click / Autoscroll.
   - Physical Mouse: Press Middle Button on empty browser pages = 360° Autoscroll.
===================================================
EOF

echo "📀 Creating DMG disk image: ${DMG_OUTPUT}..."
rm -f "${DMG_OUTPUT}" "${PROJECT_DIR}/pliw-pad-Installer.dmg"
hdiutil create -volname "Pliw Pad Installer" -srcfolder "${DMG_TMP}" -ov -format UDZO "${DMG_OUTPUT}"

echo "🗜️ Creating ZIP archive for in-app updates: ${ZIP_OUTPUT}..."
rm -f "${ZIP_OUTPUT}" "${PROJECT_DIR}/pliw-pad.zip"
ditto -c -k --keepParent "${PROJECT_DIR}/Pliw Pad.app" "${ZIP_OUTPUT}"

# Remove temporary local .app bundle so build outputs stay only in public/
rm -rf "${PROJECT_DIR}/Pliw Pad.app"

echo "🎉 DMG and ZIP packages successfully created in ${PLIW_PORTAL_DIR}!"
ls -lh "${DMG_OUTPUT}" "${ZIP_OUTPUT}"
