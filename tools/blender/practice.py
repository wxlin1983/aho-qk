"""Shared look of the two practice levels (training, gunrange): the recruit training section of the ANVIL-7 station.
Same materials language as the arenas (ART_STYLE.md): worn steel plates, muted panels, warm lamps, ochre obstacles.
Import from tools/blender/maps/build_<id>.py.
"""
import mapscene


def materials(k, wall, trim, ceil):
    k.mat("floor", "#4C5054", metallic=0.25, roughness=0.7)
    k.mat("floor_seam", "#26282B", metallic=0.2, roughness=0.8)
    k.mat("plat", "#A08A5C", metallic=0.15, roughness=0.7)              # Things to jump on: ochre, brightest solid.
    k.mat("plat_side", "#6B5C40", metallic=0.2, roughness=0.7)
    k.mat("stair", "#A9A79F", metallic=0.05, roughness=0.75)
    k.mat("steel", "#5C6268", metallic=0.45, roughness=0.5)
    k.mat("steel_dark", "#33383D", metallic=0.45, roughness=0.55)
    k.mat("rubber", "#26292C", roughness=0.9)
    k.mat("paint", "#C9C4B4", roughness=0.85)
    mapscene.room_mats(k, wall=wall, trim=trim, ceil=ceil)


def floor(k, name, x0, x1, z0, z1, y=0.0, thick=0.6, cell=2.0, mat="floor"):
    """Walkable slab: collision, dark base in the seams and steel plates on top."""
    k.col_box("Floor" + name, x0, x1, y - thick, y, z0, z1)
    k.vbox("Floor", "floor_seam", x0, x1, y - thick, y - 0.03, z0, z1, 0)
    k.tiles("Floor", mat, x0, x1, z0, z1, y, cell=cell, thick=0.06, gap=0.02, bevel=0.015)


def platform(k, name, x0, x1, z0, z1, y0, y1, label_side=True):
    """Solid platform to stand on: ochre deck with a guide edge, darker sides with ribs and a foot."""
    k.col_box("Plat" + name, x0, x1, y0, y1, z0, z1)
    k.vbox("Plat", "plat_side", x0 + 0.08, x1 - 0.08, y0 - 0.1, y1 - 0.12, z0 + 0.08, z1 - 0.08, 0.04)
    k.vbox("Plat", "plat", x0, x1, y1 - 0.14, y1, z0, z1, 0.03)
    e = 0.07
    for a, b, c, d in ((x0, x1, z0 - 0.01, z0 + e), (x0, x1, z1 - e, z1 + 0.01), (x0 - 0.01, x0 + e, z0, z1), (x1 - e, x1 + 0.01, z0, z1)):
        k.vbox("Plat", "guide", a, b, y1 - 0.06, y1 + 0.006, c, d, 0)
    if y1 - y0 < 2.0:
        return
    for x in (x0 + 0.2, x1 - 0.2):                                      # Corner posts and upright ribs.
        for z in (z0 + 0.2, z1 - 0.2):
            k.vbox_c("Plat", "steel_dark", (x, (y0 + y1) / 2 - 0.1, z), (0.34, y1 - y0 - 0.2, 0.34), 0.04)
    for a, b, along_x in ((x0, x1, True), (z0, z1, False)):
        n = max(1, round((b - a) / 1.6))
        for i in range(1, n):
            c = a + (b - a) * i / n
            if along_x:
                k.vbox("Plat", "steel_dark", c - 0.06, c + 0.06, y0, y1 - 0.14, z0 + 0.03, z1 - 0.03, 0.02)
            else:
                k.vbox("Plat", "steel_dark", x0 + 0.03, x1 - 0.03, y0, y1 - 0.14, c - 0.06, c + 0.06, 0.02)
    k.vbox("Plat", "steel_dark", x0 - 0.02, x1 + 0.02, y0 - 0.1, y0 + 0.2, z0 - 0.02, z1 + 0.02, 0.03)


def trusses(k, x0, x1, z0, z1, top, along="z", every=6.0, drop=0.9):
    """Roof beams across the short side with a lower chord, diagonals and a work lamp under every beam."""
    span0, span1 = (x0, x1) if along == "z" else (z0, z1)
    lo, hi = (z0, z1) if along == "z" else (x0, x1)
    n = max(1, round((hi - lo) / every))

    def box(mat, a, b, ya, yb, c, w, bevel=0.03):
        if along == "z":
            k.vbox("CeilTruss", mat, a, b, ya, yb, c - w / 2, c + w / 2, bevel)
        else:
            k.vbox("CeilTruss", mat, c - w / 2, c + w / 2, ya, yb, a, b, bevel)
    for i in range(n):
        c = lo + (hi - lo) * (i + 0.5) / n
        box("steel_dark", span0, span1, top - 0.3, top, c, 0.35)
        box("steel_dark", span0, span1, top - drop, top - drop + 0.16, c, 0.2)
        m = max(2, round((span1 - span0) / 3.0))
        for j in range(m + 1):
            x = span0 + (span1 - span0) * j / m
            box("steel_dark", max(span0, x - 0.07), min(span1, x + 0.07), top - drop, top - 0.2, c, 0.14, 0)
        for f in ((0.25, 0.75) if span1 - span0 > 14 else (0.5,)):
            x = span0 + (span1 - span0) * f
            box("steel", x - 0.75, x + 0.75, top - drop - 0.16, top - drop, c, 0.36)
            box("lamp", x - 0.65, x + 0.65, top - drop - 0.2, top - drop - 0.15, c, 0.24, 0)


def wall_bands(k, x0, x1, z0, z1, y, doors=()):
    """Painted dado line on the walls (guide for the eye) plus a cable tray, broken at doors [(side, a, b)]."""
    for side in "nsew":
        along_x = side in "ns"
        lo, hi = (x0, x1) if along_x else (z0, z1)
        cuts = sorted((a, b) for s, a, b in doors if s == side)
        spans, cur = [], lo
        for a, b in cuts:
            spans.append((cur, a))
            cur = b
        spans.append((cur, hi))
        for a, b in spans:
            if b - a < 0.6:
                continue
            for ya, yb, d, mat in ((y + 1.15, y + 1.3, 0.03, "paint"), (y + 4.6, y + 4.72, 0.22, "steel_dark")):
                if along_x:
                    zz = (z0, z0 + d) if side == "n" else (z1 - d, z1)
                    k.vbox("Band", mat, a, b, ya, yb, *zz, 0)
                else:
                    xx = (x0, x0 + d) if side == "w" else (x1 - d, x1)
                    k.vbox("Band", mat, *xx, ya, yb, a, b, 0)


def face_wall(k, side, at, lo, hi, h, doors=(), every=5.0):
    """Baseboard, pilasters and wall lamps on the far face of a wall built by the neighboring room.
    side: which wall of this room it is; at: its x (w/e) or z (n/s); doors: [(a, b)] kept clear."""
    inward = 1 if side in "nw" else -1

    def box(mat, a, b, ya, yb, d, bevel=0.0):
        p, q = sorted((at, at + inward * d))
        if side in "ns":
            k.vbox("RoomTrim", mat, a, b, ya, yb, p, q, bevel)
        else:
            k.vbox("RoomTrim", mat, p, q, ya, yb, a, b, bevel)
    n = max(1, round((hi - lo) / every))
    for i in range(n + 1):
        c = min(max(lo + (hi - lo) * i / n, lo + 0.25), hi - 0.25)
        if not any(a - 0.5 < c < b + 0.5 for a, b in doors):
            box("room_trim", c - 0.25, c + 0.25, 0, h, 0.16, 0.03)
            if i < n and not any(a - 0.5 < c + every / 2 < b + 0.5 for a, b in doors):
                box("lamp", c + every / 2 - 0.6, c + every / 2 + 0.6, 2.2, 2.32, 0.04)
    cur = lo
    for a, b in sorted(doors) + [(hi, hi)]:
        if a - cur > 0.4:
            box("room_trim", cur, a, 0, 0.25, 0.12)
        cur = b


def wall_pipe(k, pts, r=0.14):
    k.pipe("Pipe", "copper", pts, r, "flange", 4.0, 10)


def lockers(k, x, z, n, face):
    """Row of recruit lockers against a wall; face is +1 or -1 along z."""
    k.col_box("CoverLocker", x, x + 0.6 * n, 0, 2.1, *sorted((z, z + 0.55 * face)))
    for i in range(n):
        a = x + 0.6 * i
        k.vbox("Prop", "steel", a + 0.01, a + 0.59, 0, 2.1, *sorted((z, z + 0.55 * face)), 0.02)
        f = z + 0.55 * face
        k.vbox("Prop", "steel_dark", a + 0.08, a + 0.52, 1.6, 1.85, *sorted((f, f + 0.015 * face)), 0)
        k.vbox("Prop", "paint", a + 0.44, a + 0.49, 0.95, 1.15, *sorted((f, f + 0.03 * face)), 0)


def bench(k, x0, x1, z0, z1):
    k.col_box("CoverBench", x0, x1, 0, 0.48, z0, z1)
    k.vbox("Prop", "crate", x0, x1, 0.4, 0.48, z0, z1, 0.02)
    for x in (x0 + 0.2, x1 - 0.2):
        k.vbox("Prop", "steel_dark", x - 0.05, x + 0.05, 0, 0.4, z0 + 0.05, z1 - 0.05, 0.01)
