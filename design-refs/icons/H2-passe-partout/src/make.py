"""H2 卡纸 (huashu-design candidate 4, macOS 26 glass layering). Two bottom-weighted mats step in to a small colour-field painting
in the 青绿 theme colours (blue-green field, a gold band, a deep base). No mountain peaks: that reads as the generic 'image' glyph."""
import sys; sys.path.insert(0, sys.argv[1])
from geom import *
from shapely.geometry import box as B
def ring(o, i): return B(*o).difference(B(*i))
A_out, A_in = (104, 104, 920, 920), (218, 190, 806, 752)       # mat: L/R 114, top 86, bottom 168
B_in = (272, 238, 752, 684)                                    # liner reveal: L/R 54, top 48, bottom 68
P = (284, 250, 740, 672)                                       # painting, 12 px shadow line inside the liner
matA, matB = ring(A_out, A_in), ring(A_in, B_in)
x0, y0, x1, y1 = P
field = B(x0, y0, x1, 548)
band = B(x0, 548, x1, 584)
base = B(x0, 584, x1, y1)
L = dict(bg="#E4DCCD", matA="#F8F4ED", matB="#EAE3D6", field="#4D7A70", band="#C08A3A", base="#2E4A45")
D = dict(bg="#111315", matA="#2B2D30", matB="#212326", field="#5E9286", band="#D29C4C", base="#21362F")
parts = dict(matA=matA, matB=matB, field=field, band=band, base=base)
for n, g in parts.items(): write(f"layer-{n}.svg", svg([(g, L[n])]))
order = list(parts)
write("flat-light.svg", svg([(parts[n], L[n]) for n in order], bg=L["bg"]))
write("flat-dark.svg", svg([(parts[n], D[n]) for n in order], bg=D["bg"]))
