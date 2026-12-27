#!/bin/sh
# Pictures of the interfaces without Studio: tools/look.sh <folder> [part of a page's name]. The layout is UnitTest/Screen's,
# the letters are those of the engine's own Oswald. Needs Windows with Edge, Python and an
# installed Roblox; what stands behind the interface is only a colour.
set -e
cd "$(dirname "$0")/.."
to=$1; only=$2
mkdir -p "$to"
to=$(cd "$to" && pwd -W 2>/dev/null || pwd)
ONLY=$only "${LUNE:-lune}" run tools/localtest.luau --script tools/look.luau > "$to/pages.txt"
font=$(ls -d "$LOCALAPPDATA"/Roblox/Versions/*/content/fonts/Oswald-Regular.ttf | head -1)
python - "$to" "$only" "$font" <<'PY'
import os, pathlib, subprocess, sys
to, only, font = sys.argv[1:4]
edge = next(p for p in (os.path.join(os.environ.get(v, ""), r"Microsoft\Edge\Application\msedge.exe") for v in ("ProgramFiles(x86)", "ProgramFiles")) if os.path.exists(p))
head = """<meta charset=utf-8><style>@font-face{font-family:Oswald;src:url('%s')}
body{margin:0;overflow:hidden}
section{position:absolute;overflow:hidden;background:linear-gradient(#c9b08a 0,#a8865c 38%%,#7d6242 39%%,#b0946a 100%%)}
div{position:absolute;box-sizing:border-box;display:flex;align-items:center;white-space:pre;font-family:Oswald;line-height:1}</style>""" % pathlib.Path(font).as_uri()
# All pages stand on one sheet, for it is the start of the browser that takes its time; the sheet is cut up afterwards.
pages, x, y, wide, high = [], 0, 0, 0, 0 # in columns: the browser draws nothing beyond 16384 points
sheet = [head]
for part in open(os.path.join(to, "pages.txt"), encoding="utf8").read().split("=== ")[1:]:
    first, body = part.split("\n", 1)
    name, w, h = first.split(" ")
    if only in name:
        w, h = int(w), int(h)
        if y + h > 8000:
            x, y = wide, 0
        sheet.append('<section style="left:%dpx;top:%dpx;width:%dpx;height:%dpx">%s</section>' % (x, y, w, h, body))
        pages.append((name, x, y, w, h))
        y += h
        wide, high = max(wide, x + w), max(high, y)
page, picture = os.path.join(to, "sheet.html"), os.path.join(to, "sheet.png")
open(page, "w", encoding="utf8").write("".join(sheet))
subprocess.run([edge, "--headless=new", "--disable-gpu", "--no-first-run", "--hide-scrollbars", "--allow-file-access-from-files", "--user-data-dir=" + os.path.join(to, "edge"),
    "--window-size=%d,%d" % (wide, high), "--screenshot=" + picture, pathlib.Path(page).as_uri()], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300)
cut = ["Add-Type -AssemblyName System.Drawing", "$whole = [System.Drawing.Bitmap]::new('%s')" % picture]
for name, left, top, w, h in pages:
    file = os.path.join(to, name + ".png")
    cut.append("$p = $whole.Clone([System.Drawing.Rectangle]::new(%d, %d, %d, %d), $whole.PixelFormat); $p.Save('%s'); $p.Dispose()" % (left, top, w, h, file))
    print(file)
subprocess.run(["powershell", "-NoProfile", "-Command", "-"], input="\n".join(cut) + "\n", text=True, check=True)
PY
