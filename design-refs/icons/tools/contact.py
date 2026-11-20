"""contact.py OUT.png SVG... [--big N] [--bg #hex] : quick contact sheet (big + 64/32/16) via headless Chrome."""
import sys, os, pathlib, subprocess, html
args = sys.argv[1:]
out = args.pop(0); big = 240; bg = "#ffffff"
if "--big" in args: i = args.index("--big"); big = int(args[i+1]); del args[i:i+2]
if "--bg" in args: i = args.index("--bg"); bg = args[i+1]; del args[i:i+2]
cells = []
for f in args:
    u = pathlib.Path(f).resolve().as_uri()
    small = "".join(f'<img src="{u}" width="{s}" height="{s}" style="margin-right:10px">' for s in (64, 32, 16))
    cells.append(f'<div class="c"><img src="{u}" width="{big}" height="{big}"><div class="s">{small}</div><div class="n">{html.escape(pathlib.Path(f).name)}</div></div>')
cols = min(len(cells), 4)
w = cols * (big + 40) + 40
rows = (len(cells) + cols - 1) // cols
h = rows * (big + 130) + 40
page = f'''<!doctype html><meta charset="utf-8"><style>body{{margin:0;padding:20px;background:{bg};font:13px -apple-system,sans-serif;color:#666;display:grid;grid-template-columns:repeat({cols},{big+40}px)}}.c{{padding:10px}}.s{{display:flex;align-items:flex-end;margin-top:10px;height:64px}}.n{{margin-top:6px}}</style>{"".join(cells)}'''
tmp = pathlib.Path(out).with_suffix(".html"); tmp.write_text(page)
subprocess.run([sys.executable, "-I", os.path.expanduser("~/.claude/skills/logo-design/scripts/render_png.py"), str(tmp), "-o", out, "--width", str(w), "--height", str(h)], check=True)
