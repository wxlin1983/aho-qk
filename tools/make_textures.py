#!/usr/bin/env python3
"""Generate the tileable worn-steel textures of the Blender-built maps into maps/textures/.

Style (owner's choice 2026-12-23): worn industrial steel with sparse rust.
Run: python3 tools/make_textures.py, then godot --headless --import. Needs numpy.

  plate  1 m floor plates    panel  2 m wall panels    grain  no seams (stairs, tower, pipes, rails)
  rock   asteroid crust and ore: strata and cracks, no rust
  cliff  the same for large rock faces       ripples  waves of the water shader (normal map only)
  beam   bare rolled steel of roof ribs, trusses and gantries: no seams, almost no rust

Large plates of painted steel (tools/map_import.gd, STEEL_MAPS); equal squares look like tiles:
  hull       no seams: the model's own pieces are the plates          bulkhead   4 x 8 m plates with welds and stiffeners
  deckplate  4 x 2 m floor plates, staggered, a rivet every meter     wallplate  2 x 4 m upright panels for rooms
  girder     polished structural steel: no seams, broad smooth and dull areas that break up reflections
  copper     pipes and busbars: brown tarnish, no red rust

Every set has three maps:
  <set>_a  color multiplier. Its linear mean is ALBEDO_MEAN, and tools/map_import.gd divides the
           material color by the same number, so the palette in the build scripts keeps its brightness.
  <set>_r  roughness multiplier.
  <set>_n  tangent-space normal map (OpenGL, +Y up).
One 1024 px texture covers 4 m (hull and bulkhead: 8 m), so seams land on whole meters in world space.
"""
import os
import struct
import zlib

import numpy as np

N = 1024
M = N // 4                      # Pixels per meter.
ALBEDO_MEAN = 0.6               # Linear; keep equal to ALBEDO_MEAN in tools/map_import.gd.
RUST = np.array([.62, .36, .22])
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "maps", "textures")
yy, xx = np.mgrid[0:N, 0:N]

# Godot fills in the remaining import settings; normal maps need their own compression.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/normal_map={normal}
mipmaps/generate=true
detect_3d/compress_to=0
"""


# ---------------------------------------------------------------- Output

def png(name, img):
    """Write a float image in 0..1 as an 8-bit gray or RGB PNG."""
    img = np.clip(img * 255 + 0.5, 0, 255).astype(np.uint8)
    color = 2 if img.ndim == 3 else 0
    raw = np.concatenate([np.zeros((N, 1), np.uint8), img.reshape(N, -1)], 1).tobytes()

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))
    path = os.path.join(OUT, name + ".png")
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, color, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w", encoding="utf-8", newline="\n") as f:
            f.write(IMPORT.format(normal=1 if name.endswith("_n") else 2))


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0) + 0.055) / 1.055) ** 2.4)


def level(albedo):
    """Scale an sRGB image until its linear mean is ALBEDO_MEAN."""
    lo, hi = 0.2, 3.0
    for _ in range(30):
        k = (lo + hi) / 2
        if to_linear(np.clip(albedo * k, 0, 1)).mean() < ALBEDO_MEAN:
            lo = k
        else:
            hi = k
    return np.clip(albedo * k, 0, 1)


def normals(h, strength=0.5):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.dstack([-gx, gy, np.ones_like(h)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * .5 + .5


# ---------------------------------------------------------------- Ingredients (all wrap at the edges)

def noise(rng, beta, sx=1.0, sy=1.0, lo=1):
    """1/f^beta noise with unit deviation; sx, sy < 1 give finer detail on that axis."""
    f = np.fft.fft2(rng.standard_normal((N, N)))
    fx = np.fft.fftfreq(N) * N * sx
    fy = (np.fft.fftfreq(N) * N * sy)[:, None]
    r = np.hypot(fx, fy)
    r[0, 0] = 1
    w = r ** -beta
    w[r < lo] = 0
    w[0, 0] = 0
    n = np.fft.ifft2(f * w).real
    return (n - n.mean()) / n.std()


def scratches(rng, count):
    m = np.zeros((N, N))
    for _ in range(count):
        x, y = rng.uniform(0, N, 2)
        a, bend, length = rng.uniform(0, np.pi), rng.normal(0, .0015), rng.uniform(30, 260)
        t = np.arange(0, length, 0.7)
        px = (x + t * np.cos(a + bend * t)).astype(int) % N
        py = (y + t * np.sin(a + bend * t)).astype(int) % N
        m[py, px] = np.maximum(m[py, px], rng.uniform(.3, 1) * np.sin(np.pi * t / length))
    return m


def make(name, cell, scratch_count, rust_runs):
    """cell: plate size in pixels, 0 for no seams. rust_runs: streaks below seams instead of spots."""
    rng = np.random.default_rng(7)
    big, mid, fine = noise(rng, 1.8), noise(rng, 1.1, lo=6), noise(rng, .3, lo=40)
    brush = noise(rng, .7, sx=.12, sy=3, lo=4)
    streak = noise(rng, 1.0, sx=.12, sy=3, lo=4)
    scratch = scratches(rng, scratch_count)
    stain = np.clip(big * .5 + mid * .35 - .25, 0, 1)
    tone = 1 + .035 * mid + .03 * fine + .02 * brush
    height = .12 * mid - .5 * scratch
    seam = wear = np.zeros((N, N))
    if cell:
        dx = np.abs((xx + cell / 2) % cell - cell / 2)
        dy = np.abs((yy + cell / 2) % cell - cell / 2)
        d = np.minimum(dx, dy)
        seam = np.clip(1 - (d - 2) / 1.5, 0, 1)
        wear = np.clip(np.exp(-((d - 7) / 3) ** 2) * (.35 + .5 * mid + .4 * big), 0, 1)
        k = N // cell
        tone = tone * (1 - .28 * np.exp(-d / 9)) * (1 + .09 * rng.uniform(-1, 1, (k, k)))[yy // cell, xx // cell]
        bolt = np.zeros((N, N))
        for bx in (22, cell - 22):
            for by in (22, cell - 22):
                bolt = np.maximum(bolt, np.clip(6 - np.hypot(xx % cell - bx, yy % cell - by), 0, 1.5) / 1.5)
        tone = tone + .08 * bolt
        height = height + 1.2 * bolt - 2.4 * seam - .5 * wear
    if rust_runs:
        rust = np.clip(streak - 1.0, 0, 1.6) * np.exp(-((yy % cell) / cell) * 2.2)
    else:
        rust = np.clip(mid - 1.4, 0, 1)
    rust = np.clip(rust * .5, 0, .6)
    gray = tone * (1 - .65 * seam) * (1 - .24 * stain) + .30 * wear + .16 * scratch
    albedo = gray[..., None] * (1 - rust[..., None]) + rust[..., None] * RUST * (.8 + .15 * fine[..., None])
    rough = .84 + .10 * stain - .28 * wear - .2 * scratch + .1 * seam + .1 * rust
    albedo = level(albedo)
    png(name + "_a", albedo)
    png(name + "_r", np.clip(rough, .3, 1))
    png(name + "_n", normals(height))
    print("%-6s linear mean %.3f, rust covers %.1f%%" % (name, to_linear(albedo).mean(), (rust > .05).mean() * 100))


def make_rock(name):
    """Fractured asteroid stone: layered strata, dark cracks along noise ridges, coarse grit."""
    rng = np.random.default_rng(11)
    big, mid, fine = noise(rng, 1.8), noise(rng, 1.2, lo=5), noise(rng, .5, lo=30)
    strata = noise(rng, 1.3, sx=3, sy=.6, lo=5)
    crack = np.clip(1 - np.abs(noise(rng, 1.7, lo=3)) / .035, 0, 1) * np.clip(.6 + .5 * big, 0, 1)
    height = 2.2 * mid + 1.6 * strata + .5 * fine - 2.5 * crack
    gray = (1 + .10 * mid + .08 * strata + .06 * fine + .06 * big) * (1 - .5 * crack)
    warm = np.array([.035, 0, -.04]) * big[..., None]
    albedo = level(gray[..., None] * (1 + warm))
    png(name + "_a", albedo)
    png(name + "_r", np.clip(.93 - .04 * mid, .7, 1))
    png(name + "_n", normals(height))
    print("%-6s linear mean %.3f" % (name, to_linear(albedo).mean()))


def make_cliff(name):
    """Large rock faces: broad slabs, long cracks and a few shallow craters. The fine texture of make_rock shrinks to a
    regular mesh on them. Normals carry the shape, so the flat faces of the low-poly model recede."""
    rng = np.random.default_rng(71)
    big, mid, fine = noise(rng, 2.1, lo=2), noise(rng, 1.7, lo=5), noise(rng, 1.0, lo=24)
    strata = noise(rng, 1.9, sx=2.2, sy=.7, lo=3)
    ridge = 1 - np.abs(noise(rng, 1.9, lo=3))
    crack = np.clip(1 - np.abs(noise(rng, 1.8, lo=3)) / .03, 0, 1)
    pits = np.zeros((N, N))
    for _ in range(26):
        x, y, r = rng.uniform(0, N), rng.uniform(0, N), rng.uniform(12, 60)
        d = np.hypot((xx - x + N / 2) % N - N / 2, (yy - y + N / 2) % N - N / 2) / r
        pits += r * .16 * (np.exp(-((d - 1) / .22) ** 2) * .5 - np.exp(-(d / .75) ** 4))
    height = 9 * big + 5 * mid + 4 * ridge + 3 * strata + 1.1 * fine + pits - 5 * crack
    gray = (1 + .10 * np.tanh(big) + .09 * mid + .06 * strata + .05 * fine + .012 * np.clip(pits, -6, 4)) * (1 - .45 * crack)
    warm = np.array([.03, 0, -.035]) * big[..., None]
    png(name + "_a", level(np.clip(gray, .2, None)[..., None] * (1 + warm)))
    png(name + "_r", np.clip(.94 - .03 * mid, .7, 1))
    png(name + "_n", normals(height, .35))
    print(name)


def make_ripples(name):
    """Normal map of small waves for maps/water.gdshader."""
    rng = np.random.default_rng(83)
    png(name + "_n", normals(9 * noise(rng, 2.0, lo=5, sx=.8, sy=1.3) + 1.2 * noise(rng, 1.5, lo=20), .5))
    print(name)


def make_beam(name):
    """Bare structural steel (owner's choice 2026-12-28): cool mill mottling, small bright flakes, scratches. The
    projection knows nothing about a beam's edges or direction, so nothing here may look aligned."""
    rng = np.random.default_rng(23)
    big, mid, fine = noise(rng, 1.8, lo=2), noise(rng, 1.25, lo=18), noise(rng, .4, lo=40)
    chips, scratch = noise(rng, 1.1, lo=28), scratches(rng, 220)
    flake = np.clip((chips + .35 * big - 2.6) * 4, 0, 1)
    rust = np.clip((chips + .6 * big - 3.2) * 1.3, 0, .75) * (1 - flake)
    gray = 1 + .03 * mid + .025 * big + .025 * fine + .28 * flake + .2 * scratch
    albedo = gray[..., None] * (1 + np.array([-.03, 0, .04]) * (.5 + .5 * np.tanh(mid))[..., None])
    albedo = level(albedo * (1 - rust[..., None]) + rust[..., None] * RUST * (1 + .12 * fine[..., None]))
    png(name + "_a", albedo)
    png(name + "_r", np.clip(.62 + .05 * mid - .16 * flake - .12 * scratch + .35 * rust, .3, 1))
    png(name + "_n", normals(.18 * mid + .08 * fine - .5 * flake - .5 * scratch + .5 * rust))
    print("%-6s linear mean %.3f, rust covers %.1f%%" % (name, to_linear(albedo).mean(), (rust > .05).mean() * 100))


def make_large(name, meters, plate=None, along="x", rivets=False, stiffeners=False):
    """Large plates of painted steel: an even coat with a soft sheen, thin at the plate edges, where bare steel shows.
    No clouds, stains or rain streaks: they look like concrete, and ceilings and hulls in space have no rain.
    plate: width and height in meters, None for no seams; every other row (along x) or column (along y) is shifted by
    half a plate."""
    rng = np.random.default_rng(53)
    m = N // meters
    big, mid, fine = noise(rng, 1.9, lo=2), noise(rng, 1.3, lo=10), noise(rng, .4, lo=60)
    chips, scratch = noise(rng, 1.0, lo=30), scratches(rng, 70)
    tone = 1 + .012 * np.tanh(big) + .008 * mid + .006 * fine
    height = .05 * mid + .03 * fine - .25 * scratch
    seam = near = weld = np.zeros((N, N))
    if plate:
        w, h = plate[0] * m, plate[1] * m
        if along == "x":
            row = yy // h
            px, py = (xx + (row % 2) * w // 2) % N, yy
        else:
            row = xx // w
            px, py = xx, (yy + (row % 2) * h // 2) % N
        u, v = px % w, py % h
        d = np.minimum(np.minimum(u, w - 1 - u), np.minimum(v, h - 1 - v))
        seam = np.clip(1 - d / 2.0, 0, 1)
        near = np.exp(-d / (.035 * m))
        each = rng.uniform(-1, 1, (N // h, N // w))
        tone = tone * (1 + .04 * each[py // h, px // w]) * (1 - .06 * np.exp(-d / (.10 * m)))
        weld = np.exp(-((d - .02 * m) / (.012 * m)) ** 2)
        height = height - 1.6 * seam + .5 * weld
        if rivets:
            ru, rv = (u + m // 2) % m - m // 2, np.minimum(v, h - 1 - v) - .13 * m
            on, r = (u > .3 * m) & (u < w - .3 * m), np.hypot(ru, rv)
            dot = np.clip(.036 * m - r, 0, 1.5) / 1.5 * on
            tone = tone * (1 - .20 * np.exp(-((r - .05 * m) / (.010 * m)) ** 2) * on) + .16 * dot
            height = height + 2.2 * dot
        if stiffeners:
            for at in (1 / 3, 2 / 3):
                s = (u - w * at) / (.055 * m)
                inside = np.clip(np.minimum(v, h - 1 - v) / (.1 * m) - 3, 0, 1)
                height = height + 5.0 * np.exp(-s ** 4) * inside
                tone = tone * (1 - .05 * np.exp(-((np.abs(s) - 1.3) / .35) ** 2) * inside)
    bare = np.clip((chips + .5 * big + 2.6 * near - 3.0) * 3, 0, 1) * (1 - seam)
    gray = tone * (1 - .5 * seam) + .30 * bare + .05 * scratch
    png(name + "_a", level(np.repeat(gray[..., None], 3, 2)))
    png(name + "_r", np.clip(.86 + .10 * np.tanh(.8 * big + .3 * mid) + .02 * fine - .35 * bare + .1 * seam, .3, 1))
    png(name + "_n", normals(height - .5 * bare))
    print("%-9s bare steel %.1f%%" % (name, (bare > .5).mean() * 100))


def make_copper(name):
    """Bare copper: darkens to brown with age and gets a trace of green, never red rust."""
    rng = np.random.default_rng(61)
    big, mid, fine = noise(rng, 1.8, lo=2), noise(rng, 1.3, lo=8), noise(rng, .5, lo=60)
    scratch = scratches(rng, 160)
    dull = np.clip(.45 + .30 * big + .15 * mid, 0, 1)[..., None]
    green = np.clip(.9 * mid + .6 * big - 2.3, 0, .35)[..., None]
    albedo = (1 + .02 * fine + .12 * scratch)[..., None] * (1 - dull * np.array([.22, .27, .28]))
    png(name + "_a", level(albedo * (1 - green) + green * np.array([.42, .80, .78])))
    png(name + "_r", np.clip(.62 + .35 * dull[..., 0] + .3 * green[..., 0] - .1 * scratch, .3, 1))
    png(name + "_n", normals(.05 * mid + .02 * fine - .2 * scratch))
    print(name)


def make_girder(name):
    """Structural steel that reads as metal: nearly even color, while the roughness varies in broad smears, so the
    reflected lamps break up along the part. No spots: light speckles look like concrete."""
    rng = np.random.default_rng(41)
    big, mid, fine = noise(rng, 1.9, lo=2), noise(rng, 1.4, lo=8), noise(rng, .5, lo=60)
    scratch = scratches(rng, 260)
    smear = .5 + .5 * np.tanh(.8 * big + .25 * mid)
    gray = 1 + .015 * np.tanh(big) + .008 * mid + .008 * fine + .08 * scratch
    albedo = level(gray[..., None] * (1 + np.array([-.012, 0, .018]) * np.tanh(mid)[..., None]))
    png(name + "_a", albedo)
    png(name + "_r", np.clip(.29 + .06 * smear + .015 * fine - .06 * scratch, .2, 1))
    png(name + "_n", normals(.04 * mid + .015 * fine - .2 * scratch))
    print("%-9s linear mean %.3f" % (name, to_linear(albedo).mean()))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    make("plate", M, 200, False)
    make("panel", 2 * M, 110, True)
    make("grain", 0, 130, False)
    make_rock("rock")
    make_cliff("cliff")
    make_ripples("ripples")
    make_beam("beam")
    make_large("hull", 8)
    make_large("bulkhead", 8, (4, 8), "y", stiffeners=True)
    make_large("deckplate", 4, (4, 2), "x", rivets=True)
    make_large("wallplate", 4, (2, 4), "y")
    make_girder("girder")
    make_copper("copper")
