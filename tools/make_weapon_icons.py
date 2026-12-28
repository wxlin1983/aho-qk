#!/usr/bin/env python3
"""Draw the HUD weapon silhouettes from the weapon models: python3 tools/make_weapon_icons.py (needs numpy).

Writes ui/weapon_icons.png, one 96x40 tile per weapon in WeaponDefs.LIST order, muzzle to the right, white on
transparent; ui/game_hud.gd tints it. Rerun after changing tools/blender/build_guns.py, then import.
"""
import json
import os
import struct
import zlib

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
IDS = ["gauntlet", "mg", "sg", "gl", "rl", "lg", "rg", "pg"]
TILE, SS, PAD = (96, 40), 6, 2           # Tile size, supersampling, padding in final pixels.


def triangles(path):
    """Side view (forward, up) of every triangle in a .glb."""
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    doc, blob = json.loads(data[20:20 + n]), data[28 + n:]

    def read(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[a["componentType"]]
        width = {"SCALAR": 1, "VEC3": 3}[a["type"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(blob, kind, a["count"] * width, start).reshape(-1, width)
    out = []
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        shift = np.array(node.get("translation", (0, 0, 0)))
        for prim in doc["meshes"][node["mesh"]]["primitives"]:
            p = read(prim["attributes"]["POSITION"]) + shift
            out.append(np.stack([-p[:, 2], p[:, 1]], 1)[read(prim["indices"])[:, 0]].reshape(-1, 3, 2))
    return np.concatenate(out)


def icon(tris):
    w, h = TILE[0] * SS, TILE[1] * SS
    lo, hi = tris.reshape(-1, 2).min(0), tris.reshape(-1, 2).max(0)
    k = min((w - 2 * PAD * SS) / (hi[0] - lo[0]), (h - 2 * PAD * SS) / (hi[1] - lo[1]))
    q = (tris - (lo + hi) / 2) * k * (1, -1) + (w / 2, h / 2)
    img = np.zeros((h, w), bool)
    for a, b, c in q:
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
        yy, xx = np.mgrid[y0:y1, x0:x1] + 0.5
        side = [(q2[0] - p[0]) * (yy - p[1]) - (q2[1] - p[1]) * (xx - p[0]) for p, q2 in ((a, b), (b, c), (c, a))]
        img[y0:y1, x0:x1] |= np.all([s >= 0 for s in side], 0) | np.all([s <= 0 for s in side], 0)
    return img.reshape(TILE[1], SS, TILE[0], SS).mean((1, 3))


def main():
    alpha = np.concatenate([icon(triangles(os.path.join(ROOT, "models", "weapons", i + ".glb"))) for i in IDS], 1)
    h, w = alpha.shape
    rgba = np.full((h, w, 4), 255, np.uint8)
    rgba[..., 3] = np.round(alpha * 255)
    raw = np.concatenate([np.zeros((h, 1), np.uint8), rgba.reshape(h, -1)], 1).tobytes()

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body))
    with open(os.path.join(ROOT, "ui", "weapon_icons.png"), "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    print(f"ui/weapon_icons.png: {w}x{h}")


if __name__ == "__main__":
    main()
