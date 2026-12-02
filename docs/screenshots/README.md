# README screenshots and GIFs

The images used by both READMEs (English and Chinese). Save a new image under the same name and both pick it up without any link changes.

| File | Size | What to show |
| --- | --- | --- |
| `hero.gif` | 1200 × 750 | Side layout, count 3. Open three windows one after another: each new one takes the main tile and the others move right. End with a fourth window stacking. |
| `layout-side.png` | 2400 × 1500 | Side layout with three windows (drawn, see below) |
| `layout-grid.png` | 2400 × 1500 | Grid layout with four windows, 2 × 2 (drawn) |
| `layout-columns.png` | 2400 × 1500 | Columns layout with three windows (drawn) |
| `layout-rows.png` | 2400 × 1500 | Rows layout with three windows (drawn) |
| `stacking.gif` | 1200 × 750 | A full screen gets one more window and it stacks on the focused tile. Hover the bubbles above the tile so they open into the icon strip, click another icon, move away. |
| `drag.gif` | 1200 × 750 | Drag a window by its title bar over another tile, pause so the highlight shows, let go. Then drag one onto empty desktop so it snaps back. |
| `panel-dark.png` | 762 × 1044 | The menu bar panel in dark mode, cropped to the panel |
| `panel-light.png` | 762 × 1044 | The same panel in light mode |

The sizes are suggestions; keeping 16:10 is what matters for the desktop shots. The READMEs set the display width with `width`, so 2× images work too, at the cost of a bigger repository.

Use plain apps with recognizable windows (Finder, Notes, Safari, TextEdit) and turn off other window managers such as Loop while recording, or they will catch the ⌃⌥ keys.

## Recording a GIF

Record the screen with ⇧⌘5 (`.mov`), then convert it with ffmpeg:

```sh
ffmpeg -i hero.mov -vf "fps=15,scale=1200:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" hero.gif
```

Try to keep each GIF under 10 MB, or the GitHub page loads slowly. Drop to `fps=12` or a width of 960 if a file is too big.

If you'd rather use video, edit the README on GitHub, drag the `.mp4` into the editor, and replace the matching `<img>` line with the `user-attachments` link GitHub inserts.

## The layout images

The four `layout-*.png` images are drawn, not screenshots: a small AppKit script places mock windows on a 1200 × 750 pt screen (menu bar 26 pt, gap 8, main ratio 0.5) using the app's own `LayoutEngine.frames`, and renders them at 2×. So the tile geometry is exactly what Giornata produces with the default settings.
