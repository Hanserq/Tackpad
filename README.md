# Tackpad

Tackpad is a free, offline macOS menu bar utility by **Hanser** that turns the edges of your MacBook trackpad into smooth controls for system volume, screen brightness, keyboard backlight, clipboard history, and app/window switching — with gentle haptic feedback as levels change.

## What It Does

- **Right edge:** Slide up or down to adjust sound volume (optional double-tap to mute or play/pause).
- **Left edge:** Slide up or down to adjust screen brightness (optional double-tap for Night Shift, auto-brightness, or dim/restore).
- **Top edge (Clipboard History or App Switcher):**
  - **Clipboard History (default):** Scrub horizontally through your last **30 unpinned** (plus unlimited **pinned**) copied texts, links, screenshots/images, and multi-file selections, then release to paste automatically. Pull downward (or upward if swapped) for **Actions** (`Paste`, `Open in Browser`, `Paste Clean URL`, `Save to Downloads`, `Reveal in Finder`, `Copy Only`, `Share…`, `Pin`/`Unpin`, `Delete`, `Hold Up`). Push past `0` to the left to resurrect up to **5 recently deleted** items (`-1`…`-5`).
  - **Hold Up Multi-Select Mode:** Choose **Hold Up** in Actions to keep the clipboard bar open above your active app. Swipe horizontally across all items, tap top-right circular checkboxes to pick multiple clips, then click **Copy**, **Paste** (bundled together), or **Done**.
  - **App & Window/Tab Switcher:** Switch between **Clipboard History** and **App Switcher** anytime in **Settings → Gestures**. Scrub horizontally through running apps, drop into the lower `80%` band (top `80%` when swapped) to pick individual windows, full-screen Spaces, or open browser tabs (`Safari`, `Chrome`, `Brave`, `Edge`).
  - **Cancel without pasting/switching:** Tuck your finger into either **upper corner** (`5%` circular pocket — lower corners when swapped) until **"Release to cancel"** appears, or tap a second finger anywhere on the trackpad.
- **Bottom edge:** Slide left or right to adjust keyboard backlight brightness.
- **Swap top & bottom:** Flip the top clipboard/app switcher edge and bottom keyboard backlight edge with mirrored `20% / 80%` vertical bands.
- **Themes & Navigation:** Switch between **Pink Blush** (default) and **Monochrome** themes, navigate via the centered top bar, or expand the collapsible sidebar.
- **Menu bar quick controls:** View and drag sliders for Sound, Display, and Keyboard light directly from your menu bar, or pause gestures anytime.
- **Customizable feel:** Choose an activation key (`Always on`, `Hold fn`, or `Hold Left ⌥`), hold `⇧` for fine adjustments, adjust edge width and sensitivity, swap sides, or restrict side edges to the bottom quarter.

## Privacy & Your Mac

Tackpad runs locally on your MacBook:

- **No data collection:** There are no accounts, no analytics, and no tracking. Clipboard history stays locally on your Mac in `~/Library/Application Support/Tackpad/clipboard-history.json` (ignoring transient/concealed password-manager items).
- **Optional 7-day update check:** By default, Tackpad checks public GitHub Releases once every **7 days** solely to see if a newer version number is available. You can turn this **off anytime** in **Settings → About** — when turned off, Tackpad never makes any network connection unless you click **Check for Updates** yourself.
- **What permissions are for:**
  - **Accessibility:** Used to keep your cursor steady during edge slides and send `⌘V` when pasting from Clipboard History.
  - **Trackpad touch access:** Reads finger position only on the edges of the trackpad to detect edge slides and double-taps.
  - **Desktop / Documents / Downloads & Automation (optional, prompted by macOS only when needed):** Folder access lets you copy/paste files stored in protected folders; Automation lets App Switcher list and focus open browser tabs.
- **Open source:** Every line of code is right here in this repository so you can read it or build the app yourself.

## Install

Requirements: macOS 14 or newer on a MacBook with a Force Touch trackpad (all Apple Silicon M1/M2/M3/M4+ MacBooks, MacBook Air 2018+, MacBook Pro 2015+, or an external Magic Trackpad 2+).

### Option 1: Download the App

1. From [Releases](https://github.com/Hanserq/Tackpad/releases), download:
   - **Apple Silicon (M1/M2/M3/M4+):** `Tackpad-v1.3.0-arm64.dmg` / `Tackpad-v1.3.0-arm64.zip` (smaller download)
   - **Universal (Intel + Apple Silicon):** `Tackpad-v1.3.0-universal.dmg` / `Tackpad-v1.3.0-universal.zip`
2. Open the `.dmg` (or double-click the `.zip`) and drag **Tackpad.app** into your **Applications** folder.
3. Because Tackpad is a free independent app without a paid Apple Developer certificate, macOS shows an unidentified developer notice the first time you open it.
4. To open it safely: try launching **Tackpad** once, then go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.

### Option 2: Build from Source

Requires Xcode or Apple Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/Hanserq/Tackpad.git
cd Tackpad
./scripts/build-app.sh
cp -R dist/Tackpad.app /Applications/
open /Applications/Tackpad.app
```

## First-Time Setup

1. Click the **Tackpad** icon in your menu bar and open **Settings…** (`⌘,`).
2. Under **General → Permissions**, open **Accessibility** in System Settings and enable **Tackpad** so cursor locking and auto-paste work cleanly.
3. Click **Edge Zones → Preview on Screen** to see where each edge zone sits on your trackpad.

## Support

Tackpad is completely free to download and use. If you find it useful every day, you can support future updates here:

- [GitHub Sponsors](https://github.com/sponsors/Hanserq) *(coming soon)*

## License

[MIT](LICENSE)
