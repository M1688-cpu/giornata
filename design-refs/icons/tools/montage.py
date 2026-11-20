"""montage.py OUT.png IMG... [--cell 300] [--bg #888] [--labels a,b,...] : side-by-side previews + 32/16 px reductions."""
import sys
from PIL import Image, ImageDraw
a = sys.argv[1:]; out = a.pop(0); cell = 300; bg = "#9a9a9a"; labels = None
for k in ("--cell", "--bg", "--labels"):
    if k in a:
        i = a.index(k); v = a[i + 1]; del a[i:i + 2]
        if k == "--cell": cell = int(v)
        elif k == "--bg": bg = v
        else: labels = v.split(",")
W = len(a) * (cell + 20) + 20; H = cell + 110
im = Image.new("RGB", (W, H), bg); d = ImageDraw.Draw(im)
for i, f in enumerate(a):
    src = Image.open(f).convert("RGBA"); x = 20 + i * (cell + 20)
    im.paste(src.resize((cell, cell), Image.LANCZOS), (x, 20), src.resize((cell, cell), Image.LANCZOS))
    for j, s in enumerate((64, 32, 16)):
        t = src.resize((s, s), Image.LANCZOS); xx = x + [0, 74, 116][j]
        im.paste(t, (xx, cell + 30 + 64 - s), t)
    d.text((x + 140, cell + 80), labels[i] if labels else f.split("/")[-1], fill="#111")
im.save(out)
print("wrote", out, im.size)
