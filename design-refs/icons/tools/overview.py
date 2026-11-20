"""overview.py ICONS_DIR OUT.png : 8 sets in a 4x2 grid — light large, dark / tinted dark / clear small, true 32 and 16 px."""
import os, sys
from PIL import Image, ImageDraw, ImageFont
root, out = sys.argv[1], sys.argv[2]
sets = [("L1-giornate", "L1 日出一块", "logo-design-skill"), ("L2-seamed-g", "L2 两天的 G", "logo-design-skill"),
        ("H1-book-jacket", "H1 书衣", "huashu-design"), ("H2-passe-partout", "H2 卡纸", "huashu-design"),
        ("F1-night-gallery", "F1 夜展", "自由发挥"), ("F2-meridiana", "F2 日晷", "自由发挥"),
        ("F3-impasto", "F3 一笔", "自由发挥"), ("F4-placard", "F4 展签", "自由发挥")]
HG = "/System/Library/Fonts/Hiragino Sans GB.ttc"
f1, f2 = ImageFont.truetype(HG, 26, index=1), ImageFont.truetype(HG, 17, index=0)
CW, CH, M = 400, 560, 36
W, H = M + 4 * (CW + M), M + 2 * (CH + M) - 10
im = Image.new("RGB", (W, H), "#DCDAD5"); d = ImageDraw.Draw(im)
def put(img, size, xy):
    t = img.resize((size, size), Image.LANCZOS); im.paste(t, xy, t)
for i, (folder, name, how) in enumerate(sets):
    x = M + (i % 4) * (CW + M); y = M + (i // 4) * (CH + M)
    pv = os.path.join(root, folder, "preview")
    L = Image.open(os.path.join(pv, "light.png")).convert("RGBA")
    put(L, 320, (x + 40, y))
    for j, n in enumerate(("dark", "tinted-dark", "clear-light")):
        put(Image.open(os.path.join(pv, n + ".png")).convert("RGBA"), 92, (x + 40 + j * 104, y + 338))
    put(L, 32, (x + 40 + 3 * 104 + 2, y + 338 + 60)); put(L, 16, (x + 40 + 3 * 104 + 44, y + 338 + 76))
    d.text((x + 40, y + 452), name, font=f1, fill="#1A1814")
    d.text((x + 40, y + 492), how, font=f2, fill="#6A655C")
im.save(out); print("wrote", out, im.size)
