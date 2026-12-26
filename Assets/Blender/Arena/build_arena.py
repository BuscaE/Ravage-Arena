"""Builds the arenas' set pieces, a kit per arena (kits/).

  blender --background --factory-startup --python-exit-code 1 --python build_arena.py [-- <Piece> ...]

Every piece is made of exact boxes, wedges and cylinders, so the parts of the game are the Blender geometry. Writes
Source/<Piece>.blend and src/ServerStorage/VoxelLab/ArenaPieces/<Piece>.luau.

Few parts are solid: a wall that a blade or a foot meets is one plain box, and what lies on it is decoration without
collision. `group` names parts that the game moves or breaks on their own, `moves` how far, `body` the one box that stands
for a piece of many parts.
"""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from kits import colosseum, nexus, underground, wasteland  # noqa: E402

KITS = (colosseum, underground, nexus, wasteland)
PIECES = {"".join(w.capitalize() for w in f.__name__.split("_")): f for kit in KITS for f in kit.PIECES}
wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(PIECES)
for piece in wanted:
    PIECES[piece]()
