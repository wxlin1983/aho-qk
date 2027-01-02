"""Shared Blender helpers for building whole maps from tools/layouts/<id>.py (see
docs/MAP_PIPELINE.md). Import from tools/blender/maps/build_<id>.py.

Inputs use Godot/mapgen coordinates (meters, +x east, +y up, +z south); Blender stores them as
(x, -z, y) so the glTF exporter (+Y up) puts them back where Godot expects.

Visual geometry is accumulated per (group, material) into a few large meshes with real chamfers
(ART_STYLE.md: 45-degree bevels on blocky shapes). Collision is separate: simple boxes named
<Prefix>...-convcolonly, which Godot's glTF importer turns into convex static colliders. Prefixes follow
tools/mapgen.py (Floor/Wall/Plat/Stair/Ramp/Pillar/Cover/Rail/Glass) so navigation and tests can
tell surfaces apart. Visual geometry gets no collision.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector


def to_bl(x, y, z):
    """Godot (x, y, z) -> Blender (x, -z, y)."""
    return Vector((x, -z, y))


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def material(name, color, metallic=0.0, roughness=0.7, emission=0.0, alpha=1.0):
    """Plain Principled material; color is sRGB (hex string or tuple)."""
    if isinstance(color, str):
        color = hex_rgb(color)
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    lin = tuple(srgb_to_linear(c) for c in color) + (1.0,)
    bsdf.inputs["Base Color"].default_value = lin
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = lin
        bsdf.inputs["Emission Strength"].default_value = emission
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = "BLENDED"
    m.diffuse_color = lin
    return m


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = "METRIC"


class Kit:
    """Accumulates bevelled visual geometry and collision boxes for one map."""

    def __init__(self, map_id):
        self.map_id = map_id
        self.batches = {}            # (group, material name) -> ([verts], [faces]).
        self.uvs = {}                # The same key -> [(u, v) of every face corner], only for ring_deck().
        self.mats = {}
        self.cols = []               # (name, center Vector (Blender), size Vector, yaw rad).
        self.hulls = []              # (name, [Vector (Blender)]): convex collision from points.
        # Stair ends for mapscene.stair_exit_problems: (name, [(edge points (x, z), outward (dx, dz), height)]).
        self.stair_runs = []
        self.rails = []              # (name, reason, [(x, z, floor_y), ...]) for mapscene.rail_problems.
        self.names = {}
        self.visual = self._collection(f"{map_id}_visual")
        self.collision = self._collection(f"{map_id}_collision")
        self.render_only = self._collection(f"{map_id}_render_only")

    @staticmethod
    def _collection(name):
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
        return c

    def mat(self, key, *args, **kw):
        if key not in self.mats:
            self.mats[key] = material(key, *args, **kw)
        return key

    # ------------------------------------------------------------ Low-level accumulation

    def _append(self, group, mat, bm, xform=None):
        """A UV layer in bm replaces the world-space projection of the textures (tools/map_import.gd). All parts of a
        batch must agree on having one."""
        if xform is not None:
            bmesh.ops.transform(bm, matrix=xform, verts=bm.verts)
        layer = bm.loops.layers.uv.active
        if layer:
            self.uvs.setdefault((group, mat), []).extend(tuple(q[layer].uv) for f in bm.faces for q in f.loops)
        elif (group, mat) in self.uvs:
            raise ValueError(f"{group}_{mat} mixes parts with and without UVs")
        verts, faces = self.batches.setdefault((group, mat), ([], []))
        base = len(verts)
        verts.extend(v.co.copy() for v in bm.verts)
        bm.verts.index_update()
        faces.extend(tuple(base + v.index for v in f.verts) for f in bm.faces)
        bm.free()

    @staticmethod
    def _bevel(bm, width, edges=None):
        if width <= 0:
            return
        bmesh.ops.bevel(bm, geom=list(edges if edges is not None else bm.edges), offset=width,
                        offset_type="OFFSET", segments=1, profile=0.5, affect="EDGES",
                        clamp_overlap=True)

    def _unique(self, name):
        n = self.names.get(name, 0)
        self.names[name] = n + 1
        return name if n == 0 else f"{name}{n + 1}"

    # ------------------------------------------------------------ Collision

    def col_box(self, name, x0, x1, y0, y1, z0, z1, yaw_deg=0.0):
        """Collision-only box by Godot corners (yaw about its center, degrees)."""
        c = to_bl((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        size = Vector((abs(x1 - x0), abs(z1 - z0), abs(y1 - y0)))
        self.cols.append((self._unique(name), c, size, math.radians(yaw_deg)))

    def col_box_c(self, name, center, size, yaw_deg=0.0):
        """Collision box by Godot center and (sx, sy, sz) size."""
        cx, cy, cz = center
        sx, sy, sz = size
        self.cols.append((self._unique(name), to_bl(cx, cy, cz), Vector((sx, sz, sy)), math.radians(yaw_deg)))

    def col_prism(self, name, cx, cz, y0, y1, r, sides=8, r_top=None):
        """Convex prism/frustum collision matching prism() (flat faces aligned to the axes, r = apothem).
        Many-sided discs are split into wedges: bots/bot_nav.gd skips hulls with more than 32 points."""
        if sides > 16:
            step = 8
            for i0 in range(0, sides, step):
                pts = []
                for y, rr in ((y0, r), (y1, r if r_top is None else r_top)):
                    rv = rr / math.cos(math.pi / sides)
                    pts.append(to_bl(cx, y, cz))
                    for i in range(i0, min(i0 + step, sides) + 1):
                        a = math.pi / sides + 2 * math.pi * i / sides
                        pts.append(to_bl(cx + rv * math.cos(a), y, cz + rv * math.sin(a)))
                self.hulls.append((self._unique(name), pts))
            return
        pts = []
        for y, rr in ((y0, r), (y1, r if r_top is None else r_top)):
            rv = rr / math.cos(math.pi / sides)
            for i in range(sides):
                a = math.pi / sides + 2 * math.pi * i / sides
                pts.append(to_bl(cx + rv * math.cos(a), y, cz + rv * math.sin(a)))
        self.hulls.append((self._unique(name), pts))

    # ------------------------------------------------------------ Visual primitives

    def vbox(self, group, mat, x0, x1, y0, y1, z0, z1, bevel=0.05, yaw_deg=0.0, pivot=None):
        """Visual box by Godot corners; yaw rotates around pivot (default: box center)."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        sx, sy, sz = abs(x1 - x0), abs(z1 - z0), abs(y1 - y0)
        bmesh.ops.scale(bm, vec=Vector((sx, sy, sz)), verts=bm.verts)
        self._bevel(bm, min(bevel, 0.45 * min(sx, sy, sz)))
        c = to_bl((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        m = Matrix.Translation(c)
        if yaw_deg:
            p = to_bl(*pivot) if pivot else c
            m = Matrix.Translation(p) @ Matrix.Rotation(-math.radians(yaw_deg), 4, "Z") @ Matrix.Translation(c - p)
        self._append(group, mat, bm, m)

    def vbox_c(self, group, mat, center, size, bevel=0.05, yaw_deg=0.0, pitch_deg=0.0):
        """Visual box by Godot center/size. yaw_deg turns the box's local +x to the Godot heading
        yaw_deg (measured from +x toward +z, like polar()); pitch_deg then tilts its local -z
        (north) end up."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        sx, sy, sz = size
        bmesh.ops.scale(bm, vec=Vector((sx, sz, sy)), verts=bm.verts)
        self._bevel(bm, min(bevel, 0.45 * min(sx, sy, sz)))
        m = (Matrix.Translation(to_bl(*center)) @ Matrix.Rotation(-math.radians(yaw_deg), 4, "Z")
             @ Matrix.Rotation(math.radians(pitch_deg), 4, "X"))
        self._append(group, mat, bm, m)

    def block(self, name, mat, x0, x1, y0, y1, z0, z1, bevel=0.06, collide=True):
        """Gameplay block: bevelled visual box plus a matching collision box."""
        self.vbox(name, mat, x0, x1, y0, y1, z0, z1, bevel)
        if collide:
            self.col_box(name, x0, x1, y0, y1, z0, z1)

    def tiles(self, group, mat, x0, x1, z0, z1, y, cell=2.0, thick=0.08, gap=0.03, bevel=0.025):
        """Steel deck plates laid on a surface at height y: real seams instead of a texture."""
        nx = max(1, round((x1 - x0) / cell))
        nz = max(1, round((z1 - z0) / cell))
        dx, dz = (x1 - x0) / nx, (z1 - z0) / nz
        for i in range(nx):
            for j in range(nz):
                a, b = x0 + i * dx + gap, x0 + (i + 1) * dx - gap
                c, d = z0 + j * dz + gap, z0 + (j + 1) * dz - gap
                self.vbox(group, mat, a, b, y - thick, y, c, d, bevel)

    def plates(self, group, mat, x0, x1, z0, z1, y, thick=0.08, gap=0.03, bevel=0.025):
        """Staggered 4 x 2 m deck plates at height y. The joints lie exactly on the seams of the deckplate texture
        (tools/make_textures.py), so that the floor shows one pattern. A strip under 0.5 m joins its neighbor."""
        def cuts(a, b, step, offset):
            k = math.ceil((a + 0.5 - offset) / step)
            inner = []
            while offset + k * step <= b - 0.5:
                inner.append(offset + k * step)
                k += 1
            return [a, *inner, b]
        rows = cuts(z0, z1, 2.0, 0.0)
        for c, d in zip(rows, rows[1:]):
            odd = math.floor((c + d) / 4.0) % 2
            columns = cuts(x0, x1, 4.0, 2.0 * odd)
            for a, b in zip(columns, columns[1:]):
                self.vbox(group, mat, a + gap, b - gap, y - thick, y, c + gap, d - gap, bevel)

    def ring_deck(self, group, mat, cx, cz, y0, y1, r_in, r_out, sides=8, a0=0.0, a1=360.0, under=False):
        """Deck on a ring() slab, without an underside. Its UVs bend the deckplate texture along the ring: rows of
        about 2 m, each with as many plates of about 4 m as fit around the circle. under: a ceiling below a slab
        instead, open at the top, for the wallplate texture, whose plates stand upright (see ring_ceiling)."""
        full = abs(a1 - a0) >= 360.0
        n = sides if full else max(1, round(sides * abs(a1 - a0) / 360.0))
        off = 180.0 / sides if full else 0.0
        k = 1.0 / math.cos(math.pi / sides) if full else 1.0
        span = (a1 - a0) / n
        split = max(1, math.ceil(math.radians(abs(span)) * r_out / 2.0))
        spokes = []                                 # (unit x, unit z on the polygon edge, angle in turns).
        for i in range(n):
            p, q = (math.radians(a0 + off + span * (i + e)) for e in (0, 1))
            for j in range(split):
                t = j / split
                x, z = (f(p) * (1 - t) * k + f(q) * t * k for f in (math.cos, math.sin))
                spokes.append((x, z, (a0 + off + span * (i + t)) / 360.0))
        end = math.radians(a0 + off + (a1 - a0))
        spokes.append((math.cos(end) * k, math.sin(end) * k, (a0 + off + (a1 - a0)) / 360.0))
        rows = max(1, round((r_out - r_in) / 2.0))
        bm = bmesh.new()
        layer = bm.loops.layers.uv.new("UVMap")

        def quad(points, up):
            """points: (spoke, radius, height, u, v)."""
            vs = [bm.verts.new(to_bl(cx + s[0] * rr, y, cz + s[1] * rr)) for s, rr, y, _, _ in points]
            face = bm.faces.new(vs)
            for loop, p in zip(face.loops, points):
                loop[layer].uv = (p[4], p[3]) if under else p[3:]
            face.normal_update()
            if face.normal.dot(up) < 0:
                face.normal_flip()
        for j in range(rows):
            ra, rb = (r_in + (r_out - r_in) * (j + e) / rows for e in (0, 1))
            around = max(3, round(math.pi * (ra + rb) / 4.0))
            va, vb = j / 2.0, (j + 1) / 2.0         # Two rows per texture; the second one is the staggered row.
            for s, t in zip(spokes, spokes[1:]):
                us, ut = s[2] * around, t[2] * around
                y = y0 if under else y1
                quad([(s, ra, y, us, va), (t, ra, y, ut, va), (t, rb, y, ut, vb), (s, rb, y, us, vb)],
                     Vector((0, 0, -1 if under else 1)))
                for edge, rr, v, side in ((j == 0, ra, va, -1), (j == rows - 1, rb, vb, 1)):
                    if edge:
                        quad([(s, rr, y0, us, v), (t, rr, y0, ut, v), (t, rr, y1, ut, v + .02), (s, rr, y1, us, v + .02)],
                             to_bl(s[0] * side, 0, s[1] * side))
            if not full:
                for s, sign in ((spokes[0], -1), (spokes[-1], 1)):
                    u = s[2] * around
                    quad([(s, ra, y0, u, va), (s, rb, y0, u, vb), (s, rb, y1, u + .02, vb), (s, ra, y1, u + .02, va)],
                         to_bl(-s[1] * sign, 0, s[0] * sign) * (1 if a1 > a0 else -1))
        self._append(group, mat, bm)

    def ring_ceiling(self, mat, cx, cz, y, r_in, r_out, sides=8, a0=0.0, a1=360.0):
        """Panels that follow the curve on the underside (height y) of a ring() slab. They hang 12 mm below it."""
        self.ring_deck("RingCeil", mat, cx, cz, y - 0.012, y, r_in, r_out, sides, a0, a1, under=True)

    def prism(self, group, mat, cx, cz, y0, y1, r, sides=8, bevel=0.08, r_top=None, rot_deg=None):
        """Vertical prism (octagon by default, flat faces aligned to axes) or frustum."""
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=sides, radius1=r,
                              radius2=r if r_top is None else r_top, depth=y1 - y0)
        rot = math.pi / sides if rot_deg is None else math.radians(rot_deg)
        bmesh.ops.rotate(bm, verts=bm.verts, cent=Vector(), matrix=Matrix.Rotation(rot, 3, "Z"))
        self._bevel(bm, bevel)
        self._append(group, mat, bm, Matrix.Translation(to_bl(cx, (y0 + y1) / 2, cz)))

    def ring(self, group, mat, cx, cz, y0, y1, r_in, r_out, sides=8, a0=0.0, a1=360.0, bevel=0.06):
        """Polygonal ring (or arc of it) slab; angles from +x toward +z (south), degrees."""
        bm = bmesh.new()
        full = abs(a1 - a0) >= 360.0
        n = sides if full else max(1, round(sides * abs(a1 - a0) / 360.0))
        off = 180.0 / sides if full else 0.0
        pts = []
        for i in range(n + (0 if full else 1)):
            a = math.radians(a0 + off + (a1 - a0) * i / n)
            # Polygon radius so flat edges sit at r (apothem), like prism().
            k = 1.0 / math.cos(math.pi / sides) if full else 1.0
            pts.append((math.cos(a), math.sin(a), k))
        rows = []
        for (ca, sa, k) in pts:
            row = []
            for r in (r_in * k, r_out * k):
                for y in (y0, y1):
                    row.append(bm.verts.new(to_bl(cx + ca * r, y, cz + sa * r)))
            rows.append(row)           # [in_lo, in_hi, out_lo, out_hi].
        m = len(rows)
        for i in range(m if full else m - 1):
            a, b = rows[i], rows[(i + 1) % m]
            bm.faces.new((a[1], b[1], b[3], a[3]))       # Top.
            bm.faces.new((a[0], a[2], b[2], b[0]))       # Bottom.
            bm.faces.new((a[2], a[3], b[3], b[2]))       # Outer.
            bm.faces.new((a[0], b[0], b[1], a[1]))       # Inner.
        if not full:
            a, b = rows[0], rows[-1]
            bm.faces.new((a[0], a[1], a[3], a[2]))
            bm.faces.new((b[0], b[2], b[3], b[1]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._bevel(bm, bevel, [e for e in bm.edges if e.calc_face_angle(0) > 0.5])
        self._append(group, mat, bm)

    def ring_collision(self, name, cx, cz, y0, y1, r_in, r_out, sides=8, a0=0.0, a1=360.0, exact_ends=False):
        """Collision for ring(): one box per polygon side. The boxes stick out past a0 and a1 by up to half a metre at
        the inner radius; exact_ends cuts the first and last piece at the angle, for ramps that arrive there."""
        full = abs(a1 - a0) >= 360.0
        n = sides if full else max(1, round(sides * abs(a1 - a0) / 360.0))
        step = (a1 - a0) / n
        for i in range(n):
            a = a0 + step * (i + 0.5)
            if exact_ends and not full and i in (0, n - 1):
                lap = 0.4 if step > 0 else -0.4                   # Degrees of overlap with the next piece.
                b0, b1 = a0 + step * i - (lap if i > 0 else 0.0), a0 + step * (i + 1) + (lap if i < n - 1 else 0.0)
                self.hulls.append((self._unique(name), [
                    to_bl(cx + math.cos(math.radians(b)) * q, y, cz + math.sin(math.radians(b)) * q)
                    for b in (b0, b1) for q in (r_in, r_out / math.cos(math.radians(step) / 2)) for y in (y0, y1)]))
                continue
            rm = (r_in + r_out) / 2
            chord = 2 * r_out * math.tan(math.radians(abs(step)) / 2) + 0.2
            px, pz = cx + math.cos(math.radians(a)) * rm, cz + math.sin(math.radians(a)) * rm
            self.col_box_c(name, (px, (y0 + y1) / 2, pz), (chord, y1 - y0, r_out - r_in), yaw_deg=a + 90)

    def stairs(self, name, mat, x0, x1, z0, z1, y_from, y_to, rise_to, step=0.375, collide=True,
               edge_mat=None, ramp=False, bevel=0.03):
        """Solid stair block; rise_to is 'north'/'south'/'east'/'west' (direction of climbing). ramp=True builds a
        smooth ramp of the same size instead: hopping up stairs over 30 degrees stops at the risers."""
        if collide:
            xm, zm = (x0 + x1) / 2, (z0 + z1) / 2
            ends = {"north": ((xm, z1), (xm, z0), (0.0, -1.0), x1 - x0), "south": ((xm, z0), (xm, z1), (0.0, 1.0), x1 - x0),
                    "east": ((x0, zm), (x1, zm), (1.0, 0.0), z1 - z0), "west": ((x1, zm), (x0, zm), (-1.0, 0.0), z1 - z0)}
            a, b, d, w = ends[rise_to]
            self._stair_run(name, a, b, d, w, y_from, y_to)
            if ramp:
                self._stair_ramp(name, mat, a, b, d, w, y_from, y_to, y_from - 0.2, edge_mat)
                return
        n = max(1, round(abs(y_to - y_from) / step))
        h = (y_to - y_from) / n
        for i in range(n):
            t0, t1 = i / n, (i + 1) / n
            top = y_from + h * (i + 1)
            if rise_to == "north":
                zz = (z1 - (z1 - z0) * t1, z1 - (z1 - z0) * t0)
                xx = (x0, x1)
            elif rise_to == "south":
                zz = (z0 + (z1 - z0) * t0, z0 + (z1 - z0) * t1)
                xx = (x0, x1)
            elif rise_to == "east":
                xx = (x0 + (x1 - x0) * t0, x0 + (x1 - x0) * t1)
                zz = (z0, z1)
            else:
                xx = (x1 - (x1 - x0) * t1, x1 - (x1 - x0) * t0)
                zz = (z0, z1)
            self.vbox(name, mat, xx[0], xx[1], min(y_from, y_to) - 0.2, top, zz[0], zz[1], bevel=bevel)
            if edge_mat:                 # Bright nosing strip: "stairs are the brightest" (ART_STYLE).
                if rise_to in ("north", "south"):
                    zn = zz[0] if rise_to == "south" else zz[1]
                    zn0, zn1 = (zn - 0.08, zn) if rise_to == "north" else (zn, zn + 0.08)
                    self.vbox(name, edge_mat, x0 + 0.15, x1 - 0.15, top - 0.03, top + 0.005, zn0, zn1, 0.0)
                else:
                    xn = xx[0] if rise_to == "east" else xx[1]
                    xn0, xn1 = (xn, xn + 0.08) if rise_to == "east" else (xn - 0.08, xn)
                    self.vbox(name, edge_mat, xn0, xn1, top - 0.03, top + 0.005, z0 + 0.15, z1 - 0.15, 0.0)
            if collide:
                self.col_box(f"Stair{name}", xx[0], xx[1], min(y_from, y_to) - 0.2, top, zz[0], zz[1])

    def stairs_c(self, name, mat, start, yaw_deg, width, length, y_from, y_to, step=0.375, collide=True,
                 edge_mat=None, base=None, ramp=False):
        """Straight stair at any heading: start = (x, z) of the bottom edge's center, climbing along the
        Godot heading yaw_deg (from +x toward +z) for length meters. base: bottom of the solid (default
        y_from - 0.2). ramp: as in stairs()."""
        n = max(1, round(abs(y_to - y_from) / step))
        h = (y_to - y_from) / n
        ca, sa = math.cos(math.radians(yaw_deg)), math.sin(math.radians(yaw_deg))
        y0 = (min(y_from, y_to) - 0.2) if base is None else base
        if collide:
            end = (start[0] + ca * length, start[1] + sa * length)
            self._stair_run(name, start, end, (ca, sa), width, y_from, y_to)
            if ramp:
                self._stair_ramp(name, mat, start, end, (ca, sa), width, y_from, y_to, y0, edge_mat)
                return
        for i in range(n):
            d0, d1 = length * i / n, length * (i + 1) / n
            top = y_from + h * (i + 1)
            dm = (d0 + d1) / 2
            c = (start[0] + ca * dm, (y0 + top) / 2, start[1] + sa * dm)
            sz = (d1 - d0, top - y0, width)
            self.vbox_c(name, mat, c, sz, bevel=0.03, yaw_deg=yaw_deg)
            if edge_mat:
                e = (start[0] + ca * (d0 + 0.04), top - 0.012, start[1] + sa * (d0 + 0.04))
                self.vbox_c(name, edge_mat, e, (0.08, 0.035, width - 0.3), 0.0, yaw_deg=yaw_deg)
            if collide:
                self.col_box_c(f"Stair{name}", c, sz, yaw_deg=yaw_deg)

    def _stair_ramp(self, name, mat, a, b, d, width, y_a, y_b, base, edge_mat):
        """Solid wedge from edge centre a (at y_a) up to b (at y_b) with light strips along both sides. The collision
        starts below the floor in front of it: with a flush foot walking players stop at the seam."""
        px, pz = -d[1], d[0]
        at = lambda c, o, y: to_bl(c[0] + px * o, y, c[1] + pz * o)
        half = width / 2
        pts = [at(c, o, y) for c, top in ((a, y_a), (b, y_b)) for o in (-half, half) for y in (top, base)]
        foot = (a[0] - d[0] * 0.3, a[1] - d[1] * 0.3)
        slope = (y_b - y_a) / math.hypot(b[0] - a[0], b[1] - a[1])
        self._hull(name, mat, pts)
        self.hulls.append((self._unique(f"Ramp{name}"), pts + [at(foot, o, y_a - 0.3 * slope - 0.05) for o in (-half, half)]))
        if edge_mat:
            for o0, o1 in ((-half, -half + 0.08), (half - 0.08, half)):
                self._hull(name, edge_mat, [at(c, o, y + dy) for c, y in ((a, y_a), (b, y_b)) for o in (o0, o1)
                                            for dy in (0.012, -0.03)])

    def solid(self, group, mat, pts, collide_name=None):
        """Convex solid through Godot points; collide_name adds the same shape as collision. Use it to slope the face of
        whatever sticks out of a wall: runners along the wall stop dead at a flat one."""
        bl = [to_bl(*p) for p in pts]
        self._hull(group, mat, bl)
        if collide_name:
            self.hulls.append((self._unique(collide_name), bl))

    def _hull(self, name, mat, pts):
        bm = bmesh.new()
        for p in pts:
            bm.verts.new(p)
        bmesh.ops.convex_hull(bm, input=bm.verts)
        self._append(name, mat, bm)

    def _stair_run(self, name, a, b, d, width, y_a, y_b):
        """Record a straight stair: edge centres a (at y_a) and b (at y_b), climbing direction d, width."""
        px, pz = -d[1], d[0]
        offs = [0.0] + ([-(width / 2 - 0.5), width / 2 - 0.5] if width > 1.2 else [])
        ends = []
        for (cx, cz), out, y in ((a, (-d[0], -d[1]), y_a), (b, d, y_b)):
            ends.append(([(cx + px * o, cz + pz * o) for o in offs], out, y))
        self.stair_runs.append((name, ends))

    def arc_stairs(self, name, mat, cx, cz, r_in, r_out, a0, a1, y_from, y_to, step=0.375, collide=True,
                   edge_mat=None, sides=96, exact_ends=False):
        """Curved stair on a ring between angles a0 -> a1 (degrees, climbing in that direction)."""
        if collide:
            sg = 1.0 if a1 > a0 else -1.0
            ends = []
            for a, out, y in ((a0, -sg, y_from), (a1, sg, y_to)):
                ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
                rs = [r_in + 0.5 + (r_out - r_in - 1.0) * t for t in (0.0, 0.5, 1.0)] if r_out - r_in > 1.2 else [(r_in + r_out) / 2]
                ends.append(([(cx + ca * r, cz + sa * r) for r in rs], (-sa * out, ca * out), y))
            self.stair_runs.append((name, ends))
        n = max(1, round(abs(y_to - y_from) / step))
        h = (y_to - y_from) / n
        y0 = min(y_from, y_to) - 0.2
        for i in range(n):
            b0, b1 = a0 + (a1 - a0) * i / n, a0 + (a1 - a0) * (i + 1) / n
            lo, hi = min(b0, b1), max(b0, b1)
            top = y_from + h * (i + 1)
            seg = max(2, round(sides * (hi - lo) / 360.0))
            pad = 0.1 if exact_ends else 0.0
            self.ring(name, mat, cx, cz, y0, top, r_in - pad, r_out + pad, sides=round(seg * 360.0 / (hi - lo)),
                      a0=lo, a1=hi, bevel=0.0 if exact_ends else 0.03)
            if edge_mat:
                e = b0 + (0.12 if a1 > a0 else -0.12) * 57.3 / ((r_in + r_out) / 2)
                el, eh = sorted((b0, e))
                self.ring(name, edge_mat, cx, cz, top - 0.03, top + 0.005, r_in + 0.15, r_out - 0.15,
                          sides=max(8, round(2 * 360.0 / max(eh - el, 0.01))), a0=el, a1=eh, bevel=0.0)
            if collide:
                self.ring_collision(f"Stair{name}", cx, cz, y0, top, r_in, r_out,
                                    sides=max(1, round(seg * 360.0 / (hi - lo))), a0=lo, a1=hi,
                                    exact_ends=exact_ends)

    def ramp(self, name, mat, a, b, width, thick=0.4, collide=True, bevel=0.04, skin=0.0):
        """Sloped deck whose top surface runs along the centre line from Godot point a to b (x, y, z);
        width is horizontal and perpendicular to a->b. Collision is the exact convex hull. skin: how far only the
        drawn sides stand proud, so that they do not flicker where they share a plane with another part."""
        ax, ay, az = a
        bx, by, bz = b
        dx, dz = bx - ax, bz - az
        ln = math.hypot(dx, dz)

        def box(half):
            px, pz = -dz / ln * half, dx / ln * half            # Horizontal half-width vector.
            return [to_bl(x + s * px, y + t, z + s * pz) for x, y, z in (a, b) for s in (-1, 1) for t in (0.0, -thick)]
        bm = bmesh.new()
        for c in box(width / 2 + skin):
            bm.verts.new(c)
        bmesh.ops.convex_hull(bm, input=bm.verts)
        self._bevel(bm, bevel)
        self._append(name, mat, bm)
        if collide:
            self.hulls.append((self._unique(name if name[:4] in ("Ramp", "Plat") else "Ramp" + name), box(width / 2)))

    @staticmethod
    def arc(cx, cz, r, a0, a1, step=7.5, y=None):
        """Points along a circle (Godot angles, degrees) for rail()/pipe(): [(x, z)] or [(x, z, y)]."""
        n = max(1, math.ceil(abs(a1 - a0) / step))
        out = []
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n)
            p = (cx + r * math.cos(a), cz + r * math.sin(a))
            out.append(p if y is None else p + ((y(i / n) if callable(y) else y),))
        return out

    def cyl(self, group, mat, a, b, r, sides=24, caps=True, bevel=0.0):
        """Cylinder between Godot points a and b (any orientation)."""
        pa, pb = to_bl(*a), to_bl(*b)
        d = pb - pa
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=sides, radius1=r, radius2=r,
                              depth=d.length)
        if bevel > 0:
            self._bevel(bm, bevel, [e for e in bm.edges if e.calc_face_angle(0) > 1.0])
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        self._append(group, mat, bm, Matrix.Translation((pa + pb) / 2) @ rot)

    def rock(self, group, mat, center, size, seed=0, collide=True, target=None, squash=(1.0, 1.0, 1.0),
             subdiv=2, jag=0.28):
        """Jagged faceted rock: a displaced icosphere (flat shaded). size = radius; squash scales (x, y, z).
        collide adds a convex hull of its vertices; target (a collection) makes a separate render-only object."""
        import random
        rnd = random.Random(seed)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
        for v in bm.verts:
            f = 1.0 + rnd.uniform(-jag, jag)
            v.co = Vector((v.co.x * f * squash[0], -v.co.y * f * squash[2], v.co.z * f * squash[1]))
        # Flatten facets a little by snapping some vertices to random planes (chiselled look).
        for _ in range(5):
            n = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized()
            dmax = rnd.uniform(0.55, 0.8)
            for v in bm.verts:
                d = v.co.dot(n)
                if d > dmax:
                    v.co -= n * (d - dmax)
        bmesh.ops.scale(bm, vec=Vector((size, size, size)), verts=bm.verts)
        c = to_bl(*center)
        bmesh.ops.translate(bm, vec=c, verts=bm.verts)
        if collide:
            self.hulls.append((self._unique("WallRock"), [v.co.copy() for v in bm.verts]))
        if target is not None:
            me = bpy.data.meshes.new(group)
            bm.to_mesh(me)
            bm.free()
            me.materials.append(self.mats[mat])
            ob = bpy.data.objects.new(group, me)
            target.objects.link(ob)
            return ob
        self._append(group, mat, bm)

    def rail(self, name, mat, pts, y, h=1.0, post_every=1.6, collide=True, why=None):
        """Handrail along a Godot polyline [(x, z) or (x, z, floor_y), ...]: posts, top and mid bars.
        Points without floor_y use y; differing heights make a sloped stair rail.
        why: the reason this edge is not open, a key of mapscene.RAIL_REASONS (required for the export)."""
        pts = [(p[0], p[1], p[2] if len(p) > 2 else y) for p in pts]
        self.rails.append((name, why, pts))
        for (ax, az, ay), (bx, bz, by) in zip(pts, pts[1:]):
            dx, dz, dy = bx - ax, bz - az, by - ay
            ln = math.hypot(dx, dz)
            yaw = math.degrees(math.atan2(dz, dx))
            pitch = math.degrees(math.atan2(dy, ln))
            mx, mz, my = (ax + bx) / 2, (az + bz) / 2, (ay + by) / 2
            run = math.hypot(ln, dy)
            for hy, th in ((h, 0.07), (h * 0.55, 0.045)):
                self._bar(name, mat, (mx, my + hy, mz), run + 0.07, th, yaw, pitch)
            n = max(1, math.ceil(ln / post_every))
            for i in range(n + 1):
                t = i / n
                self.vbox_c(name, mat, (ax + dx * t, ay + dy * t + h / 2, az + dz * t), (0.07, h, 0.07),
                            bevel=0.012)
            if collide:
                if abs(dy) < 0.05:
                    self.col_box_c(f"Rail{name}", (mx, my + h / 2, mz), (ln, h, 0.12), yaw_deg=yaw)
                else:                                    # Follow the slope: a box here was a wall as tall as the stair.
                    nx, nz = -dz / ln * 0.06, dx / ln * 0.06
                    pts8 = [to_bl(x + s * nx, y + t, z + s * nz) for x, y, z in ((ax, ay, az), (bx, by, bz))
                            for s in (-1, 1) for t in (0.0, h)]
                    self.hulls.append((self._unique(f"Rail{name}"), pts8))

    def _bar(self, group, mat, center, length, th, yaw_deg, pitch_deg):
        """Square bar along local x, yawed about +y and pitched up by pitch_deg."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector((length, th, th)), verts=bm.verts)
        self._bevel(bm, th * 0.2)
        m = (Matrix.Translation(to_bl(*center)) @ Matrix.Rotation(-math.radians(yaw_deg), 4, "Z")
             @ Matrix.Rotation(math.radians(pitch_deg), 4, "Y").inverted())
        self._append(group, mat, bm, m)

    def pipe(self, group, mat, pts, r, flange_mat=None, flange_every=3.0, sides=16):
        """Pipe through Godot points with spherical elbows and flange rings."""
        for a, b in zip(pts, pts[1:]):
            pa, pb = to_bl(*a), to_bl(*b)
            d = pb - pa
            ln = d.length
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=False, segments=sides, radius1=r, radius2=r, depth=ln)
            rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
            self._append(group, mat, bm, Matrix.Translation((pa + pb) / 2) @ rot)
            if flange_mat:
                n = max(1, int(ln // flange_every))
                for i in range(1, n + 1):
                    t = i / (n + 1)
                    bm = bmesh.new()
                    bmesh.ops.create_cone(bm, cap_ends=True, segments=sides, radius1=r * 1.18,
                                          radius2=r * 1.18, depth=0.16)
                    self._append(group, flange_mat, bm, Matrix.Translation(pa + d * t) @ rot)
        for p in pts[1:-1]:
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=sides, v_segments=sides // 2, radius=r)
            self._append(group, mat, bm, Matrix.Translation(to_bl(*p)))

    def arch(self, group, mat, plane, c, along, span, rise, y_base, width, depth, segs=16,
             t0=0.0, t1=math.pi, collide_y=None):
        """Elliptic arch rib. plane='x': spans along x at fixed z=c; plane='z': spans along z at fixed x=c.
        along is the center coordinate on the span axis; width is the rib's radial thickness, depth its
        thickness across the span plane. t0..t1 (radians) selects part of the half-ellipse. collide_y: (low, high)
        heights between which players can touch the rib; the segments there get matching collision."""
        bm = bmesh.new()
        a, b = span / 2, rise
        rows = []
        for i in range(segs + 1):
            t = t0 + (t1 - t0) * i / segs
            ring = []
            for k in (0.0, width):
                u = (a - k) * math.cos(t)
                v = (b - k) * math.sin(t)
                for dd in (-depth / 2, depth / 2):
                    if plane == "x":
                        ring.append(bm.verts.new(to_bl(along + u, y_base + v, c + dd)))
                    else:
                        ring.append(bm.verts.new(to_bl(c + dd, y_base + v, along + u)))
            rows.append(ring)            # [out_a, out_b, in_a, in_b].
        for i in range(segs):
            p, q = rows[i], rows[i + 1]
            heights = [v.co.z for v in p + q]
            if collide_y and max(heights) > collide_y[0] and min(heights) < collide_y[1]:
                self.hulls.append((self._unique(f"Wall{group}"), [tuple(v.co) for v in p + q]))
            bm.faces.new((p[0], q[0], q[1], p[1]))
            bm.faces.new((p[2], p[3], q[3], q[2]))
            bm.faces.new((p[0], p[2], q[2], q[0]))
            bm.faces.new((p[1], q[1], q[3], p[3]))
        for p in (rows[0], rows[-1]):
            bm.faces.new((p[0], p[1], p[3], p[2]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._bevel(bm, min(0.06, width * 0.2), [e for e in bm.edges if e.calc_face_angle(0) > 1.0])
        self._append(group, mat, bm)

    def radial_arch(self, group, mat, cx, cz, angle, r_out, r_in, y0, y1, width, depth, segs=16, t0=0.0,
                    t1=math.pi / 2):
        """Elliptic rib in the vertical plane through (cx, cz) at heading angle (degrees): t = 0 sits at
        (r_out, y0), t = pi/2 at (r_in, y1). width is the rib's thickness toward the inside of the curve,
        depth its thickness across the plane (tangential)."""
        ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        tx, tz = -sa, ca
        a, b = r_out - r_in, y1 - y0
        bm = bmesh.new()
        rows = []
        for i in range(segs + 1):
            t = t0 + (t1 - t0) * i / segs
            ring = []
            for k in (0.0, width):
                r = r_in + (a - k) * math.cos(t)
                y = y0 + (b - k) * math.sin(t)
                for dd in (-depth / 2, depth / 2):
                    ring.append(bm.verts.new(to_bl(cx + ca * r + tx * dd, y, cz + sa * r + tz * dd)))
            rows.append(ring)
        for i in range(segs):
            p, q = rows[i], rows[i + 1]
            bm.faces.new((p[0], q[0], q[1], p[1]))
            bm.faces.new((p[2], p[3], q[3], q[2]))
            bm.faces.new((p[0], p[2], q[2], q[0]))
            bm.faces.new((p[1], q[1], q[3], p[3]))
        for p in (rows[0], rows[-1]):
            bm.faces.new((p[0], p[1], p[3], p[2]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._bevel(bm, min(0.06, width * 0.2), [e for e in bm.edges if e.calc_face_angle(0) > 1.0])
        self._append(group, mat, bm)

    def dome_panel(self, group, mat, cx, cz, a0, a1, r_out, r_in, y0, y1, t0, t1, segs=6, asegs=4, thick=0.1):
        """Shell patch of the elliptic dome used by radial_arch (angles a0..a1 degrees, t0..t1), thick
        outward."""
        bm = bmesh.new()
        a, b = r_out - r_in, y1 - y0
        grid = []
        for j in range(asegs + 1):
            ang = math.radians(a0 + (a1 - a0) * j / asegs)
            ca, sa = math.cos(ang), math.sin(ang)
            col = []
            for i in range(segs + 1):
                t = t0 + (t1 - t0) * i / segs
                pair = []
                for k in (0.0, -thick):
                    r = r_in + (a - k) * math.cos(t)
                    y = y0 + (b - k) * math.sin(t)
                    pair.append(bm.verts.new(to_bl(cx + ca * r, y, cz + sa * r)))
                col.append(pair)
            grid.append(col)
        for j in range(asegs):
            for i in range(segs):
                for s in (0, 1):
                    q = (grid[j][i][s], grid[j + 1][i][s], grid[j + 1][i + 1][s], grid[j][i + 1][s])
                    bm.faces.new(q if s == 0 else q[::-1])
        for j in (0, asegs):
            for i in range(segs):
                bm.faces.new((grid[j][i][0], grid[j][i + 1][0], grid[j][i + 1][1], grid[j][i][1]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._append(group, mat, bm)

    def text(self, body, pos, face_deg, size, mat, extrude=0.01):
        """Render-only painted text (game signs stay Label3D in the .tscn)."""
        cu = bpy.data.curves.new("Sign", "FONT")
        cu.body = body
        cu.size = size
        cu.extrude = extrude
        cu.align_x = "LEFT"
        ob = bpy.data.objects.new("Sign", cu)
        ob.location = to_bl(*pos)
        ob.rotation_euler = (math.radians(90), 0, math.radians(face_deg))
        ob.data.materials.append(self.mats[mat])
        self.render_only.objects.link(ob)
        return ob

    # ------------------------------------------------------------ Output

    def finish(self):
        """Create one object per (group, material) batch and the -colonly collision boxes."""
        tris = 0
        for (group, mat), (verts, faces) in self.batches.items():
            me = bpy.data.meshes.new(f"{group}_{mat}")
            me.from_pydata([tuple(v) for v in verts], [], faces)
            if (group, mat) in self.uvs:
                layer = me.uv_layers.new(name="UVMap")
                if len(layer.data) != len(self.uvs[group, mat]):
                    raise ValueError(f"{group}_{mat} mixes parts with and without UVs")
                for corner, uv in zip(layer.data, self.uvs[group, mat]):
                    corner.uv = uv
            me.validate()
            me.materials.append(self.mats[mat])
            for p in me.polygons:
                p.use_smooth = False
            ob = bpy.data.objects.new(f"{group}_{mat}", me)
            self.visual.objects.link(ob)
            tris += sum(len(p.vertices) - 2 for p in me.polygons)
        for name, c, size, yaw in self.cols:
            me = bpy.data.meshes.new(name)
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            # Bake the size into vertices: non-uniformly scaled collision shapes misbehave in Jolt.
            bmesh.ops.scale(bm, vec=size, verts=bm.verts)
            bm.to_mesh(me)
            bm.free()
            # -convcolonly: Godot's glTF importer makes a StaticBody3D with a convex shape, no mesh.
            ob = bpy.data.objects.new(f"{name}-convcolonly", me)
            ob.location = c
            ob.rotation_euler = (0, 0, -yaw)
            ob.display_type = "WIRE"
            ob.hide_render = True
            self.collision.objects.link(ob)
        for name, pts in self.hulls:
            me = bpy.data.meshes.new(name)
            bm = bmesh.new()
            for p in pts:
                bm.verts.new(p)
            bmesh.ops.convex_hull(bm, input=bm.verts)
            bm.to_mesh(me)
            bm.free()
            ob = bpy.data.objects.new(f"{name}-convcolonly", me)
            ob.display_type = "WIRE"
            ob.hide_render = True
            self.collision.objects.link(ob)
        return {"objects": len(self.batches), "triangles": tris, "colliders": len(self.cols) + len(self.hulls)}
