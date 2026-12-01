<!-- Screenshots and GIFs live in docs/screenshots/. Replace a file with one of the same name; the list is in docs/screenshots/README.md -->

<p align="center">
  <img src="docs/icon.png" width="128" alt="Giornata app icon">
</p>

<div align="center">

# Giornata

**Automatic window tiling, run from the macOS menu bar.**

Open a window and Giornata gives it a tile. Once the screen is full, new windows stack on the tile you're working in, and a small grip above the tile switches between them.

English · [简体中文](README.zh-CN.md)

<p align="center">
  <a href="#download"><img src="https://img.shields.io/badge/macOS-14%2B-4E7075?logo=apple&amp;logoColor=white" alt="macOS 14 or later"></a>
  <a href="#build-from-source"><img src="https://img.shields.io/badge/Swift-6-4E7075?logo=swift&amp;logoColor=white" alt="Swift 6"></a>
  <a href="https://github.com/M1688-cpu/giornata/releases/latest"><img src="https://img.shields.io/github/v/release/M1688-cpu/giornata?color=8A8172" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-C9512F" alt="MIT license"></a>
</p>

[Features](#features) · [Shortcuts](#keyboard-shortcuts) · [Download](#download) · [Build from source](#build-from-source)

</div>

<p align="center">
  <img src="docs/screenshots/hero.gif" width="900" alt="Windows opening one after another and falling into tiles">
</p>

## Features

### Automatic tiling

A new window goes into the main tile and the others each move over one place. Close a window and the rest close the gap. Minimized windows, and windows of apps you hide, leave the layout and come back when you bring them back. Tiling pauses while Stage Manager is on and picks up again when you turn it off.

### Four layouts

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/layout-side.png" alt="Side layout"></td>
    <td width="50%"><img src="docs/screenshots/layout-grid.png" alt="Grid layout"></td>
  </tr>
  <tr>
    <td align="center">Side (default)</td>
    <td align="center">Grid</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/layout-columns.png" alt="Columns layout"></td>
    <td width="50%"><img src="docs/screenshots/layout-rows.png" alt="Rows layout"></td>
  </tr>
  <tr>
    <td align="center">Columns</td>
    <td align="center">Rows</td>
  </tr>
</table>

Side puts the main window on the left and the rest in one column on the right. Grid splits the windows into two columns: three windows make one large tile and two small ones, four make a 2 × 2 grid, and five put two on the left and three on the right. Columns sets every window side by side, and Rows stacks them at full width. On a portrait screen, Side and Grid turn sideways so the main tile is on top.

Each screen keeps its own layout and window count (1 to 8, default 3). Change them in the menu bar panel, or switch layouts with ⌃⌥1 to ⌃⌥4.

### Stacks

<p align="center"><img src="docs/screenshots/stacking.gif" width="820" alt="A fourth window stacking on a tile, then switching windows from the grip"></p>

When a screen already holds as many windows as its count, the next window stacks on top of the tile you're working in. The window underneath keeps the same frame behind it. A row of bubbles floats above a stacked tile, one per window, with the front one drawn larger. Hover them and they open into a strip of app icons; click an icon to bring that window forward. ⌃⌥] and ⌃⌥[ step through a stack from the keyboard.

Some apps won't shrink below a certain size. Giornata remembers each app's minimum size and stacks a window that doesn't fit into a tile that's big enough, trying the main tile first. It floats the window only when no tile is big enough. If a window leaves its tile to join a stack, a window from that stack that fits moves into the empty tile, so the layout keeps the same number of tiles.

### Drag and drop

<p align="center"><img src="docs/screenshots/drag.gif" width="820" alt="Dragging a window over another tile, which lights up, then dropping it"></p>

Drag a tiled window over another tile and that tile lights up. Let go and the window lands on top of the tile's stack. Only the window you dragged moves; if its old tile is now empty, a window from that tile's stack takes its place. Drop it somewhere that isn't a tile and it snaps back. Dropping onto a tile on another screen works the same way.

### Keyboard

<p align="center"><img src="docs/screenshots/keyboard.gif" width="820" alt="Swapping tiles with arrow keys and changing layouts from the keyboard"></p>

Every default shortcut starts with ⌃⌥. The arrow keys swap the focused window's tile with its neighbor, Return makes it the main window, and F takes it out of the layout and centers it on the screen, or puts it back. You can rebind or turn off any shortcut in Settings → Keyboard. The full list is [below](#keyboard-shortcuts).

### Menu bar panel

<p align="center"><img src="docs/screenshots/panel.png" width="820" alt="The menu bar panel with one screen and a stacked tile"></p>

The menu bar icon opens a glass panel. At the top are the auto tiling switch and a status line. Below that, each screen has a section with the four layouts, a window count stepper and its tiles, including how many windows each stack holds. The layout thumbnails come from the same code that places the windows, so they match what you get. Settings, Rearrange Now and Quit are along the bottom.

On macOS 26 and later the panel and the grip use Liquid Glass. On macOS 14 and 15 they fall back to the system material.

### Settings

<p align="center"><img src="docs/screenshots/settings.png" width="820" alt="The Settings window"></p>

- General: language (English or Simplified Chinese), launch at login, the auto tiling switch, and whether Accessibility access is granted.
- Layout: the gap between windows (0 to 24 pt, default 8) and how much of the screen the main window takes (50% or 60%). This tab also sets the layout and window count for screens Giornata hasn't seen before.
- Keyboard: record a new shortcut, or press Delete to turn one off.
- Floating Apps: apps whose windows are never tiled. ⌃⌥F floats a single window without adding its app here.

## Keyboard shortcuts

| Keys | Action | Keys | Action |
| --- | --- | --- | --- |
| ⌃⌥1 | Grid layout | ⌃⌥↩ | Make main window |
| ⌃⌥2 | Columns layout | ⌃⌥] / ⌃⌥[ | Next / previous window in the tile |
| ⌃⌥3 | Rows layout | ⌃⌥← → ↑ ↓ | Swap with the neighboring tile |
| ⌃⌥4 | Side layout | ⌃⌥F | Float the focused window, or tile it again |
| ⌃⌥R | Rearrange now | ⌃⌥T | Turn auto tiling on or off |

Loop and some other window tools also use ⌃⌥ with the arrow keys. When two apps register the same keys, Giornata doesn't receive them, so change the shortcut in one of the two.

## Permissions and privacy

Giornata needs Accessibility access to move and resize windows. It asks on first launch. If you skip that, the panel shows a button that opens the right page in System Settings, and tiling starts by itself once access is granted. Shortcuts are registered as Carbon hot keys and need no extra permission.

Settings are kept in the app's preferences (`com.fusuma.app`). There is no account, no analytics, and the app doesn't connect to the network.

## Download

Download `Giornata.dmg` from [Releases](https://github.com/M1688-cpu/giornata/releases/latest), open it and drag Giornata into Applications. It needs macOS 14 or later on Apple silicon.

The app isn't notarized by Apple. If macOS blocks it the first time you open it, go to System Settings → Privacy & Security and click Open Anyway.

## Build from source

You need macOS 14 or later and Swift 6, from Xcode or the Command Line Tools. The packaging script builds against the newest macOS SDK it finds; the Liquid Glass controls need the macOS 26 SDK or later.

```sh
git clone https://github.com/M1688-cpu/giornata.git
cd giornata
bash Support/run-tests.sh          # unit tests (Swift Testing)
bash Support/setup-dev-signing.sh  # optional, once: creates the "Fusuma Dev" signing identity
bash Support/build-app.sh          # Support/Giornata.app and Support/Giornata.dmg
```

For a quick debug build, run `swift build`. `run-tests.sh` uses the MacOSX26.5 SDK from the Command Line Tools; set `FUSUMA_SDKROOT` to point it at another SDK. The DMG step needs [create-dmg](https://github.com/sindresorhus/create-dmg) (`npm install --global create-dmg`).

Without the "Fusuma Dev" identity the app is signed ad hoc, and macOS asks for Accessibility access again after every rebuild. Fusuma was the app's working name, and the Swift module, source folders, bundle ID and signing identity still use it.

## What's in the repo

| Path | Contents |
| --- | --- |
| [`Sources/Fusuma/`](Sources/Fusuma/) | The app |
| [`Tests/FusumaTests/`](Tests/FusumaTests/) | Unit tests for layout geometry, the tiling model, learned minimum sizes and the grip layout |
| [`Support/`](Support/) | Build, test and signing scripts, and `Info.plist` |
| [`Resources/`](Resources/) | App icon |
| [`docs/screenshots/`](docs/screenshots/) | Images for this README |

Until November 2026 this repository held a different app with the same name, a painting-a-day viewer for the Mac. Its code is in the git history up to commit `af1b027`.

## License

[MIT](LICENSE)
