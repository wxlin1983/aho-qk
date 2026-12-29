"""Player clips: invisible walls that stop players only; shots, sight lines and gibs pass (Damage.CLIP_LAYER).

A layout lists PLAYER_CLIPS = [(name, [(x, z), ...], y0, y1), ...], upright prisms with a convex footprint, over every
top that nothing but a rocket jump reaches (docs/LEVEL_DESIGN.md "火箭跳"). They stand flush on the top and go up to the
map's lid, so nobody can stand on them. tools/make_maps.py writes them into the scene; no rebuild or bake is needed.
tools/map_perch.gd finds the tops that still need one.
"""
import math


def box(name, x0, x1, z0, z1, y0, y1):
    return (name, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y0, y1)


def prism(name, cx, cz, r, y0, y1, sides=8):
    """Regular prism with flat faces on the axes; r = apothem, like mapkit.col_prism()."""
    c = r / math.cos(math.pi / sides)
    return (name, [(cx + c * math.cos(math.pi * (2 * i + 1) / sides), cz + c * math.sin(math.pi * (2 * i + 1) / sides))
                   for i in range(sides)], y0, y1)


def ring(name, r0, r1, y0, y1, sides):
    """Ring around the map center, one piece per side; r0 and r1 are apothems, like mapkit.ring_collision()."""
    k = 1 / math.cos(math.pi / sides)
    at = lambda r, i: (r * k * math.cos(math.tau * i / sides), r * k * math.sin(math.tau * i / sides))
    return [(f"{name}{i}", [at(r0, i), at(r1, i), at(r1, i + 1), at(r0, i + 1)], y0, y1) for i in range(sides)]
