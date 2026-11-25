<!-- Screenshots and GIFs live in docs/screenshots/. Replace a file with one of the same name; the list is in docs/screenshots/README.md -->

<p align="center">
  <img src="design-refs/cover/giornata-social-preview@2x.jpg" width="100%" alt="Giornata cover: a fresco wall in progress, painting Monet's Impression, Sunrise, with the name written on today's fresh patch of plaster">
</p>

<div align="center">

# Giornata

**A painting a day, hung on your Mac.**

Intro, gallery, viewer and notes in one window. The paintings stay on your Mac, there is no account, and it works offline.

[简体中文](README.md) · English

<p align="center">
  <a href="#build-from-source"><img src="https://img.shields.io/badge/macOS-12%2B-4E7075?logo=apple&amp;logoColor=white" alt="macOS 12 or later"></a>
  <a href="https://flutter.dev"><img src="https://img.shields.io/badge/Flutter-3.50-4E7075?logo=flutter&amp;logoColor=white" alt="Flutter 3.50"></a>
  <a href="#download"><img src="https://img.shields.io/badge/release-coming%20soon-8A8172" alt="Release coming soon"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-C9512F" alt="MIT license"></a>
</p>

[Features](#features) · [Shortcuts](#keyboard-shortcuts) · [Download](#download) · [Build from source](#build-from-source) · [Artworks and licences](#artworks-and-licences)

</div>

<p align="center">
  <img src="docs/screenshots/hero.png" width="900" alt="Today's painting filling the wall, with the info pane on the right">
</p>

## The name

Fresco is painted into wet plaster, so each morning the painter lays only as much fresh plaster as they can finish that day. Italians call that patch a giornata, "a day", and a whole wall is built from them. Giornata gives you one painting a day.

The cover is drawn by the p5.js sketch in [`design-refs/cover/`](design-refs/cover/): a wall being painted with Monet's *Impression, Sunrise*, where the freshly plastered patch at the bottom left is today.

The interface is Chinese only for now, and only the macOS version exists.

## Features

### Today's painting (今日一画)

<p align="center"><img src="docs/screenshots/intro.gif" width="820" alt="Intro: the painting fills the window and the title sits in an empty area"></p>

The app opens with an intro. Today's painting fills the window, and the title, artist and date are set in an empty part of the picture. Giornata first runs Apple Vision to find the subject and any faces, then places the type around them: large vertical or horizontal type when there is room, a small corner label when there isn't. If the text lacks contrast against the painting, it gets a translucent backing or a shadow. Press Space, Return or Esc to go in.

The painting can change every hour, every 3, 6 or 12 hours, or every N days. ⌘← and ⌘→ step to the previous and next painting, and ⌘T goes back to today.

### Gallery (画廊)

<p align="center"><img src="docs/screenshots/gallery.png" width="820" alt="Gallery: paintings in equal-height rows with filters at the top"></p>

Every work sits in justified rows of equal height, uncropped. Filters at the top narrow the wall by artist, movement, genre and composition, and ⌘F opens search.

### Viewer and info pane

<p align="center"><img src="docs/screenshots/viewer.gif" width="820" alt="Opening a painting from the gallery, then zooming in"></p>

Click a thumbnail and the painting flies along a curve into the viewer; going back shrinks it into its tile again. ⌘= and ⌘- zoom, ⌘0 switches between fit and 100%, and double-click zooms too. The info pane on the right shows a looking prompt, things to notice, the date and the collection, with room for your own notes underneath.

### Favourites, notes and history (足迹)

<p align="center"><img src="docs/screenshots/history.png" width="820" alt="History: the daily paintings by day"></p>

⌘D adds a favourite and ⌘N writes a note. History keeps the paintings you saw, day by day, and the calendar takes you back to any day's painting.

### Appearance

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/theme-linen.png" alt="Linen theme"></td>
    <td width="50%"><img src="docs/screenshots/theme-night.png" alt="Night theme"></td>
  </tr>
  <tr>
    <td align="center">Linen 亚麻 (default)</td>
    <td align="center">Night 夜展</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/theme-starry.png" alt="Starry Night theme"></td>
    <td width="50%"><img src="docs/screenshots/theme-jiangshan.png" alt="Blue-green theme"></td>
  </tr>
  <tr>
    <td align="center">Starry Night 星月夜</td>
    <td align="center">Blue-green 青绿</td>
  </tr>
</table>

There are four base palettes (Lime, Linen, Graphite and Night) and six themes that take their colours from paintings: Sunrise and Haystack from Monet, Starry Night from van Gogh, Wave from Hokusai, Pearl from Vermeer, and Blue-green from Wang Ximeng's *A Thousand Li of Rivers and Mountains*. Text and button colours in those six are tuned to minimum contrast ratios.

The toolbar is a native NSToolbar. On macOS 26 the toolbar, the sidebar search field and the controls in Settings use the system's Liquid Glass. On older systems, or with Reduce Transparency on, those controls switch to a translucent material the app draws itself.

### Import your own paintings

<p align="center"><img src="docs/screenshots/settings.png" width="820" alt="Settings: appearance themes and the collection pack"></p>

Pick a folder or single files in Settings → Import and export. Giornata recognises images by their file header, drops duplicates by SHA-256, and flags anything with a short side under 400 px as too small (you can still add it). Originals are copied into the app's sandbox, so they still open after you delete the source file. A file named `艺术家《作品名》（年份）` (artist, title in 《》, year) is split into artist, title and date.

### Collection pack (in preparation)

[`masterpieces-500/`](masterpieces-500/) holds the scripts that assemble 500 public-domain paintings dated 1305 to 1916. Each work records its collection, the original image URL and a checksum, and is tagged by movement, genre and composition. The pack comes in two sizes: standard, about 954 MB, with thumbnails and 2400 px reading images; and HD, about 1.97 GB, with the originals.

The pack will be published on Releases and downloaded from Settings → Collection pack (作品包). If you already imported the same paintings from a folder, Giornata matches them by the original's checksum and fills in title, artist, date and categories in place, leaving favourites and notes alone.

## Keyboard shortcuts

| Keys | Action | Keys | Action |
| --- | --- | --- | --- |
| ⌘T | Today's painting | ⌘F | Search |
| ⌘← / ⌘→ | Previous / next day (previous / next painting when it changes hourly) | ⌘D | Favourite |
| ⌘= / ⌘- | Zoom in / out | ⌘N | New note |
| ⌘0 | Fit / 100% | ⇧⌘I | Import |
| ⌃⌘S | Toggle sidebar | ⌥⌘I | Toggle info pane |
| ⌃⌘F | Full screen | ⌘, | Settings |

## Privacy

Paintings, favourites, notes and settings live in the app's sandbox (`~/Library/Containers/art.dayart.dayArt`). There is no account and no analytics. The app goes online only to download the collection pack.

## Download

There is no installer yet. The first version goes on [Releases](https://github.com/M1688-cpu/giornata/releases) once in-app downloading of the collection pack is finished. Until then you can build it from source.

## Build from source

You need Xcode and Flutter 3.50 (Dart 3.14). The deployment target is macOS 12, but the app has only been run on macOS 27 so far; Liquid Glass needs macOS 26 or later.

```sh
git clone https://github.com/M1688-cpu/giornata.git
cd giornata/day_art
flutter pub get
flutter run -d macos             # debug run
flutter test                     # unit tests
flutter build macos --release    # build/macos/Build/Products/Release/Giornata.app
```

Integration tests, the screenshot tour script and module notes are in [day_art/README.md](day_art/README.md) (Chinese).

## What's in the repo

| Path | Contents |
| --- | --- |
| [`day_art/`](day_art/) | The Flutter app, macOS target only for now |
| [`masterpieces-500/`](masterpieces-500/) | Scripts that select, download, verify, categorise and pack the collection, plus the work list |
| [`design-refs/cover/`](design-refs/cover/) | p5.js source and render script for the repository cover |
| [`design-refs/icons/`](design-refs/icons/) | Eight icon directions; the app uses L1 |
| [`design-refs/tools/`](design-refs/tools/) | Generators for the artist theme palettes and the intro subject data |
| [`docs/screenshots/`](docs/screenshots/) | Screenshots and GIFs for this README |

## Artworks and licences

The code is MIT licensed.

The app bundles five sample paintings. The preview of Repin's *Barge Haulers on the Volga* comes from a public-domain reproduction on Wikimedia Commons. The paintings by Monet, Anguissola, Munch and Moillon are in the public domain, but the licence of their preview images is still being checked; they will be replaced with images from open museum collections.

The repository does not contain the collection pack's images. The scripts take images only from museum open-access collections marked CC0 or public domain, and from Wikimedia Commons files tagged public domain. Of the 500 works, 386 come from Wikimedia Commons, 57 from The Metropolitan Museum of Art, 34 from the National Gallery of Art in Washington, 11 from the Art Institute of Chicago, 10 from the Rijksmuseum and 2 from the Cleveland Museum of Art. Per-work sources are in [masterpieces-500/SOURCES.md](masterpieces-500/SOURCES.md).

The cover uses Monet's *Impression, Sunrise* (1872, public domain), the Instrument Serif and DM Mono fonts (OFL) and p5.js (LGPL-2.1); their licence files are in `design-refs/cover/`.

## Acknowledgements

- [Flutter](https://flutter.dev) and community packages including sqflite, shared_preferences, file_selector and flutter_svg
- Wikidata for movement and genre data, and the museums above for their open-access images
- [logo-design-skill](https://github.com/kaankiziltug/logo-design-skill), [huashu-design](https://github.com/alchaincyf/huashu-design) and [icon-composer-mcp](https://github.com/ethbak/icon-composer-mcp), used for the icon directions

## License

[MIT](LICENSE)
