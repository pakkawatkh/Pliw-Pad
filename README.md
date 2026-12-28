# Pliw Pad

Native macOS trackpad and mouse utility adding 4-edge trackpad sliders, multi-finger middle-click and middle-drag, and browser autoscroll.

- **Latest Release:** `v2.4.0`
- **Download:** [pliw-pad-Installer.dmg (2.0 MB)](https://pakkawatkh.github.io/public/pliw-pad/pliw-pad-Installer.dmg)
- **Website:** [https://pakkawatkh.github.io/public/pliw-pad/](https://pakkawatkh.github.io/public/pliw-pad/)
- **Platform:** macOS 13.0+ (Apple Silicon & Intel)
- **License:** MIT

## Features

- **4-Edge Trackpad Sliders:** Turn the left, right, top, and bottom edges of your MacBook trackpad into live sliders with independent 1-finger and 2-finger actions on every edge (up to 8 actions).
- **Trackpad Draw Gestures:** Hold a configurable trigger modifier or custom shortcut and draw shapes on the trackpad with a frameless, transparent Bezier stroke overlay to open apps, trigger quick actions (including screenshot-to-clipboard), run custom shortcuts, or insert text snippets. Forgiving closed-loop matching recognizes rough circles from any starting point or direction.
- **Quick Presets & Custom Shortcuts:** Built-in actions for system volume, screen brightness, keyboard backlight, media tracks, zoom, tab switching, mouse side-button Forward/Back (works in IDEs and browsers), or any custom keyboard shortcut pair.
- **Cursor Lock & Uniform Edge Widths:** Pins the cursor in place while sliding along an edge and compensates for trackpad aspect ratio so all 4 edges have the same physical width, with a live animated preview in Settings.
- **Edge Palm Rejection:** Uses Multitouch contact ellipse geometry (Low / Balanced / Strict sensitivity), active touch-stage filtering, and a brief typing cooldown to prevent resting palms from triggering edge actions.
- **Multi-Finger Middle-Click, Middle-Drag & Double-Click Actions:** 3-finger (configurable 2–10 fingers) trackpad click or tap for standard middle-click and full middle-drag, plus an optional multi-finger double-click or double-tap action supporting opening apps, built-in quick actions, custom keyboard shortcuts, or text snippet insertion with an adjustable timing window.
- **Browser-Only 360° Autoscroll:** Smooth autoscroll on empty webpage areas without hijacking links, tabs, buttons, or non-browser apps.
- **Bilingual UI & One-Click Updates:** Supports English and Thai with built-in update checking.

## Installation

1. Download `pliw-pad-Installer.dmg` and drag `Pliw Pad.app` to **Applications**.
2. If blocked by Gatekeeper, run:
   ```bash
   xattr -cr "/Applications/Pliw Pad.app"
   ```
3. Enable **Pliw Pad** in **System Settings → Privacy & Security → Accessibility**.

## Build from Source

```bash
swift test
./scripts/build_app.sh
```
