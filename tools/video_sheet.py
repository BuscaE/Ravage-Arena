"""Contact sheet from a Studio video. blender -b --factory-startup --python tools/video_sheet.py -- VIDEO OUT.png START_S END_S COUNT COLUMNS [x0 y0 x1 y1: crop, 0..1]"""
import bpy, sys, os, tempfile
import numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
video, out, t0, t1, count, cols = a[0], a[1], float(a[2]), float(a[3]), int(a[4]), int(a[5])
crop = [float(v) for v in a[6:10]] if len(a) >= 10 else [0, 0, 1, 1]
sc = bpy.context.scene
clip = bpy.data.movieclips.load(video)
w, h, fps, n = clip.size[0], clip.size[1], clip.fps, clip.frame_duration
print("VIDEO", w, h, fps, n)
ed = sc.sequence_editor_create()
strips = ed.strips if hasattr(ed, "strips") else ed.sequences
s = strips.new_movie("v", video, channel=1, frame_start=1)
sc.render.fps = max(1, round(fps))
W = 760; H = round(W * h / w)
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, H, 100
s.transform.scale_x = s.transform.scale_y = W / w
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"
tmp = tempfile.mkdtemp()
tiles = []
for i in range(count):
    t = t0 + (t1 - t0) * i / max(1, count - 1)
    f = min(n, max(1, round(t * fps) + 1))
    sc.frame_set(f)
    sc.render.filepath = os.path.join(tmp, f"{i:03}.png")
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(sc.render.filepath)
    px = np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4)
    x0, x1, y0, y1 = int(crop[0] * W), int(crop[2] * W), int((1 - crop[3]) * H), int((1 - crop[1]) * H)
    tiles.append(px[y0:y1, x0:x1])
th, tw = tiles[0].shape[:2]
rows = -(-count // cols)
sheet = np.ones((rows * (th + 4), cols * (tw + 4), 4), dtype=np.float32)
for i, tile in enumerate(tiles):
    r, c = rows - 1 - i // cols, i % cols
    sheet[r * (th + 4):r * (th + 4) + th, c * (tw + 4):c * (tw + 4) + tw] = tile
im = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
im.pixels = sheet.ravel()
im.filepath_raw, im.file_format = out, "PNG"
im.save()
print("SHEET", im.size[0], im.size[1])
