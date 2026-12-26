#!/bin/sh
# Pictures of the interfaces without Studio: tools/look.sh <folder> [part of a page's name]. The layout is UnitTest/Screen's,
# the letters are those of the engine's own Oswald. Needs Edge and an installed Roblox; what stands behind is only a colour.
set -e
cd "$(dirname "$0")/.."
to=$1; only=$2
mkdir -p "$to"
to=$(cd "$to" && pwd -W 2>/dev/null || pwd)
"${LUNE:-lune}" run tools/localtest.luau --script tools/look.luau > "$to/pages.txt"
font=$(ls -d "$LOCALAPPDATA"/Roblox/Versions/*/content/fonts/Oswald-Regular.ttf | head -1)
python - "$to" "$only" "$font" <<'PY'
import os, pathlib, subprocess, sys
to, only, font = sys.argv[1:4]
edge = next(p for p in (os.path.join(os.environ.get(v, ""), r"Microsoft\Edge\Application\msedge.exe") for v in ("ProgramFiles(x86)", "ProgramFiles")) if os.path.exists(p))
head = """<meta charset=utf-8><style>@font-face{font-family:Oswald;src:url('%s')}
body{margin:0;overflow:hidden;background:linear-gradient(#c9b08a 0,#a8865c 38%%,#7d6242 39%%,#b0946a 100%%)}
div{position:absolute;box-sizing:border-box;display:flex;align-items:center;white-space:pre;font-family:Oswald;line-height:1}</style>""" % pathlib.Path(font).as_uri()
for part in open(os.path.join(to, "pages.txt"), encoding="utf8").read().split("=== ")[1:]:
    first, body = part.split("\n", 1)
    name, w, h = first.split(" ")
    if only not in name:
        continue
    page = os.path.join(to, name + ".html")
    open(page, "w", encoding="utf8").write(head + body)
    subprocess.run([edge, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files", "--user-data-dir=" + os.path.join(to, "edge"),
        "--window-size=%s,%s" % (w, h), "--screenshot=" + os.path.join(to, name + ".png"), pathlib.Path(page).as_uri()], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
    print(os.path.join(to, name + ".png"))
PY
