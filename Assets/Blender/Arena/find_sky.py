"""Where the sky shows in an arena that has a roof: rays from eyes inside to all sides, against the blocks the game builds. It has to say 0.

  OUT=<folder> bash view.sh Nexus TheCore 4 0.5 none                       (writes <folder>/parts_TheCore.txt)
  ../blender.sh find_sky.py -- <folder>/parts_TheCore.txt 6,12 -10,40 25,0 0,-25      (heights of the eyes, then x,z of each)

Only blocks count: a cylinder or a wedge that stands in the way is no wall.
"""
import re
import sys

import numpy as np

path, heights, *spots = sys.argv[sys.argv.index("--") + 1:]
blocks = []
for size, cf in re.findall(r'shape = "Block", size = \{ ([^}]*) \}, cf = \{ ([^}]*) \}', open(path, encoding="utf-8").read()):
    c = np.array([float(n) for n in cf.split(",")])
    blocks.append((c[:3], c[3:].reshape(3, 3), np.array([float(n) for n in size.split(",")]) / 2))

yaw, pitch = (a.ravel() for a in np.meshgrid(np.radians(np.arange(0, 360)), np.radians(np.arange(-20, 61))))
ways = np.stack([np.sin(yaw) * np.cos(pitch), np.sin(pitch), np.cos(yaw) * np.cos(pitch)], -1)
total = 0
for spot in spots:
    x, z = map(float, spot.split(","))
    for y in map(float, heights.split(",")):
        eye, free = np.array([x, y, z]), np.arange(len(ways))
        for middle, turn, half in blocks:
            at, way = turn.T @ (eye - middle), ways[free] @ turn
            with np.errstate(divide="ignore", invalid="ignore"):
                a, b = (-half - at) / way, (half - at) / way
            near, far = np.nanmax(np.minimum(a, b), 1), np.nanmin(np.maximum(a, b), 1)
            free = free[~((far >= near) & (far > 0))]
        total += len(free)
        where = sorted({(round(np.degrees(yaw[i]) / 10) * 10, round(np.degrees(pitch[i]) / 10) * 10) for i in free})
        print(f"eye {x:g}, {y:g}, {z:g}: {len(free)} of {len(ways)} rays reach the sky" + (f", near (degrees from +Z to +X, up) {where[:8]}" if where else ""))
print("total", total)
