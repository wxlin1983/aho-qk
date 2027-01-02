"""Shared modelling and texture baking for characters and weapons.

Kit collects closed parts (plates, lofted limbs, extruded side profiles, tubes) as plain vertex data; build() joins
them into one mesh with one vertex group per bone. bake() unwraps that mesh and bakes procedural worn materials into
three textures with Cycles, so the game needs only cheap textured materials:
  <id>_a.png    base color with ambient occlusion and dirt. Paint that the game recolors stays neutral.
  <id>_orm.png  R = bare-metal wear of recolored paint, G = roughness, B = metallic.
  <id>_n.png    tangent-space normals: rounded edges, fabric weave, casting grain.
Roles (see ROLES) choose the look of a part. Roles with surface="team" are recolored by the game and "glow" is
emissive; all others share "body".

Coordinates are Blender's: +X right, +Y forward, +Z up, meters.
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

UP = Vector((0, 0, 1))

# Role: base color (sRGB), metallic, roughness, wear (bare edges), dirt, surface grain.
ROLES = {
    "team":   dict(color=(0.8, 0.8, 0.8), metal=0.0, rough=0.5, wear=0.85, dirt=0.4, grain="paint", surface="team", chips=0.15),
    "plating": dict(color=(0.47, 0.48, 0.49), metal=0.25, rough=0.42, wear=0.7, dirt=0.5, grain="paint", chips=0.15),
    # Colder and darker plates for powered armor.
    "graphite": dict(color=(0.17, 0.18, 0.2), metal=0.35, rough=0.4, wear=0.6, dirt=0.35, grain="paint", chips=0.1),
    "armor":  dict(color=(0.31, 0.32, 0.315), metal=0.2, rough=0.48, wear=0.9, dirt=0.6, grain="paint"),
    "dark":   dict(color=(0.135, 0.14, 0.15), metal=0.3, rough=0.55, wear=0.6, dirt=0.45, grain="paint"),
    "steel":  dict(color=(0.42, 0.41, 0.40), metal=0.9, rough=0.36, wear=0.5, dirt=0.6, grain="brushed"),
    "gun":    dict(color=(0.27, 0.275, 0.285), metal=0.4, rough=0.46, wear=1.0, dirt=0.35, grain="brushed"),
    "poly":   dict(color=(0.19, 0.193, 0.188), metal=0.0, rough=0.68, wear=0.12, dirt=0.4, grain="cast"),
    "rubber": dict(color=(0.055, 0.055, 0.058), metal=0.0, rough=0.82, wear=0.0, dirt=0.5, grain="cast"),
    "suit":   dict(color=(0.115, 0.118, 0.125), metal=0.0, rough=0.88, wear=0.0, dirt=0.45, grain="weave"),
    # Smooth stretch material: reads as one dark surface at any distance, where a weave would shimmer.
    "flex":   dict(color=(0.1, 0.102, 0.11), metal=0.0, rough=0.74, wear=0.0, dirt=0.3, grain="cast"),
    "gear":   dict(color=(0.29, 0.265, 0.215), metal=0.0, rough=0.9, wear=0.0, dirt=0.7, grain="weave"),
    "visor":  dict(color=(0.035, 0.04, 0.048), metal=0.6, rough=0.1, wear=0.0, dirt=0.12, grain="none"),
    # Coated glass: metallic, so it mirrors lights in color instead of reading as a black hole.
    "coated": dict(color=(0.16, 0.2, 0.26), metal=0.85, rough=0.16, wear=0.0, dirt=0.1, grain="none"),
    "brass":  dict(color=(0.55, 0.42, 0.2), metal=0.9, rough=0.35, wear=0.2, dirt=0.5, grain="brushed"),
    "ceramic": dict(color=(0.62, 0.6, 0.55), metal=0.0, rough=0.42, wear=0.0, dirt=0.75, grain="cast"),
    "bore":   dict(color=(0.02, 0.02, 0.022), metal=0.2, rough=0.8, wear=0.0, dirt=0.0, grain="none"),
    "glow":   dict(color=(1, 1, 1), metal=0.0, rough=0.4, wear=0.0, dirt=0.0, grain="none"),
}


def surface_of(role):
    """Game surface a role is baked into."""
    return "glow" if role == "glow" else ROLES[role].get("surface", "body")


def superellipse(rx, ry, a, p):
    """Point at angle a (degrees from +Y toward +X); p = 2 is an ellipse, larger is boxier."""
    s, c = math.sin(math.radians(a)), math.cos(math.radians(a))
    f = lambda v: math.copysign(abs(v) ** (2.0 / p), v)
    return rx * f(s), ry * f(c)


class Kit:
    def __init__(self):
        # (verts, faces, role, bone). role may be a function of a face center, and bone a function of a vertex that
        # returns {bone: weight}, for skin and cloth that bend across joints.
        self.parts = []
        self.bone = "root"
        self.sharp = 38          # Edges above this angle stay hard; faceted armor lowers it.
        self.offset = Vector()   # Added to every part; lets a spinning group keep its own origin.

    def add(self, verts, faces, role, matrix=None, bone=None):
        verts = [Vector(v) for v in verts]
        if matrix is not None:
            verts = [matrix @ v for v in verts]
        self.parts.append(([v + self.offset for v in verts], [tuple(f) for f in faces], role, bone or self.bone))

    def _bm(self, bm, role, matrix=None, bone=None):
        bm.verts.index_update()
        self.add([v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], role, matrix, bone)
        bm.free()

    # ------------------------------------------------------------ Primitive parts

    def box(self, size, loc, role, rot=(0, 0, 0), bevel=0.004, bone=None, taper=None):
        """Chamfered box; taper=(sx, sy) scales the top face."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal(Vector((*size, 1.0))))
        if taper:
            for v in bm.verts:
                if v.co.z > 0:
                    v.co.x *= taper[0]
                    v.co.y *= taper[1]
        if bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.45), segments=1, affect="EDGES")
        self._bm(bm, role, self._place(loc, rot), bone)

    def cyl(self, r, length, loc, role, axis="y", r2=None, seg=20, rot=(0, 0, 0), bevel=0.0, bone=None):
        """Cylinder or cone centered on loc; r is the -axis end, r2 the +axis end."""
        bm = bmesh.new()
        turn = {"z": Matrix.Identity(4), "y": Matrix.Rotation(-math.pi / 2, 4, "X"),
                "x": Matrix.Rotation(math.pi / 2, 4, "Y")}[axis]
        bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2,
                              depth=length, matrix=turn)
        if bevel:
            rim = [e for e in bm.edges if any(len(f.verts) > 4 for f in e.link_faces)]
            bmesh.ops.bevel(bm, geom=rim, offset=bevel, segments=1, affect="EDGES")
        self._bm(bm, role, self._place(loc, rot), bone)

    def lathe(self, points, loc, role, axis="y", seg=24, rot=(0, 0, 0), bone=None):
        """Revolve (along, radius) points around an axis; repeat the first point at the end for a hollow ring."""
        closed = points[0] == points[-1]
        pts = points[:-1] if closed else points
        verts, faces = [], []
        for y, r in pts:
            for k in range(seg):
                a = 2 * math.pi * k / seg
                verts.append((r * math.sin(a), y, r * math.cos(a)))
        n = len(pts)
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            for k in range(seg):
                l = (k + 1) % seg
                faces.append((i * seg + k, i * seg + l, j * seg + l, j * seg + k))
        if not closed:
            faces.append(tuple(range(seg)))
            faces.append(tuple(range((n - 1) * seg, n * seg)))
        turn = {"y": Matrix.Identity(4), "z": Matrix.Rotation(math.pi / 2, 4, "X"),
                "x": Matrix.Rotation(-math.pi / 2, 4, "Z")}[axis]
        self.add(verts, faces, role, self._place(loc, rot) @ turn, bone)

    def profile(self, points, width, role, x=0.0, bevel=0.003, taper=1.0, bone=None):
        """Extrude a side silhouette of (y, z) points across x; the usual start for a gun part."""
        bm = bmesh.new()
        cy = sum(p[0] for p in points) / len(points)
        cz = sum(p[1] for p in points) / len(points)
        a = [bm.verts.new((-width / 2, y, z)) for y, z in points]
        b = [bm.verts.new((width / 2, y, z)) for y, z in points]
        bm.faces.new(a)
        bm.faces.new(b[::-1])
        for i in range(len(points)):
            j = (i + 1) % len(points)
            bm.faces.new((a[j], a[i], b[i], b[j]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if bevel:
            rim = [e for e in bm.edges if abs(e.verts[0].co.x - e.verts[1].co.x) < 1e-6]
            bmesh.ops.bevel(bm, geom=rim, offset=bevel, segments=1, affect="EDGES")
        if taper != 1.0:
            for v in bm.verts:
                if abs(v.co.x) > width * 0.49:
                    v.co.y = cy + (v.co.y - cy) * taper
                    v.co.z = cz + (v.co.z - cz) * taper
        self._bm(bm, role, Matrix.Translation((x, 0, 0)), bone)

    def tube(self, path, r, role, seg=8, bone=None, r_end=None):
        """Round tube through a list of points: hoses, wires, fingers, trigger guards."""
        pts = [Vector(p) for p in path]
        verts, faces = [], []
        side = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = d.cross(UP if abs(d.z) < 0.9 else Vector((1, 0, 0))).normalized()
            side = (side - d * side.dot(d)).normalized()
            other = d.cross(side)
            rr = r if r_end is None else r + (r_end - r) * i / (len(pts) - 1)
            for k in range(seg):
                a = 2 * math.pi * k / seg
                verts.append(p + side * math.cos(a) * rr + other * math.sin(a) * rr)
        n = len(pts)
        for i in range(n - 1):
            for k in range(seg):
                l = (k + 1) % seg
                faces.append((i * seg + k, i * seg + l, (i + 1) * seg + l, (i + 1) * seg + k))
        faces.append(tuple(range(seg)))
        faces.append(tuple(range((n - 1) * seg, n * seg)))
        self.add(verts, faces, role, bone=bone)

    def plate(self, rows, role, p=2.2, nu=4, smooth=0, frame=None, **kw):
        """Armor plate over a lofted body with its own outline; see slab() for the rest of the arguments.

        rows are (t, rx, ry, dx, dy, from, to): a body section and the angles the plate covers there, so its edges
        can taper, point or sweep. A low nu gives flat facets. smooth joins the rows by a curve in that many steps.
        """
        def row(v):
            x = v * (len(rows) - 1)
            i = min(int(x), len(rows) - 2)
            a, b, c, d = rows[max(i - 1, 0)], rows[i], rows[i + 1], rows[min(i + 2, len(rows) - 1)]
            t = x - i
            return [0.5 * (2 * q + (r - o) * t + (2 * o - 5 * q + 4 * r - s) * t * t + (3 * q - o - 3 * r + s) * t ** 3)
                    for o, q, r, s in zip(a, b, c, d)]
        grid, axis = [], []
        for t, rx, ry, dx, dy, a0, a1 in ([row(j / smooth) for j in range(smooth + 1)] if smooth else rows):
            line = [superellipse(max(rx, 1e-4), max(ry, 1e-4), a0 + (a1 - a0) * i / nu, p) for i in range(nu + 1)]
            grid.append([(x + dx, y + dy, t) for x, y in line])
            axis.append((dx, dy, t))
        return self.slab(grid, role, axis=axis, frame=frame, **kw)

    def slab(self, grid, role, axis=None, center=None, thick=0.012, chamfer=0.006, frame=None, bone=None):
        """Thick chamfered plate through a grid of points (rows of equal length).

        Outward is away from center, or from one axis point per row. Returns surface(u, v) -> (point, normal) on top
        of the plate, for trace().
        """
        frame = frame or Matrix.Identity(4)
        pos = [[Vector(q) for q in r] for r in grid]
        nu, nv = len(pos[0]) - 1, len(pos) - 1
        w = nu + 1
        outer, inner, normals = [], [], []
        for j in range(nv + 1):
            away = Vector(axis[j]) if axis else Vector(center or (0, 0, pos[j][0].z))
            for i in range(w):
                du = pos[j][min(i + 1, nu)] - pos[j][max(i - 1, 0)]
                dv = pos[min(j + 1, nv)][i] - pos[max(j - 1, 0)][i]
                n = du.cross(dv).normalized()
                q = pos[j][i]
                if n.dot(q - away) < 0:
                    n = -n
                normals.append(n)
                inner.append(q - n * 0.004)
                outer.append(q + n * thick)

        def inset(i, j):
            # The top face is inset from the rim; the slope between them is the chamfer.
            q = outer[j * w + i].copy()
            for k, last, step in ((i, nu, 1), (j, nv, w)):
                if k in (0, last):
                    d = outer[j * w + i + (step if k == 0 else -step)] - outer[j * w + i]
                    q += d.normalized() * min(chamfer, d.length * 0.4)
            return q
        top = [inset(i, j) for j in range(nv + 1) for i in range(w)]
        rim = [i for i in range(w)] + [j * w + nu for j in range(1, nv + 1)] + \
            [nv * w + i for i in range(nu - 1, -1, -1)] + [j * w for j in range(nv - 1, 0, -1)]
        verts = top + inner + [inner[i] + (outer[i] - inner[i]) * 0.6 for i in rim]
        m, e = len(top), 2 * len(top)
        faces = []
        for j in range(nv):
            for i in range(nu):
                a, b, c, d = j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i
                # Split along a fixed diagonal so surface() below matches the bent quads.
                faces += [(a, b, c), (a, c, d), (a + m, d + m, c + m, b + m)]
        for k in range(len(rim)):
            l = (k + 1) % len(rim)
            faces += [(rim[k], e + k, e + l, rim[l]), (e + k, rim[k] + m, rim[l] + m, e + l)]
        self.add(verts, faces, role, frame, bone)
        turn = frame.to_3x3()

        def surface(u, v):
            x, y = min(max(u, 0), 1) * nu, min(max(v, 0), 1) * nv
            i, j = min(int(x), nu - 1), min(int(y), nv - 1)
            s, t = x - i, y - j
            a, b, c, d = j * w + i, j * w + i + 1, (j + 1) * w + i + 1, (j + 1) * w + i
            pick = lambda q: q[a] + (q[b] - q[a]) * s + (q[c] - q[b]) * t if s >= t else q[a] + (q[d] - q[a]) * t + (q[c] - q[d]) * s
            return frame @ pick(top), (turn @ pick(normals)).normalized()
        return surface

    def trace(self, surface, path, width, role, lift=0.0018, bone=None, steps=8):
        """Thin strip along (u, v) points on a slab: seams with role "bore", light lines with "glow"."""
        line = []
        for (u0, v0), (u1, v1) in zip(path, path[1:]):
            line += [surface(u0 + (u1 - u0) * i / steps, v0 + (v1 - v0) * i / steps) for i in range(steps)]
        line.append(surface(*path[-1]))
        verts, faces = [], []
        for i, (q, n) in enumerate(line):
            d = (line[min(i + 1, len(line) - 1)][0] - line[max(i - 1, 0)][0]).normalized()
            side = d.cross(n).normalized() * width / 2
            verts += [q - side - n * 0.004, q - side + n * lift, q + side + n * lift, q + side - n * 0.004]
        for i in range(len(line) - 1):
            faces += [(i * 4 + e, i * 4 + e + 1, i * 4 + 5 + e, i * 4 + 4 + e) for e in range(3)]
        self.add(verts, faces, role, bone=bone)

    # ------------------------------------------------------------ Lofted body parts and plates

    def loft(self, rings, role, arc=None, thick=0.0, seg=18, p=2.0, frame=None, bone=None, caps=True):
        """Skin through rings of (t, rx, ry[, dx, dy]) stacked along the frame's Z axis.

        Without arc the result is a closed solid. With arc=(from, to) in degrees (0 = front, 90 = right) it is a
        plate of the given thickness that wraps only that part of the body: how all armor is made. caps=False leaves
        hidden ends open, which saves texture space.
        """
        frame = frame or Matrix.Identity(4)
        full = arc is None
        a0, a1 = (0.0, 360.0) if full else arc
        n = seg if full else max(3, round(seg * (a1 - a0) / 360.0)) + 1
        step = (a1 - a0) / (n if full else n - 1)
        verts, faces = [], []
        layers = [0.0] if full else [0.0, -thick]
        for inset in layers:
            for ring in rings:
                t, rx, ry = ring[:3]
                dx, dy = ring[3:5] if len(ring) > 3 else (0.0, 0.0)
                for k in range(n):
                    x, y = superellipse(max(rx + inset, 1e-4), max(ry + inset, 1e-4), a0 + step * k, p)
                    verts.append((x + dx, y + dy, t))
        m = len(rings)
        at = lambda layer, i, k: layer * m * n + i * n + (k % n if full else k)
        for i in range(m - 1):
            for k in range(n if full else n - 1):
                faces.append((at(0, i, k), at(0, i, k + 1), at(0, i + 1, k + 1), at(0, i + 1, k)))
                if not full:
                    faces.append((at(1, i, k), at(1, i + 1, k), at(1, i + 1, k + 1), at(1, i, k + 1)))
        if full and not caps:
            pass
        elif full:
            faces.append(tuple(at(0, 0, k) for k in range(n)))
            faces.append(tuple(at(0, m - 1, k) for k in range(n)))
        else:
            for k in range(n - 1):
                faces.append((at(0, 0, k), at(1, 0, k), at(1, 0, k + 1), at(0, 0, k + 1)))
                faces.append((at(0, m - 1, k), at(0, m - 1, k + 1), at(1, m - 1, k + 1), at(1, m - 1, k)))
            for i in range(m - 1):
                faces.append((at(0, i, 0), at(0, i + 1, 0), at(1, i + 1, 0), at(1, i, 0)))
                faces.append((at(0, i, n - 1), at(1, i, n - 1), at(1, i + 1, n - 1), at(0, i + 1, n - 1)))
        self.add(verts, faces, role, frame, bone)

    @staticmethod
    def _place(loc, rot):
        r = Matrix.Identity(4)
        for a, ax in zip(rot, "XYZ"):
            r = Matrix.Rotation(math.radians(a), 4, ax) @ r
        return Matrix.Translation(Vector(loc)) @ r

    # ------------------------------------------------------------ Joined mesh

    def build(self, name, bones=None):
        """One mesh object. Material slots are roles; vertex groups are bones."""
        parts = []
        for verts, faces, role, bone in self.parts:
            face_roles = [role(sum((verts[i] for i in f), Vector()) / len(f)) if callable(role) else role for f in faces]
            weights = [bone(v) if callable(bone) else {bone: 1.0} for v in verts]
            parts.append((verts, faces, face_roles, weights))
        roles = sorted({r for p in parts for r in p[2]})
        bones = bones or sorted({b for p in parts for w in p[3] for b in w})
        bm = bmesh.new()
        deform = bm.verts.layers.deform.verify()
        for verts, faces, face_roles, weights in parts:
            part = bmesh.new()
            vs = [part.verts.new(v) for v in verts]
            for f, role in zip(faces, face_roles):
                if len(set(f)) > 2:
                    part.faces.new([vs[i] for i in f]).material_index = roles.index(role)
            bmesh.ops.recalc_face_normals(part, faces=part.faces[:])
            base = [bm.verts.new(v.co) for v in vs]
            part.verts.index_update()
            for v, w in zip(base, weights):
                for b, amount in w.items():
                    v[deform][bones.index(b)] = amount
            for f in part.faces:
                nf = bm.faces.new([base[v.index] for v in f.verts])
                nf.material_index = f.material_index
                nf.smooth = True
            part.free()
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        for b in bones:
            ob.vertex_groups.new(name=b)
        for r in roles:
            me.materials.append(role_material(r))
        me.set_sharp_from_angle(angle=math.radians(self.sharp))
        return ob


# ---------------------------------------------------------------- Procedural materials, baked with Cycles

def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def role_material(role):
    """Procedural source material. Its nodes named OUT_a and OUT_orm feed the emission bakes."""
    name = "src_" + role
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    spec = ROLES[role]
    team = surface_of(role) == "team"
    m = bpy.data.materials.new(name)
    if m.node_tree is None:
        m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    new, link = nt.nodes.new, nt.links.new

    def math_node(op, a, b=None, c=None, clamp=False):
        n = new("ShaderNodeMath")
        n.operation = op
        n.use_clamp = clamp
        for i, v in enumerate((a, b, c)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                link(v, n.inputs[i])
        return n.outputs[0]

    def noise(scale, detail=4.0, rough=0.6, stretch=None):
        t = new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = detail
        t.inputs["Roughness"].default_value = rough
        src = coord.outputs["Object"]
        if stretch:
            mp = new("ShaderNodeMapping")
            mp.inputs["Scale"].default_value = stretch
            link(src, mp.inputs["Vector"])
            src = mp.outputs["Vector"]
        link(src, t.inputs["Vector"])
        return t.outputs[0]

    def ramp(value, lo, hi):
        r = new("ShaderNodeMapRange")
        r.interpolation_type = "SMOOTHSTEP"
        link(value, r.inputs["Value"])
        r.inputs["From Min"].default_value = lo
        r.inputs["From Max"].default_value = hi
        return r.outputs[0]

    def mix(fac, a, b):
        n = new("ShaderNodeMix")
        n.data_type = "RGBA"
        socks = [s for s in n.inputs if s.type == "RGBA"]
        link(fac, n.inputs[0]) if not isinstance(fac, (int, float)) else setattr(n.inputs[0], "default_value", fac)
        for s, v in zip(socks, (a, b)):
            if isinstance(v, tuple):
                s.default_value = tuple(srgb_to_linear(c) for c in v) + (1.0,)
            else:
                link(v, s)
        return next(s for s in n.outputs if s.type == "RGBA")

    coord = new("ShaderNodeTexCoord")
    geo = new("ShaderNodeNewGeometry")
    # Edge mask: the rounded normal leaves the surface normal near convex and concave edges.
    bev = new("ShaderNodeBevel")
    bev.samples = 8
    bev.inputs["Radius"].default_value = 0.009
    dot = new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    link(bev.outputs[0], dot.inputs[0])
    link(geo.outputs["Normal"], dot.inputs[1])
    edge = math_node("SUBTRACT", 1.0, dot.outputs["Value"], clamp=True)
    ao = new("ShaderNodeAmbientOcclusion")
    ao.samples = 16
    ao.inputs["Distance"].default_value = 0.09
    cavity = ao.outputs["AO"]
    convex = ramp(cavity, 0.55, 0.9)

    # Bare metal shows on broken-up convex edges and in a few isolated chips and scratches.
    big, fine = ramp(noise(11.0), 0.36, 0.64), ramp(noise(85.0, 8.0, 0.75), 0.36, 0.64)
    breakup = math_node("ADD", math_node("MULTIPLY", fine, 0.55), math_node("MULTIPLY", big, 0.45))
    edge_wear = math_node("MULTIPLY", ramp(math_node("ADD", math_node("MULTIPLY", edge, 3.0), breakup), 0.92, 1.12), convex)
    if "chips" in spec:                              # Clean paint: wear only on real edges, no loose specks.
        edge_wear = math_node("MULTIPLY", edge_wear, ramp(edge, 0.02, 0.1))
    chips = math_node("MULTIPLY", math_node("MULTIPLY", ramp(fine, 0.86, 0.93), ramp(big, 0.86, 0.97)), spec.get("chips", 1.0))
    scratch = math_node("MULTIPLY", ramp(noise(30.0, 2.0, 0.5, (1.0, 1.0, 16.0)), 0.64, 0.67), ramp(noise(7.0), 0.5, 0.58))
    wear = math_node("MULTIPLY", math_node("MAXIMUM", edge_wear, math_node("MAXIMUM", chips, scratch)), spec["wear"], clamp=True)

    # Dirt gathers in cavities and low on the body.
    dirt = math_node("MULTIPLY", math_node("ADD", ramp(math_node("SUBTRACT", 1.0, cavity), 0.12, 0.75),
                                            math_node("MULTIPLY", math_node("MULTIPLY", big, fine), 0.5)), spec["dirt"], clamp=True)
    tone = math_node("ADD", 0.8, math_node("MULTIPLY", ramp(noise(5.0, 6.0), 0.3, 0.7), 0.3))
    base = new("ShaderNodeVectorMath")
    base.operation = "SCALE"
    base.inputs[0].default_value = tuple(srgb_to_linear(c) for c in spec["color"])
    link(tone, base.inputs["Scale"])
    dirty = mix(math_node("MULTIPLY", dirt, 0.75), base.outputs[0],
                (0.3, 0.27, 0.24) if team else (0.075, 0.066, 0.055))
    metal_col = (0.5, 0.49, 0.47)
    color = dirty if team else mix(wear, dirty, metal_col)
    shade = new("ShaderNodeVectorMath")
    shade.operation = "SCALE"
    link(color, shade.inputs[0])
    link(math_node("ADD", 0.3, math_node("MULTIPLY", cavity, 0.7)), shade.inputs["Scale"])
    if role == "glow":
        shade.inputs[0].default_value = (1, 1, 1)
        nt.links.remove(shade.inputs[0].links[0])
        nt.links.remove(shade.inputs["Scale"].links[0])
        shade.inputs["Scale"].default_value = 1.0

    rough = math_node("ADD", math_node("ADD", spec["rough"], math_node("MULTIPLY", math_node("SUBTRACT", noise(18.0), 0.5), 0.25)),
                      math_node("MULTIPLY", dirt, 0.25), clamp=True)
    rough = math_node("ADD", math_node("MULTIPLY", rough, math_node("SUBTRACT", 1.0, wear)), math_node("MULTIPLY", wear, 0.34), clamp=True)
    metal = math_node("ADD", math_node("MULTIPLY", spec["metal"], math_node("SUBTRACT", 1.0, math_node("MULTIPLY", dirt, 0.6))),
                      math_node("MULTIPLY", wear, 0.85), clamp=True)
    pack = new("ShaderNodeCombineColor")
    for s, v in zip(pack.inputs[:3], (wear if team else 0.0, rough, metal)):
        if isinstance(v, float):
            s.default_value = v
        else:
            link(v, s)

    # Height: worn paint sits lower than intact paint; cloth and castings have their own grain.
    grain = spec["grain"]
    if grain == "weave":
        w1, w2 = new("ShaderNodeTexWave"), new("ShaderNodeTexWave")
        for w, d in ((w1, "Z"), (w2, "X")):
            w.bands_direction = d
            w.inputs["Scale"].default_value = 75.0
            w.inputs["Distortion"].default_value = 1.0
            link(coord.outputs["Object"], w.inputs["Vector"])
        height = math_node("ADD", math_node("MULTIPLY", math_node("ADD", w1.outputs[1], w2.outputs[1]), 0.35),
                           math_node("MULTIPLY", noise(14.0, 3.0, 0.5, (1, 1, 2.2)), 2.4))
        strength, dist = 0.55, 0.003
    elif grain == "cast":
        height, strength, dist = noise(260.0, 2.0), 0.3, 0.0008
    elif grain == "brushed":
        height, strength, dist = noise(60.0, 5.0, 0.7, (1, 0.12, 1)), 0.18, 0.0008
    elif grain == "paint":
        height, strength, dist = math_node("SUBTRACT", math_node("MULTIPLY", noise(45.0, 3.0), 0.3), wear), 0.7, 0.0014
    else:
        height, strength, dist = None, 0.0, 0.0
    rounded = new("ShaderNodeBevel")
    rounded.samples = 8
    rounded.inputs["Radius"].default_value = 0.0035
    normal = rounded.outputs[0]
    if height is not None:
        bump = new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = strength
        bump.inputs["Distance"].default_value = dist
        link(height, bump.inputs["Height"])
        link(rounded.outputs[0], bump.inputs["Normal"])
        normal = bump.outputs[0]

    out = new("ShaderNodeOutputMaterial")
    out.name = "OUT"
    for key, src in (("a", shade.outputs[0]), ("orm", pack.outputs[0])):
        e = new("ShaderNodeEmission")
        e.name = "OUT_" + key
        link(src, e.inputs["Color"])
    bsdf = new("ShaderNodeBsdfDiffuse")
    bsdf.name = "OUT_n"
    link(normal, bsdf.inputs["Normal"])
    target = new("ShaderNodeTexImage")
    target.name = "TARGET"
    nt.nodes.active = target
    return m


# Godot fills in the remaining settings; normal maps need their own compression.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/normal_map={normal}
mipmaps/generate=true
detect_3d/compress_to=0
"""


def write_import(png, normal):
    if not os.path.exists(png + ".import"):
        with open(png + ".import", "w", encoding="utf-8", newline="\n") as f:
            f.write(IMPORT.format(normal=1 if normal else 0))


def use_gpu():
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "METAL", "ONEAPI"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        if any(d.type == kind for d in prefs.devices):
            for d in prefs.devices:
                d.use = d.type == kind
            bpy.context.scene.cycles.device = "GPU"
            return kind
    return "CPU"


def bake(ob, tex_id, out_dir, size, draft=False):
    """Unwrap ob, bake its source materials into textures, then reduce it to the game's surfaces. draft trades
    noise for speed while modelling."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    use_gpu()
    scene.cycles.samples = 3 if draft else 10
    scene.cycles.use_denoising = False
    for o in bpy.context.selected_objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    ob.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=3.0 / size, area_weight=0.0, correct_aspect=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    # Arms hang beside the hips in the rest pose; move them away so they leave no baked shadow there.
    rest = [v.co.copy() for v in ob.data.vertices]
    arms = {g.index: -0.4 if g.name.endswith(".L") else 0.4 for g in ob.vertex_groups
            if g.name.split(".")[0] in ("upper_arm", "forearm", "hand")}
    for v in ob.data.vertices:
        v.co.x += sum(arms[g.group] * g.weight for g in v.groups if g.group in arms)
    os.makedirs(out_dir, exist_ok=True)
    mats = [m for m in ob.data.materials]
    scene.render.bake.margin = 6
    for key, kind in (("a", "EMIT"), ("orm", "EMIT"), ("n", "NORMAL")):
        img = bpy.data.images.new(f"{tex_id}_{key}", size, size, alpha=False)
        img.colorspace_settings.name = "sRGB" if key == "a" else "Non-Color"
        for m in mats:
            nt = m.node_tree
            nt.nodes["TARGET"].image = img
            nt.nodes.active = nt.nodes["TARGET"]
            nt.links.new(nt.nodes["OUT_" + key].outputs[0], nt.nodes["OUT"].inputs["Surface"])
        bpy.ops.object.bake(type=kind)
        img.filepath_raw = os.path.join(out_dir, f"{tex_id}_{key}.png")
        img.file_format = "PNG"
        img.save()
        write_import(img.filepath_raw, key == "n")
    for v, co in zip(ob.data.vertices, rest):
        v.co = co
    # Collapse the roles to the surfaces the game knows.
    names = [surface_of(m.name[4:]) for m in mats]
    surfaces = [s for s in ("body", "team", "glow") if s == "body" or s in names]
    remap = [surfaces.index(n) for n in names]
    slots = [remap[p.material_index] for p in ob.data.polygons]
    ob.data.materials.clear()
    for s in surfaces:
        ob.data.materials.append(bpy.data.materials.get(s) or bpy.data.materials.new(s))
    ob.data.polygons.foreach_set("material_index", slots)
    ob.data.update()


def triangles(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)
