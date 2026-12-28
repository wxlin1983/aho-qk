"""Build the weapons and export them for the game:
blender -b --factory-startup -P tools/blender/build_guns.py -- [mg rl ...] [--size 1024] [--draft]

Writes models/weapons/<id>.glb (Body, optional Spin, Muzzle) and baked textures in models/weapons/textures/.
+Y is the muzzle, +Z up, origin at the top of the grip, meters. The weapon color of weapons/weapon_defs.gd appears
only as small worn paint marks ("accent") and light sources ("glow"), so silhouettes must tell weapons apart.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hardsurface as hs  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "models", "weapons")

COLORS = {"gauntlet": (0.55, 0.7, 1.0), "mg": (1.0, 0.85, 0.3), "sg": (1.0, 0.6, 0.3), "gl": (0.4, 0.9, 0.4),
          "rl": (1.0, 0.45, 0.2), "lg": (0.6, 0.8, 1.0), "rg": (0.3, 1.0, 0.5), "pg": (0.4, 0.6, 1.0)}


def barrel_frame(x=0.0, z=0.0):
    """Loft frame along the bore: t = Y, ring x = X, ring y = up."""
    return Matrix(((1, 0, 0, x), (0, 0, 1, 0), (0, 1, 0, z), (0, 0, 0, 1)))


# ---------------------------------------------------------------- Shared parts

def grip(k, y=0.0, z=0.0):
    """Raked pistol grip with finger swells, trigger and guard."""
    pts = [(-0.03, 0.004), (0.016, 0.004), (0.012, -0.022), (0.006, -0.034), (0.006, -0.05), (-0.002, -0.062),
           (-0.004, -0.078), (-0.014, -0.103), (-0.052, -0.1), (-0.05, -0.086), (-0.04, -0.045), (-0.042, -0.012)]
    k.profile([(p[0] + y, p[1] + z) for p in pts], 0.031, "poly", bevel=0.006)
    for i in range(5):
        k.box((0.033, 0.026, 0.0022), (0, y - 0.022 - i * 0.0035, z - 0.03 - i * 0.012), "rubber", rot=(-12, 0, 0), bevel=0.0)
    guard = [(0.014, -0.004), (0.02, -0.034), (0.034, -0.042), (0.056, -0.038), (0.066, -0.02), (0.066, 0.0)]
    k.tube([(0, y + a, z + b) for a, b in guard], 0.0032, "gun", seg=6)
    k.tube([(0, y + a, z + b) for a, b in [(0.036, 0.0), (0.033, -0.012), (0.037, -0.025)]], 0.0032, "steel", seg=6)


def rail(k, y0, y1, z, width=0.021):
    """Picatinny rail with real slots."""
    k.box((width * 0.72, y1 - y0, 0.006), (0, (y0 + y1) / 2, z + 0.002), "gun", bevel=0.0)
    n = max(2, round((y1 - y0) / 0.01))
    for i in range(n):
        y = y0 + (i + 0.5) * (y1 - y0) / n
        k.box((width, 0.0054, 0.005), (0, y, z + 0.0068), "gun", bevel=0.0009)


def screws(k, points, r=0.0036, side=0):
    for x, y, z in points:
        k.cyl(r, 0.003, (x, y, z), "steel", axis="x", seg=6)


# ---------------------------------------------------------------- Weapons

def mg(k):
    """Assault rifle: vented handguard, curved magazine, reflex sight."""
    b = 0.045                                    # Bore height.
    k.profile([(-0.088, 0.004), (-0.03, -0.004), (0.06, -0.006), (0.068, -0.016), (0.128, -0.016), (0.134, -0.002), (0.172, 0.004), (0.172, 0.034), (-0.088, 0.034)], 0.044, "poly", bevel=0.004)
    k.profile([(-0.09, 0.03), (0.182, 0.03), (0.182, 0.066), (0.168, 0.079), (-0.062, 0.079), (-0.09, 0.062)], 0.05, "gun", bevel=0.005)
    k.profile([(-0.02, 0.036), (0.07, 0.036), (0.07, 0.058), (-0.02, 0.058)], 0.054, "gun", bevel=0.0035)
    k.box((0.004, 0.062, 0.016), (0.0268, 0.03, 0.05), "bore", bevel=0.001)
    k.box((0.004, 0.034, 0.012), (0.0276, 0.02, 0.05), "steel", bevel=0.001)
    k.box((0.02, 0.012, 0.009), (-0.032, -0.05, 0.066), "steel", bevel=0.002)
    screws(k, [(sx * 0.0225, y, z) for sx in (-1, 1) for y, z in ((-0.07, 0.018), (0.052, 0.012), (0.15, 0.018))])
    k.cyl(0.0065, 0.004, (-0.0235, -0.012, 0.02), "steel", axis="x", seg=12)
    k.box((0.004, 0.02, 0.005), (-0.0255, -0.004, 0.02), "steel", rot=(18, 0, 0), bevel=0.001)
    # Handguard with vents, barrel, gas block, flash hider.
    f = barrel_frame(0, b)
    k.loft([(0.17, 0.0265, 0.031), (0.182, 0.0285, 0.033), (0.345, 0.026, 0.03), (0.356, 0.022, 0.026)], "poly", p=4.5, seg=24, frame=f)
    for sx in (-1, 1):
        for i in range(5):
            k.box((0.006, 0.02, 0.0085), (sx * 0.0265, 0.205 + i * 0.029, b + 0.007), "bore", rot=(0, 0, 0), bevel=0.0015)
            k.box((0.006, 0.02, 0.0085), (sx * 0.0265, 0.205 + i * 0.029, b - 0.011), "bore", rot=(0, 0, 0), bevel=0.0015)
    k.lathe([(0.35, 0.0115), (0.372, 0.0115), (0.376, 0.0095), (0.445, 0.0088)], (0, 0, b), "steel", seg=16)
    k.box((0.02, 0.022, 0.034), (0, 0.372, b + 0.008), "gun", bevel=0.003)
    k.lathe([(0.432, 0.0125), (0.438, 0.0145), (0.47, 0.0145), (0.475, 0.0125), (0.475, 0.0075), (0.44, 0.0075), (0.432, 0.0125)], (0, 0, b), "gun", seg=16)
    for a in range(0, 360, 60):
        r = math.radians(a)
        k.box((0.0035, 0.022, 0.004), (0.0138 * math.sin(r), 0.455, b + 0.0138 * math.cos(r)), "bore", rot=(0, a, 0), bevel=0.0)
    rail(k, -0.055, 0.17, 0.079)
    rail(k, 0.185, 0.34, 0.075)
    # Curved magazine.
    side = [(0.072, -0.012), (0.124, -0.012), (0.128, -0.045), (0.138, -0.08), (0.152, -0.112), (0.102, -0.124), (0.086, -0.088), (0.076, -0.05)]
    k.profile(side, 0.026, "gun", bevel=0.003)
    for i in range(3):
        k.box((0.028, 0.036, 0.003), (0, 0.105 + i * 0.006, -0.045 - i * 0.022), "gun", rot=(12 + i * 4, 0, 0), bevel=0.0008)
    k.box((0.031, 0.057, 0.011), (0, 0.1285, -0.119), "accent", rot=(13.5, 0, 0), bevel=0.002)
    # Stock.
    k.cyl(0.0125, 0.05, (0, -0.105, 0.05), "gun", seg=14)
    k.profile([(-0.096, 0.066), (-0.15, 0.071), (-0.164, 0.066), (-0.164, -0.024), (-0.152, -0.03), (-0.128, -0.006), (-0.112, 0.022), (-0.096, 0.03)], 0.032, "poly", bevel=0.006)
    k.box((0.034, 0.01, 0.094), (0, -0.168, 0.02), "rubber", bevel=0.004)
    k.box((0.034, 0.02, 0.02), (0, -0.138, 0.036), "bore", bevel=0.003)
    # Reflex sight and folding rear sight.
    k.box((0.024, 0.05, 0.012), (0, 0.045, 0.093), "gun", bevel=0.002)
    k.profile([(0.024, 0.098), (0.07, 0.098), (0.066, 0.13), (0.058, 0.135), (0.052, 0.135), (0.044, 0.108), (0.024, 0.104)], 0.004, "gun", x=-0.014, bevel=0.0)
    k.profile([(0.024, 0.098), (0.07, 0.098), (0.066, 0.13), (0.058, 0.135), (0.052, 0.135), (0.044, 0.108), (0.024, 0.104)], 0.004, "gun", x=0.014, bevel=0.0)
    k.box((0.032, 0.012, 0.004), (0, 0.0565, 0.1345), "gun", bevel=0.001)
    k.box((0.025, 0.002, 0.028), (0, 0.058, 0.118), "visor", rot=(8, 0, 0), bevel=0.0)
    k.box((0.004, 0.0012, 0.004), (0, 0.0565, 0.118), "glow", bevel=0.0)
    k.box((0.016, 0.006, 0.018), (0, -0.045, 0.097), "gun", bevel=0.0015)
    k.box((0.012, 0.007, 0.024), (0, 0.33, 0.093), "gun", bevel=0.0015)
    # Angled foregrip, ammunition counter, unit marks.
    k.profile([(0.215, 0.014), (0.275, 0.014), (0.262, -0.008), (0.238, -0.045), (0.218, -0.043), (0.214, -0.02)], 0.024, "poly", bevel=0.005)
    k.box((0.004, 0.03, 0.013), (-0.0272, 0.095, 0.05), "bore", bevel=0.001)
    for i in range(4):
        k.box((0.002, 0.0045, 0.007), (-0.0298, 0.0845 + i * 0.007, 0.05), "glow", bevel=0.0)
    k.loft([(0.348, 0.0268, 0.0308), (0.354, 0.0262, 0.0302)], "accent", p=4.5, seg=24, frame=f)
    k.box((0.0515, 0.012, 0.018), (0, 0.158, 0.05), "accent", bevel=0.0)
    grip(k)
    return (0, 0.475, b)


def rl(k):
    """Shoulder launcher: stepped tube, side cassette of rockets, optical sight unit."""
    b = 0.075
    # Launch tube as one turned part with collars and a rubber muzzle bumper.
    k.lathe([(-0.2, 0.05), (-0.196, 0.055), (-0.17, 0.055), (-0.166, 0.05), (-0.06, 0.05), (-0.056, 0.0545), (0.1, 0.0545), (0.104, 0.05), (0.33, 0.05),
             (0.334, 0.056), (0.40, 0.056), (0.404, 0.052), (0.44, 0.052), (0.44, 0.0425), (-0.2, 0.0425), (-0.2, 0.05)], (0, 0, b), "armor", seg=32)
    k.lathe([(0.436, 0.053), (0.442, 0.062), (0.482, 0.064), (0.49, 0.058), (0.49, 0.045), (0.436, 0.045), (0.436, 0.053)], (0, 0, b), "rubber", seg=32)
    k.lathe([(-0.2, 0.052), (-0.205, 0.044), (-0.214, 0.041), (-0.232, 0.049), (-0.236, 0.049), (-0.236, 0.043), (-0.216, 0.033), (-0.2, 0.033), (-0.2, 0.052)], (0, 0, b), "steel", seg=32)
    k.cyl(0.043, 0.004, (0, -0.17, b), "bore", seg=24)
    # Loaded rocket: steel body, painted warhead, steel fuze.
    k.lathe([(0.30, 0.036), (0.40, 0.036), (0.402, 0.039), (0.412, 0.039), (0.415, 0.036), (0.44, 0.031), (0.458, 0.021), (0.466, 0.012)], (0, 0, b), "accent", seg=24)
    k.lathe([(0.462, 0.0125), (0.47, 0.0115), (0.474, 0.006)], (0, 0, b), "steel", seg=12)
    # Perforated heat shield on top.
    f = barrel_frame(0, b)
    k.loft([(0.12, 0.059, 0.059), (0.31, 0.059, 0.059)], "gun", arc=(-52, 52), thick=0.004, seg=40, frame=f)
    for i in range(6):
        for a in (-32, 0, 32):
            r = math.radians(a)
            k.box((0.014, 0.018, 0.003), (0.0588 * math.sin(r), 0.14 + i * 0.03, b + 0.0588 * math.cos(r)), "bore", rot=(0, a, 0), bevel=0.0)
    # Straps and stencilled band.
    for y in (-0.13, 0.355):
        k.lathe([(y, 0.0515), (y, 0.0585), (y + 0.024, 0.0585), (y + 0.024, 0.0515), (y, 0.0515)], (0, 0, b), "gun", seg=32)
        k.box((0.02, 0.02, 0.014), (0, y + 0.012, b - 0.058), "gun", bevel=0.003)
        k.cyl(0.005, 0.03, (0, y + 0.012, b - 0.062), "steel", axis="x", seg=8)
    k.lathe([(0.066, 0.0535), (0.066, 0.0552), (0.092, 0.0552), (0.092, 0.0535), (0.066, 0.0535)], (0, 0, b), "accent", seg=32)
    # Fire-control housing under the tube.
    k.profile([(-0.07, 0.0), (0.02, -0.004), (0.12, -0.002), (0.16, 0.012), (0.16, 0.036), (-0.07, 0.036)], 0.05, "gun", bevel=0.005)
    k.box((0.054, 0.05, 0.02), (0, 0.105, 0.014), "poly", bevel=0.003)
    screws(k, [(sx * 0.0255, y, 0.02) for sx in (-1, 1) for y in (-0.055, 0.045, 0.145)])
    for i in range(3):
        k.box((0.002, 0.007, 0.007), (-0.0278, 0.092 + i * 0.013, 0.014), "glow", bevel=0.0)
    # Side cassette with two more rounds.
    k.profile([(0.13, 0.05), (0.30, 0.05), (0.312, 0.062), (0.312, 0.106), (0.30, 0.116), (0.13, 0.116), (0.12, 0.106), (0.12, 0.062)], 0.05, "armor", x=0.078, bevel=0.005)
    for z in (0.066, 0.1):
        k.lathe([(0.3, 0.014), (0.316, 0.014), (0.33, 0.009), (0.336, 0.004)], (0.083, 0, z), "accent", seg=14)
    k.box((0.003, 0.09, 0.012), (0.1045, 0.21, 0.098), "bore", bevel=0.0)
    k.box((0.004, 0.03, 0.018), (0.105, 0.155, 0.068), "steel", bevel=0.001)
    # Sight unit on the left, carry handle, shoulder pad.
    k.box((0.03, 0.05, 0.02), (-0.052, 0.07, b + 0.042), "gun", rot=(0, -40, 0), bevel=0.003)
    k.box((0.042, 0.11, 0.05), (-0.068, 0.075, b + 0.078), "poly", bevel=0.007)
    k.cyl(0.0195, 0.03, (-0.068, 0.138, b + 0.08), "gun", seg=18, bevel=0.002)
    k.cyl(0.0155, 0.004, (-0.068, 0.1535, b + 0.08), "visor", seg=18)
    k.cyl(0.017, 0.03, (-0.068, 0.012, b + 0.08), "rubber", r2=0.014, seg=16)
    k.box((0.02, 0.003, 0.012), (-0.068, 0.0185, b + 0.058), "glow", bevel=0.0)
    k.box((0.044, 0.03, 0.006), (-0.068, 0.08, b + 0.105), "accent", bevel=0.001)
    k.tube([(0, -0.045, b + 0.05), (0, -0.04, b + 0.085), (0, -0.02, b + 0.092), (0, 0.07, b + 0.092), (0, 0.09, b + 0.085), (0, 0.095, b + 0.05)], 0.0075, "gun", seg=10)
    k.cyl(0.0105, 0.075, (0, 0.025, b + 0.092), "rubber", seg=12)
    k.profile([(-0.15, 0.028), (-0.07, 0.028), (-0.075, 0.008), (-0.1, -0.002), (-0.135, 0.0), (-0.15, 0.012)], 0.06, "rubber", bevel=0.008)
    # Foregrip.
    k.profile([(0.196, 0.032), (0.24, 0.032), (0.238, 0.0), (0.228, -0.06), (0.222, -0.075), (0.192, -0.073), (0.19, -0.04), (0.194, -0.01)], 0.032, "poly", bevel=0.007)
    k.box((0.04, 0.06, 0.018), (0, 0.216, 0.028), "gun", bevel=0.003)
    grip(k)
    return (0, 0.49, b)


def gauntlet(k):
    """Powered fist: armored sleeve, exposed drive, spinning cutter."""
    f = barrel_frame()
    k.loft([(-0.17, 0.05, 0.047), (-0.15, 0.056, 0.052), (0.02, 0.05, 0.047), (0.05, 0.046, 0.043)], "poly", p=3, seg=20, frame=f)
    k.loft([(-0.165, 0.064, 0.06), (-0.13, 0.067, 0.063), (0.0, 0.061, 0.058), (0.035, 0.055, 0.052)], "armor", arc=(-118, 118), thick=0.009, p=3, seg=30, frame=f)
    k.loft([(-0.14, 0.072, 0.068), (-0.05, 0.069, 0.066)], "accent", arc=(-52, 52), thick=0.009, p=3, seg=40, frame=f)
    k.loft([(0.02, 0.056, 0.052), (0.06, 0.062, 0.056), (0.115, 0.06, 0.052), (0.128, 0.05, 0.044)], "gun", p=3.4, seg=22, frame=f)
    for i in range(4):
        k.box((0.024, 0.032, 0.02), (-0.039 + i * 0.026, 0.112, 0.036), "armor", rot=(-24, 0, 0), bevel=0.004)
        k.cyl(0.0035, 0.004, (-0.039 + i * 0.026, 0.1, 0.0495), "steel", axis="z", seg=6)
    for sx in (-1, 1):
        k.tube([(sx * 0.066, -0.12, 0.012), (sx * 0.074, -0.04, 0.014), (sx * 0.068, 0.04, 0.01), (sx * 0.05, 0.1, 0.0)], 0.0065, "rubber", seg=8)
        k.cyl(0.0085, 0.1, (sx * 0.064, -0.07, -0.022), "steel", seg=12)
        k.cyl(0.0055, 0.09, (sx * 0.064, 0.02, -0.022), "steel", seg=10)
        for i in range(3):
            k.box((0.004, 0.018, 0.005), (sx * 0.0665, -0.105 + i * 0.026, 0.033), "glow", rot=(0, sx * 38, 0), bevel=0.0)
    k.box((0.05, 0.075, 0.018), (0, -0.09, 0.071), "gun", bevel=0.004)
    for i in range(4):
        k.box((0.04, 0.006, 0.004), (0, -0.115 + i * 0.016, 0.0805), "bore", bevel=0.0)
    k.lathe([(0.115, 0.04), (0.125, 0.046), (0.14, 0.046), (0.146, 0.04), (0.165, 0.034), (0.175, 0.02)], (0, 0, 0), "steel", seg=24)
    k.lathe([(0.128, 0.0445), (0.128, 0.0475), (0.137, 0.0475), (0.137, 0.0445), (0.128, 0.0445)], (0, 0, 0), "glow", seg=24)
    k.bone, k.spin = "Spin", (0, 0.19, 0)
    k.lathe([(0.172, 0.013), (0.178, 0.019), (0.196, 0.019), (0.206, 0.012), (0.212, 0.004)], (0, 0, 0), "steel", seg=16)
    for i in range(3):
        a = math.radians(i * 120)
        blade = [(0.012, -0.012), (0.03, -0.016), (0.052, -0.008), (0.066, 0.012), (0.056, 0.01), (0.047, 0.016), (0.038, 0.011), (0.026, 0.017), (0.012, 0.012)]
        pts = [(r * math.sin(a) + t * math.cos(a), r * math.cos(a) - t * math.sin(a)) for r, t in blade]
        n = len(pts)
        verts = [(x, 0.186, z) for x, z in pts] + [(x, 0.192, z) for x, z in pts]
        k.add(verts, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(j, (j + 1) % n, n + (j + 1) % n, n + j) for j in range(n)], "steel")
    k.bone = "Body"
    return (0, 0.21, 0)


def sg(k):
    """Pump shotgun: ported heat shield, tube magazine, ribbed pump, shell carrier."""
    b = 0.052
    k.profile([(-0.095, 0.008), (-0.03, -0.002), (0.09, -0.004), (0.11, 0.008), (0.11, 0.066), (0.095, 0.078), (-0.06, 0.078), (-0.095, 0.056)], 0.048, "gun", bevel=0.006)
    k.box((0.004, 0.066, 0.02), (0.0247, 0.035, 0.05), "bore", bevel=0.001)
    k.box((0.005, 0.03, 0.014), (0.0255, 0.018, 0.05), "steel", bevel=0.001)
    screws(k, [(sx * 0.0245, y, 0.016) for sx in (-1, 1) for y in (-0.06, 0.03, 0.09)])
    f = barrel_frame(0, b)
    k.lathe([(0.105, 0.0165), (0.41, 0.015), (0.43, 0.015), (0.43, 0.0115), (0.12, 0.0115), (0.105, 0.0165)], (0, 0, b), "steel", seg=18)
    k.loft([(0.112, 0.025, 0.025), (0.345, 0.024, 0.024)], "gun", arc=(-125, 125), thick=0.0035, seg=26, frame=f)
    for i in range(7):
        for a in (-68, -25, 25, 68):
            r = math.radians(a)
            k.box((0.0095, 0.016, 0.0024), (0.0247 * math.sin(r), 0.135 + i * 0.031, b + 0.0247 * math.cos(r)), "bore", rot=(0, a, 0), bevel=0.0)
    k.lathe([(0.105, 0.0145), (0.385, 0.0145), (0.39, 0.0165), (0.408, 0.0165), (0.412, 0.012)], (0, 0, 0.018), "gun", seg=16)
    k.box((0.012, 0.02, 0.05), (0, 0.4, 0.036), "gun", bevel=0.002)
    k.box((0.006, 0.016, 0.014), (0, 0.415, b + 0.021), "accent", bevel=0.001)
    # Pump.
    fp = barrel_frame(0, 0.014)
    k.loft([(0.175, 0.022, 0.02), (0.185, 0.027, 0.026), (0.295, 0.027, 0.026), (0.31, 0.022, 0.02)], "poly", p=3.6, seg=22, frame=fp)
    for i in range(7):
        k.loft([(0.19 + i * 0.0155, 0.0285, 0.0275), (0.197 + i * 0.0155, 0.0285, 0.0275)], "rubber", p=3.6, seg=22, frame=fp)
    k.loft([(0.298, 0.0275, 0.0265), (0.303, 0.0265, 0.0255)], "accent", p=3.6, seg=22, frame=fp)
    # Shell carrier on the left.
    k.box((0.007, 0.115, 0.04), (-0.0275, 0.02, 0.046), "poly", bevel=0.002)
    for i in range(5):
        y = -0.026 + i * 0.023
        k.cyl(0.0088, 0.036, (-0.037, y, 0.054), "accent", axis="z", seg=12, bevel=0.0012)
        k.cyl(0.0092, 0.011, (-0.037, y, 0.032), "brass", axis="z", seg=12)
    # Stock and ghost-ring sight.
    k.profile([(-0.09, 0.062), (-0.125, 0.06), (-0.195, 0.048), (-0.2, 0.042), (-0.2, -0.04), (-0.19, -0.046), (-0.13, 0.0), (-0.09, 0.012)], 0.036, "poly", bevel=0.009)
    k.box((0.037, 0.012, 0.094), (0, -0.204, 0.001), "rubber", bevel=0.005)
    rail(k, -0.05, 0.075, 0.078, 0.019)
    k.lathe([(0.0, 0.0105), (0.0, 0.0135), (0.008, 0.0135), (0.008, 0.0105), (0.0, 0.0105)], (0, -0.04, 0.102), "gun", seg=16)
    for i in range(2):
        k.box((0.002, 0.006, 0.006), (-0.0252, 0.093, 0.028 + i * 0.012), "glow", bevel=0.0)
    grip(k)
    return (0, 0.43, b)


def gl(k):
    """Six-shot revolving grenade launcher."""
    b, c = 0.065, 0.03                             # Bore and cylinder axis heights.
    k.lathe([(0.035, 0.05), (0.042, 0.058), (0.158, 0.058), (0.165, 0.05)], (0, 0, c), "gun", seg=30)
    for i in range(6):
        a = math.radians(30 + i * 60)
        x, z = 0.0365 * math.cos(a), c + 0.0365 * math.sin(a)
        k.cyl(0.0165, 0.006, (x, 0.1655, z), "bore", seg=14)
        k.lathe([(0.15, 0.0145), (0.169, 0.0145), (0.177, 0.009), (0.179, 0.003)], (x, 0, z), "accent", seg=12)
        k.cyl(0.0155, 0.004, (x, 0.0345, z), "brass", seg=12)
        a += math.radians(30)
        k.box((0.008, 0.085, 0.017), (0.057 * math.cos(a), 0.1, c + 0.057 * math.sin(a)), "bore", rot=(0, 90 - math.degrees(a) - 90, 0), bevel=0.002)
    # Frame: top strap, rear block and front plate around the drum.
    k.profile([(-0.06, 0.0), (0.034, -0.006), (0.034, 0.098), (-0.03, 0.098), (-0.06, 0.07)], 0.05, "armor", bevel=0.006)
    k.profile([(-0.02, 0.09), (0.21, 0.09), (0.21, 0.102), (0.19, 0.108), (-0.01, 0.108)], 0.032, "armor", bevel=0.003)
    k.profile([(0.18, 0.0), (0.2, -0.018), (0.212, -0.018), (0.212, 0.1), (0.18, 0.1)], 0.05, "armor", bevel=0.004)
    k.profile([(0.02, -0.036), (0.2, -0.036), (0.2, -0.024), (0.02, -0.022)], 0.022, "gun", bevel=0.002)
    # Short fat barrel.
    k.lathe([(0.2, 0.027), (0.215, 0.03), (0.23, 0.027), (0.315, 0.027), (0.32, 0.032), (0.35, 0.032), (0.355, 0.029), (0.355, 0.0215), (0.2, 0.0215), (0.2, 0.027)], (0, 0, b), "gun", seg=24)
    k.lathe([(0.288, 0.0265), (0.288, 0.0282), (0.306, 0.0282), (0.306, 0.0265), (0.288, 0.0265)], (0, 0, b), "accent", seg=24)
    # Foregrip, leaf sight, folding stock.
    k.profile([(0.205, 0.03), (0.275, 0.03), (0.272, 0.012), (0.258, -0.05), (0.226, -0.05), (0.222, -0.012), (0.206, 0.006)], 0.03, "poly", bevel=0.006)
    rail(k, 0.0, 0.18, 0.108, 0.019)
    k.box((0.026, 0.006, 0.04), (0, 0.075, 0.134), "gun", rot=(12, 0, 0), bevel=0.001)
    k.box((0.016, 0.007, 0.024), (0, 0.075, 0.137), "bore", rot=(12, 0, 0), bevel=0.0)
    k.box((0.003, 0.008, 0.003), (0, 0.0745, 0.137), "glow", rot=(12, 0, 0), bevel=0.0)
    for sx in (-1, 1):
        k.tube([(sx * 0.018, -0.055, 0.062), (sx * 0.018, -0.17, 0.056)], 0.0055, "steel", seg=8)
    k.profile([(-0.165, 0.074), (-0.182, 0.074), (-0.186, -0.03), (-0.172, -0.036), (-0.162, 0.03)], 0.05, "poly", bevel=0.007)
    screws(k, [(sx * 0.0255, y, z) for sx in (-1, 1) for y, z in ((-0.045, 0.02), (0.018, 0.012), (0.018, 0.084), (0.197, 0.012), (0.197, 0.084))])
    for i in range(3):
        k.box((0.002, 0.007, 0.007), (-0.0258, -0.03 + i * 0.013, 0.05), "glow", bevel=0.0)
    grip(k)
    return (0, 0.355, b)


def lg(k):
    """Lightning gun: ceramic insulator stack, three electrodes, cabled battery."""
    b = 0.045
    k.profile([(-0.075, 0.0), (0.05, -0.006), (0.12, 0.0), (0.13, 0.014), (0.13, 0.076), (0.115, 0.088), (-0.045, 0.088), (-0.075, 0.066)], 0.06, "armor", bevel=0.008)
    k.box((0.064, 0.07, 0.034), (0, 0.055, 0.046), "gun", bevel=0.004)
    for sx in (-1, 1):
        for i in range(4):
            k.box((0.003, 0.009, 0.022), (sx * 0.0325, 0.031 + i * 0.016, 0.046), "bore", bevel=0.0)
    # Insulator stack with glowing windings between the discs.
    k.lathe([(0.12, 0.031), (0.13, 0.036), (0.142, 0.036), (0.146, 0.022), (0.285, 0.02), (0.288, 0.03), (0.302, 0.03), (0.31, 0.018), (0.316, 0.01)], (0, 0, b), "gun", seg=24)
    for i in range(5):
        y = 0.156 + i * 0.027
        k.lathe([(y - 0.006, 0.021), (y - 0.003, 0.036), (y + 0.003, 0.036), (y + 0.006, 0.021), (y - 0.006, 0.021)], (0, 0, b), "ceramic", seg=24)
        if i < 4:
            k.lathe([(y + 0.009, 0.0215), (y + 0.009, 0.0255), (y + 0.018, 0.0255), (y + 0.018, 0.0215), (y + 0.009, 0.0215)], (0, 0, b), "glow", seg=20)
    for i in range(3):
        a = math.radians(90 + i * 120)
        cx, cz = math.cos(a), math.sin(a)
        k.tube([(cx * 0.027, 0.292, b + cz * 0.027), (cx * 0.04, 0.312, b + cz * 0.04), (cx * 0.034, 0.335, b + cz * 0.034), (cx * 0.017, 0.352, b + cz * 0.017)], 0.006, "steel", seg=8, r_end=0.0028)
        k.cyl(0.0085, 0.012, (cx * 0.028, 0.296, b + cz * 0.028), "brass", seg=10)
    k.lathe([(0.312, 0.004), (0.32, 0.0095), (0.33, 0.0095), (0.338, 0.003)], (0, 0, b), "glow", seg=12)
    # Battery, cables, top handle.
    k.box((0.046, 0.115, 0.04), (0, 0.125, -0.028), "poly", bevel=0.007)
    k.box((0.05, 0.022, 0.044), (0, 0.09, -0.028), "accent", bevel=0.004)
    k.box((0.003, 0.05, 0.009), (-0.0238, 0.142, -0.024), "bore", bevel=0.0)
    for i in range(4):
        k.box((0.002, 0.008, 0.006), (-0.0254, 0.1235 + i * 0.012, -0.024), "glow", bevel=0.0)
    for sx in (-1, 1):
        k.tube([(sx * 0.014, 0.182, -0.026), (sx * 0.02, 0.215, -0.03), (sx * 0.026, 0.25, -0.008), (sx * 0.022, 0.268, 0.02)], 0.0055, "rubber", seg=8)
    k.tube([(0, -0.03, 0.084), (0, -0.022, 0.112), (0, 0.0, 0.12), (0, 0.075, 0.12), (0, 0.095, 0.112), (0, 0.102, 0.084)], 0.0065, "gun", seg=10)
    k.profile([(-0.07, 0.07), (-0.125, 0.066), (-0.135, 0.058), (-0.135, -0.012), (-0.122, -0.02), (-0.095, 0.004), (-0.07, 0.012)], 0.042, "poly", bevel=0.009)
    k.box((0.043, 0.01, 0.07), (0, -0.139, 0.022), "rubber", bevel=0.004)
    screws(k, [(sx * 0.0305, y, z) for sx in (-1, 1) for y, z in ((-0.05, 0.02), (-0.04, 0.07), (0.112, 0.018), (0.112, 0.074))])
    grip(k)
    return (0, 0.345, b)


def rg(k):
    """Railgun: two exposed rails clamped by coils, capacitor body, long scope."""
    b = 0.062
    k.profile([(-0.12, 0.012), (-0.04, -0.002), (0.1, -0.006), (0.16, 0.01), (0.16, 0.078), (0.145, 0.088), (-0.08, 0.088), (-0.12, 0.07)], 0.05, "armor", bevel=0.007)
    k.profile([(0.0, 0.02), (0.13, 0.02), (0.13, 0.066), (0.0, 0.066)], 0.054, "gun", bevel=0.004)
    for sx in (-1, 1):
        for i in range(4):
            k.cyl(0.0125, 0.007, (sx * 0.0275, 0.021 + i * 0.029, 0.043), "steel", axis="x", seg=16)
            k.cyl(0.006, 0.0085, (sx * 0.0277, 0.021 + i * 0.029, 0.043), "glow", axis="x", seg=10)
        # Rails.
        k.profile([(0.15, 0.047), (0.49, 0.047), (0.51, 0.054), (0.51, 0.07), (0.49, 0.077), (0.15, 0.077)], 0.013, "steel", x=sx * 0.0185, bevel=0.002)
    k.box((0.007, 0.33, 0.007), (0, 0.325, b), "glow", bevel=0.0)
    k.profile([(0.15, 0.02), (0.44, 0.03), (0.44, 0.044), (0.15, 0.044)], 0.026, "gun", bevel=0.003)
    for i in range(5):
        y = 0.185 + i * 0.064
        k.box((0.062, 0.022, 0.05), (0, y, b), "gun", bevel=0.004)
        k.box((0.064, 0.006, 0.052), (0, y, b), "accent" if i in (0, 4) else "ceramic", bevel=0.002)
        screws(k, [(sx * 0.0315, y + 0.007, b + 0.014) for sx in (-1, 1)], r=0.0025)
    k.box((0.05, 0.014, 0.038), (0, 0.488, b), "gun", bevel=0.003)
    # Scope.
    rail(k, -0.06, 0.13, 0.088)
    for y in (0.0, 0.075):
        k.box((0.018, 0.014, 0.018), (0, y, 0.104), "gun", bevel=0.002)
    k.lathe([(-0.06, 0.0135), (-0.055, 0.0165), (-0.035, 0.0165), (-0.03, 0.0125), (0.02, 0.0125), (0.024, 0.0155), (0.05, 0.0155), (0.054, 0.0125), (0.085, 0.0125), (0.1, 0.0195), (0.14, 0.0205), (0.142, 0.018)], (0, 0, 0.122), "gun", seg=20)
    k.cyl(0.017, 0.003, (0, 0.142, 0.122), "visor", seg=20)
    k.cyl(0.0065, 0.014, (0.016, 0.037, 0.122), "steel", axis="x", seg=12)
    k.cyl(0.0065, 0.014, (0, 0.037, 0.139), "steel", axis="z", seg=12)
    # Stock with cheek rest, side cable, unit mark.
    k.profile([(-0.112, 0.078), (-0.195, 0.082), (-0.205, 0.074), (-0.205, -0.03), (-0.192, -0.036), (-0.15, 0.006), (-0.112, 0.02)], 0.038, "poly", bevel=0.008)
    k.box((0.03, 0.06, 0.012), (0, -0.155, 0.088), "rubber", bevel=0.004)
    k.box((0.039, 0.012, 0.11), (0, -0.209, 0.022), "rubber", bevel=0.005)
    k.tube([(-0.026, -0.08, 0.03), (-0.036, -0.03, 0.012), (-0.034, 0.06, 0.008), (-0.026, 0.16, 0.026)], 0.0048, "rubber", seg=8)
    k.box((0.0515, 0.03, 0.01), (0, -0.075, 0.062), "accent", bevel=0.0)
    grip(k)
    return (0, 0.51, b)


def pg(k):
    """Plasma gun: caged fuel cell on top, finned emitter, vented shroud."""
    b = 0.045
    k.profile([(-0.075, 0.004), (0.03, -0.008), (0.11, -0.004), (0.132, 0.012), (0.132, 0.07), (0.11, 0.084), (-0.04, 0.084), (-0.075, 0.062)], 0.064, "armor", bevel=0.012)
    k.profile([(0.0, 0.014), (0.11, 0.014), (0.116, 0.024), (0.116, 0.056), (0.106, 0.064), (0.01, 0.064)], 0.069, "gun", bevel=0.005)
    for sx in (-1, 1):
        for i in range(5):
            k.box((0.004, 0.007, 0.03), (sx * 0.0345, 0.026 + i * 0.0165, 0.039), "bore", rot=(18, 0, 0), bevel=0.0)
    # Emitter: cooling fins, glowing throat, focusing ring.
    k.lathe([(0.125, 0.034), (0.135, 0.038), (0.15, 0.038), (0.155, 0.026), (0.195, 0.024), (0.2, 0.031), (0.222, 0.029), (0.225, 0.025), (0.225, 0.018), (0.205, 0.018), (0.125, 0.018), (0.125, 0.034)], (0, 0, b), "steel", seg=24)
    for i in range(3):
        y = 0.162 + i * 0.012
        k.lathe([(y, 0.0245), (y, 0.0345), (y + 0.005, 0.0345), (y + 0.005, 0.0245), (y, 0.0245)], (0, 0, b), "gun", seg=24)
    k.lathe([(0.2, 0.004), (0.205, 0.0165), (0.215, 0.0165), (0.218, 0.004)], (0, 0, b), "glow", seg=18)
    for i in range(4):
        a = math.radians(45 + i * 90)
        k.tube([(0.034 * math.cos(a), 0.145, b + 0.034 * math.sin(a)), (0.036 * math.cos(a), 0.19, b + 0.036 * math.sin(a)), (0.028 * math.cos(a), 0.23, b + 0.028 * math.sin(a))], 0.0042, "gun", seg=8)
    # Caged fuel cell.
    z = 0.11
    k.cyl(0.0205, 0.085, (0, 0.02, z), "glow", seg=18)
    for y in (-0.03, 0.02, 0.07):
        k.lathe([(y - 0.006, 0.0195), (y - 0.006, 0.0255), (y + 0.006, 0.0255), (y + 0.006, 0.0195), (y - 0.006, 0.0195)], (0, 0, z), "gun", seg=20)
    k.lathe([(-0.052, 0.012), (-0.046, 0.0215), (-0.034, 0.0215)], (0, 0, z), "steel", seg=18)
    k.lathe([(0.074, 0.0215), (0.086, 0.0215), (0.092, 0.012)], (0, 0, z), "steel", seg=18)
    for a in (-60, 60, 180):
        r = math.radians(a)
        k.box((0.007, 0.108, 0.005), (0.0245 * math.sin(r), 0.02, z + 0.0245 * math.cos(r)), "gun", rot=(0, a, 0), bevel=0.001)
    k.tube([(0.012, 0.088, z), (0.03, 0.108, z - 0.006), (0.034, 0.125, z - 0.034), (0.024, 0.142, z - 0.046)], 0.0055, "rubber", seg=8)
    # Under-shroud, accent plate, stub stock.
    k.profile([(0.06, 0.002), (0.175, 0.006), (0.18, -0.006), (0.165, -0.026), (0.085, -0.03), (0.07, -0.016)], 0.046, "poly", bevel=0.008)
    k.box((0.0475, 0.05, 0.008), (0, 0.128, -0.008), "accent", bevel=0.001)
    k.box((0.0655, 0.02, 0.022), (0, -0.045, 0.045), "accent", bevel=0.003)
    k.profile([(-0.07, 0.066), (-0.11, 0.06), (-0.118, 0.05), (-0.118, 0.0), (-0.1, -0.004), (-0.07, 0.012)], 0.046, "poly", bevel=0.01)
    screws(k, [(sx * 0.0325, y, z2) for sx in (-1, 1) for y, z2 in ((-0.055, 0.02), (-0.03, 0.072), (0.122, 0.022), (0.122, 0.066))])
    grip(k)
    return (0, 0.225, b)


WEAPONS = {"gauntlet": gauntlet, "mg": mg, "sg": sg, "gl": gl, "rl": rl, "lg": lg, "rg": rg, "pg": pg}


# ---------------------------------------------------------------- Export

def export(wid, size, draft):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.preferences.addon_enable(module="cycles")
    c = COLORS[wid]
    hs.ROLES["accent"] = dict(color=tuple(0.12 + 0.62 * v for v in c), metal=0.0, rough=0.5, wear=0.8, dirt=0.5, grain="paint")
    k = hs.Kit()
    k.bone = "Body"
    muzzle = WEAPONS[wid](k)
    spin = getattr(k, "spin", None)
    names = ["Body"] + (["Spin"] if spin else [])
    ob = k.build(wid + "_mesh", names)
    hs.bake(ob, wid, os.path.join(OUT, "textures"), size, draft)
    if "glow" in bpy.data.materials:
        bpy.data.materials["glow"].name = "glow_" + wid
        bsdf = bpy.data.materials["glow_" + wid]
        if bsdf.node_tree is None:
            bsdf.use_nodes = True
        p = bsdf.node_tree.nodes["Principled BSDF"]
        lin = tuple(hs.srgb_to_linear(v) for v in c) + (1.0,)
        p.inputs["Base Color"].default_value = lin
        p.inputs["Emission Color"].default_value = lin
        p.inputs["Emission Strength"].default_value = 4.0
    tris = hs.triangles(ob)
    scene = bpy.context.scene
    root = bpy.data.objects.new(wid, None)
    scene.collection.objects.link(root)
    for i, name in enumerate(names):
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        d = bm.verts.layers.deform.verify()
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v[d].get(i, 0.0) < 0.5], context="VERTS")
        bm.verts.layers.deform.remove(d)
        origin = Vector(spin) if name == "Spin" else Vector()
        bmesh.ops.translate(bm, verts=bm.verts[:], vec=-origin)
        me = bpy.data.meshes.new(f"{wid}_{name.lower()}")
        bm.to_mesh(me)
        bm.free()
        for m in ob.data.materials:
            me.materials.append(m)
        part = bpy.data.objects.new(name, me)
        part.location = origin
        part.parent = root
        scene.collection.objects.link(part)
    bpy.data.objects.remove(ob)
    mz = bpy.data.objects.new("Muzzle", None)
    mz.location = muzzle
    mz.rotation_euler = (-math.pi / 2, 0, 0)
    mz.parent = root
    scene.collection.objects.link(mz)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, wid + ".glb"), export_format="GLB", export_apply=False,
                              export_yup=True, export_cameras=False, export_lights=False, export_extras=False,
                              export_image_format="NONE")
    print(f"GUN {wid}: {tris} triangles, {len(k.parts)} parts")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    size = int(args[args.index("--size") + 1]) if "--size" in args else 1024
    for w in [a for a in args if a in WEAPONS] or list(WEAPONS):
        export(w, size, "--draft" in args)
