"""Walkable-area bookkeeping for the open / semi / closed space ratios (docs/LEVEL_DESIGN.md).

A layout lists AREAS = [(kind, m2, label), ...] with kind in "open", "semi", "closed", built with rect()
and ring() below, and AREA_TARGET = (open %, semi %, closed %). layout_checks.checks() compares them.

  open   - large spaces: 15 m or wider, or open to the sky / an atrium.
  semi   - walks and decks open on one side to an open space (balconies, catwalks, atrium edges).
  closed - roofed rooms and corridors (ceiling <= 5 m) with no view of the main space.
"""
import math


def rect(x0, x1, z0, z1):
    return abs(x1 - x0) * abs(z1 - z0)


def ring(r0, r1, a0=0.0, a1=360.0):
    """Annulus sector area (angles in degrees)."""
    return math.pi * (r1 * r1 - r0 * r0) * abs(a1 - a0) / 360.0


def ratio(areas):
    """(open %, semi %, closed %, total m2)."""
    tot = {"open": 0.0, "semi": 0.0, "closed": 0.0}
    for kind, a, _ in areas:
        tot[kind] += a
    s = sum(tot.values()) or 1.0
    return (100 * tot["open"] / s, 100 * tot["semi"] / s, 100 * tot["closed"] / s, s)


def box_dist(p, box):
    """Distance from point (x, y, z) to an axis-aligned box (x0, x1, y0, y1, z0, z1)."""
    x0, x1, y0, y1, z0, z1 = box
    dx = max(x0 - p[0], 0.0, p[0] - x1)
    dy = max(y0 - p[1], 0.0, p[1] - y1)
    dz = max(z0 - p[2], 0.0, p[2] - z1)
    return math.sqrt(dx * dx + dy * dy + dz * dz)


def longest_view(free, blocked, step=0.2):
    """Longest straight 2D view (m) inside the union of free rectangles (x0, x1, z0, z1) minus blocked ones.
    Doors count as closed. Rays only cover +-10 degrees around the axes: enough for corridors, not for halls."""
    def ok(x, z):
        return any(a <= x <= b and c <= z <= d for a, b, c, d in free) and \
            not any(a <= x <= b and c <= z <= d for a, b, c, d in blocked)
    dirs = [(math.cos(math.radians(b + i * 0.5)), math.sin(math.radians(b + i * 0.5))) for b in (0, 90) for i in range(-20, 21)]
    best = 0.0
    for x0, x1, z0, z1 in free:
        nx, nz = round((x1 - x0) * (1 if x1 - x0 > 10 else 2)), round((z1 - z0) * (1 if z1 - z0 > 10 else 2))
        for i in range(nx + 1):
            for j in range(nz + 1):
                x, z = x0 + (x1 - x0) * i / nx, z0 + (z1 - z0) * j / nz
                if not ok(x, z):
                    continue
                for dx, dz in dirs:
                    t = 0.0
                    while ok(x + dx * (t + step), z + dz * (t + step)):
                        t += step
                    best = max(best, t)
    return best
