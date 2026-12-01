# README screenshots and GIFs

All ten images here are placeholders that say what belongs in them. Save the real image under the same name and both READMEs (English and Chinese) pick it up without any link changes.

| File | Size | What to show |
| --- | --- | --- |
| `hero.gif` | 1200 × 750 | Side layout, count 3. Open three windows one after another: each new one takes the main tile and the others move right. End with a fourth window stacking. |
| `layout-side.png` | 1200 × 750 | Side layout with three windows |
| `layout-grid.png` | 1200 × 750 | Grid layout with four windows (2 × 2) |
| `layout-columns.png` | 1200 × 750 | Columns layout with three windows |
| `layout-rows.png` | 1200 × 750 | Rows layout with three windows |
| `stacking.gif` | 1200 × 750 | A full screen gets one more window and it stacks on the focused tile. Hover the bubbles above the tile so they open into the icon strip, click another icon, move away. |
| `drag.gif` | 1200 × 750 | Drag a window by its title bar over another tile, pause so the highlight shows, let go. Then drag one onto empty desktop so it snaps back. |
| `keyboard.gif` | 1200 × 750 | ⌃⌥← / ⌃⌥→ to swap, ⌃⌥↩ to make main, then ⌃⌥1 to ⌃⌥4 through the layouts. A key overlay such as KeyCastr helps. |
| `panel.png` | 1200 × 750 | The menu bar panel open over the desktop, ideally with one tile showing "2 stacked" |
| `settings.png` | 1600 × 1000 | The Settings window on the Layout or Keyboard tab |

The sizes are suggestions; keeping 16:10 is what matters. The READMEs set the display width with `width`, so 2× images work too, at the cost of a bigger repository.

Use plain apps with recognizable windows (Finder, Notes, Safari, TextEdit) and turn off other window managers such as Loop while recording, or they will catch the ⌃⌥ keys.

## Recording a GIF

Record the screen with ⇧⌘5 (`.mov`), then convert it with ffmpeg:

```sh
ffmpeg -i hero.mov -vf "fps=15,scale=1200:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse" hero.gif
```

Try to keep each GIF under 10 MB, or the GitHub page loads slowly. Drop to `fps=12` or a width of 960 if a file is too big.

If you'd rather use video, edit the README on GitHub, drag the `.mp4` into the editor, and replace the matching `<img>` line with the `user-attachments` link GitHub inserts.

## Where the placeholders came from

A small AppKit script drew them. Once every image is real, this section can go.
