"""Writes a Rojo-style sourcemap for src/ so luau-lsp can resolve script.Parent requires. Usage: sourcemap.py OUT"""
import json, os, sys
ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src")
SERVICES = {"ServerScriptService", "ServerStorage", "ReplicatedStorage", "StarterPlayer"}

def node(path, name, cls):
    children = []
    for entry in sorted(os.listdir(path)):
        full = os.path.join(path, entry)
        if os.path.isdir(full):
            children.append(node(full, entry, "StarterPlayerScripts" if entry == "StarterPlayerScripts" else "Folder"))
        elif entry.endswith(".luau"):
            stem, kind = entry[:-5], "ModuleScript"
            for suffix, c in ((".server", "Script"), (".client", "LocalScript")):
                if stem.endswith(suffix):
                    stem, kind = stem[: -len(suffix)], c
            children.append({"name": stem, "className": kind, "filePaths": [full.replace("\\", "/")]})
    return {"name": name, "className": cls, "children": children}

tree = {"name": "game", "className": "DataModel", "children": [
    node(os.path.join(ROOT, d), d, d) for d in sorted(os.listdir(ROOT)) if d in SERVICES]}
json.dump(tree, open(sys.argv[1], "w"), indent=1)
