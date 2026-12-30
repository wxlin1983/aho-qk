"""Scene writer for the eight station maps, used by tools/make_maps.py. MapGen collects what the game needs
around a Blender-built model (items, spawns, pads, teleporters, hazards, signs, lights, environment), checks
the layout and writes maps/<id>.tscn. Geometry and collision live in models/maps/<id>.glb.
Signs use fonts/sign_font.tres. maps/space_sky.gdshader draws the stars and the planet.
Coordinates are meters, +x east, +z south, +y up; north=-z and 32u=1 m.
"""
import json
import math
from pathlib import Path

GUIDE = (1.0, 0.89, 0.72)        # Jump-pad guide color matches maps/map_base.gd GUIDE_COLOR.


def _f(v):
    return f"{v:.4f}".rstrip("0").rstrip(".") if isinstance(v, float) else str(v)


def basis_rows(rows):
    """Convert 3x3 rows to the first nine Transform3D values in .tscn column order."""
    return ", ".join(_f(float(v)) for r in rows for v in r)


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return [[c, 0, s], [0, 1, 0], [-s, 0, c]]


def polar(r, a_deg, cx=0.0, cz=0.0):
    """Polar coordinates to (x,z), rotating from east +x toward south +z."""
    a = math.radians(a_deg)
    return cx + math.cos(a) * r, cz + math.sin(a) * r


def face_center(x, z, cx=0.0, cz=0.0):
    """Sign face_deg at (x,z) when facing (cx,cz)."""
    return math.degrees(math.atan2(cx - x, cz - z))


def sky_dir(az, el):
    """Unit vector toward a point in the sky: azimuth from north (-z) over east, then elevation, in degrees."""
    a, e = math.radians(az), math.radians(el)
    return math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)


def planet_facts(planet, sun_dir, n=60):
    """(degrees from the planet's edge to the star, share of the disc the star lights) as seen from the map; negative
    degrees mean that the planet hides the star. A near planet shows only a cap of its sphere, so a star beside it
    lights less than the usual (1 - cos) / 2."""
    c, s = sky_dir(*planet["at"]), math.sin(math.radians(planet["size"] / 2))
    k = math.sqrt(sum(v * v for v in sun_dir))
    cos = sum(-a * b / k for a, b in zip(sun_dir, c))
    sin = math.sqrt(max(0.0, 1.0 - cos * cos))
    lit = total = 0
    for i in range(n):
        for j in range(n):
            x, y = (2 * i + 1) / n - 1, (2 * j + 1) / n - 1     # The disc, with the star on the +x side.
            if x * x + y * y < 1:
                z = math.sqrt(1 - (x * x + y * y) * s * s)
                t = z - math.sqrt(max(0.0, s * s - 1 + z * z))   # Distance to the sphere along this line of sight.
                total += 1
                lit += x * t * sin + (z * t - 1) / s * cos > 0
    return math.degrees(math.acos(max(-1.0, min(1.0, cos)))) - planet["size"] / 2, lit / total


PLAYER_CLIP_LAYER = 1 << 8       # Damage.CLIP_LAYER in weapons/damage.gd.


class MapGen:
    def __init__(self, root_name):
        self.root_name = root_name
        self.decor = []          # (name, type, properties); non-colliding.
        self.signs = []          # (name, text, position, facing angle, text height, color).
        self.lightmap = None     # res:// path of baked LightmapGIData (tools/bake_lightmap.sh).
        self.theme_lights = []   # (name, position, energy, range).
        self.theme_color = (0.78, 0.31, 0.12)
        self.pads = []           # (name, position, trajectory apex).
        self.items = []          # (item_id, x, y, z)
        self.spawns = []         # ((x,y,z), (target x,z)).
        self.navlinks = []       # (start, end) links for bot upward jumps.
        self.teleporters = []    # (name, gate (x,y,z), gate yaw, exit (x,y,z), exit yaw); yaws in radians.
        self.hazards = []        # (name, kind, (x0, x1, y0, y1, z0, z1), clearance); maps/hazard.gd.
        self.player_clips = []   # (name, [(x, z), ...], y0, y1); invisible walls for players only (layouts/clips.py).
        self.stat_zones = []     # (name, (x0, x1, y0, y1, z0, z1)); read only by tools/map_stats.gd.
        self.model = None        # res:// path of a Blender-built .glb placed under Level.
        self.sun_dir = (0.35, -0.9, 0.25)          # Direction of light travel.
        self.sun_color = (1, 0.93, 0.85)
        # at: azimuth from north over east, and elevation, in degrees; size: diameter in degrees; lightning: number of
        # flashing storms on the night side. The bright side is not a setting: it follows from sun_dir.
        self.planet = dict(at=(0.0, 17.0), size=48.0, lightning=0)
        self.storm = False       # Inside the atmosphere: planet["at"] is the eye of the storm (maps/storm_sky.gdshader).
        self.planet_map = "res://maps/planets/mineshaft2.webp"      # Its clouds, drawn by tools/bake_planets.sh.
        # Use fixed ambient color rather than the black space sky to keep dark corners readable.
        self.ambient = (0.52, 0.5, 0.49)
        self.ambient_energy = 1.15
        self.indoors = True      # Metal reflects lamps and walls (maps/space_sky.gdshader); False for open decks.
        self.fog_color = (0.55, 0.5, 0.47)
        self.fog_density = 0.005
        self.script = "res://maps/map_base.gd"
        self.layout = None       # Practice levels: layout numbers handed to the root script.
        self.player = None       # Practice levels: (x, y, z) of an offline player in the scene.
        self.env_extra = []      # Extra Environment properties, e.g. ["glow_enabled = true"].

    def deco_centered(self, name, center, size, rows):
        """Rotatable box by center and size."""
        cx, cy, cz = center
        props = (f"transform = Transform3D({basis_rows(rows)}, {_f(cx)}, {_f(cy)}, {_f(cz)})\n"
                 f"size = Vector3({_f(size[0])}, {_f(size[1])}, {_f(size[2])})\n")
        self.decor.append((name, "CSGBox3D", props))

    def sign(self, name, text, pos, face_deg, height=1.2, color=(0.85, 0.84, 0.8)):
        """Wall lettering facing face_deg: 0=south +z,90=east +x,180=north,-90=west."""
        self.signs.append((name, text, pos, face_deg, height, color))

    def zone_sign(self, name, number, code, zh, en, pos, face_deg, height=3.0):
        """Zone sign uses a large code such as 01 C3, Chinese/English names, and hazard stripe per
        MAP_PLAN.md; pos centers the code on a wall facing face_deg.
        """
        x, y, z = pos
        self.sign(f"{name}A", f"{number} {code}", (x, y, z), face_deg, height)
        fx, fz = math.sin(math.radians(face_deg)), math.cos(math.radians(face_deg))   # Wall normal.
        yb = y - height * 0.62
        self.sign(f"{name}B", f"{zh} / {en}", (x, yb, z), face_deg, height * 0.4)
        # Rotate the stripe along the wall to approximately the text width.
        self.deco_centered(f"Stripe{name}", (x - fx * 0.03, yb - height * 0.35, z - fz * 0.03),
                           (height * 3.4, 0.35, 0.05), rot_y(math.radians(face_deg)))

    # ---------------------------------------------------------------- Items and spawns

    def item(self, item_id, x, y, z):
        self.items.append((item_id, x, y, z))

    def spawn(self, pos, look_at):
        self.spawns.append((pos, look_at))

    def pad(self, name, pos, apex):
        self.pads.append((name, pos, apex))

    def navlink(self, a, b):
        self.navlinks.append((a, b))

    @staticmethod
    def heading_yaw(heading_deg):
        """Godot Y rotation whose forward (-Z) points along a layout heading (degrees from +x toward +z)."""
        h = math.radians(heading_deg)
        return math.atan2(-math.cos(h), -math.sin(h))

    def teleporter(self, name, gate, enter_heading, exit_pos, exit_heading):
        """One-way teleporter (maps/teleporter.gd) in the tools/layouts TELEPORTS format: gate floor center,
        the heading a player walks into it, exit floor point and the heading they face after. The frame and
        its light pane are part of the model."""
        self.teleporters.append((name, gate, self.heading_yaw(enter_heading), exit_pos, self.heading_yaw(exit_heading)))

    def hazard(self, name, kind, box, clearance=8.0):
        """Hazard volume (maps/hazard.gd): kind 'kill' (trigger_hurt) or 'lava'; box = (x0, x1, y0, y1, z0, z1)
        as in the tools/layouts HAZARDS lists. clearance: how far spawns, items, pads and teleporters must stay
        (LEVEL_DESIGN.md: 8 m); a smaller value is a deliberate edge hazard (the dock2 chasm) and is written to the
        scene so tests/map_test.gd checks the same number."""
        assert kind in ("kill", "lava"), kind
        self.hazards.append((name, kind, box, clearance))

    def player_clip(self, name, footprint, y0, y1):
        """Upright convex prism that only players collide with (tools/layouts/clips.py)."""
        assert y1 > y0 and len(footprint) >= 3, name
        self.player_clips.append((name, footprint, y0, y1))

    def stat_zone(self, name, box):
        """Analysis box for tools/map_stats.gd (visits, time, level changes, deaths inside); no gameplay
        effect. box = (x0, x1, y0, y1, z0, z1), as in the tools/layouts STAT_ZONES lists."""
        self.stat_zones.append((name, box))

    def theme_light(self, name, pos, energy, rng, color=None):
        """Theme OmniLight3D defaults to theme_color; budget at most three static omni lights per
        map (ART_STYLE.md).
        """
        self.theme_lights.append((name, pos, energy, rng, color))

    # ---------------------------------------------------------------- Serialization

    @staticmethod
    def _yaw_basis(px, pz, tx, tz):
        """Y rotation facing (tx,tz), with character forward -z."""
        yaw = math.atan2(-(tx - px), -(tz - pz))
        return basis_rows(rot_y(yaw))

    def _sun_basis(self):
        """Lights point along local -Z, so Z=-sun_dir."""
        d = self.sun_dir
        n = math.sqrt(sum(c * c for c in d))
        z = [-c / n for c in d]
        x = [z[2], 0.0, -z[0]]                    # up × z
        xn = math.sqrt(sum(c * c for c in x))
        x = [c / xn for c in x]
        y = [z[1] * x[2] - z[2] * x[1], z[2] * x[0] - z[0] * x[2], z[0] * x[1] - z[1] * x[0]]
        return basis_rows([(x[i], y[i], z[i]) for i in range(3)])

    def check(self, players=8):
        """Report pickup/spawn spacing issues per LEVEL_DESIGN.md without blocking output; return issue count."""
        probs = []
        d = lambda a, b: math.dist(a, b)
        items = [(i, (x, y, z)) for i, x, y, z in self.items]
        sp = [p for p, _ in self.spawns]
        mega = [p for i, p in items if i == "health_mega"]
        body = [p for i, p in items if i == "armor_body"]
        weapons = [(i, p) for i, p in items if i.startswith("weapon_")]
        power = [p for i, p in items if i in ("quad", "haste", "regen", "battlesuit", "invis")]
        for a in power:
            for b in mega + body:
                if d(a, b) < 15:
                    probs.append(f"Powerup distance to Mega/red armor={d(a, b):.1f} m (requires >=15)")
        if len(sp) < players + 2:
            probs.append(f"Spawn count={len(sp)} for players={players}, required={players + 2}")
        for a in mega:
            for b in body:
                if d(a, b) < 25 or abs(a[1] - b[1]) < 1:
                    probs.append(f"Mega/red armor distance={d(a, b):.1f} m height_delta={abs(a[1] - b[1]):.1f} m (requires >=25 m and different levels)")
        for k, p in enumerate(sp):
            for q in mega + body + power:
                if d(p, q) < 10:
                    probs.append(f"Spawn {k + 1} distance to major item={d(p, q):.1f} m (requires >=10)")
            near = min((d(p, w) for _, w in weapons), default=99)
            if near > 15:
                probs.append(f"Spawn {k + 1} distance to nearest weapon={near:.1f} m (requires <=15)")
            for j in range(k):
                if d(p, sp[j]) < 8:
                    probs.append(f"Spawns {j + 1}/{k + 1} distance={d(p, sp[j]):.1f} m (requires >=8)")
        for k in range(len(items)):
            for j in range(k):
                if d(items[k][1], items[j][1]) < 2:
                    probs.append(f"Items {items[j][0]}/{items[k][0]} distance={d(items[k][1], items[j][1]):.1f} m (requires >=2)")
        counts = {}
        for w, p in weapons:
            counts[w] = counts.get(w, 0) + 1
            ammo = [q for i, q in items if i == "ammo_" + w[7:]]
            if w != "weapon_mg" and (not ammo or min(d(p, q) for q in ammo) > 8):
                probs.append(f"Weapon {w} has no ammo within 8 m")
        for w, c in counts.items():
            if c > 1:
                probs.append(f"Weapon {w} count={c}")
        # Hazards (docs/LEVEL_DESIGN.md): spawns, items, pad ends and teleporter ends >= 8 m away.
        def box_dist(p, b):
            x0, x1, y0, y1, z0, z1 = b
            return math.dist(p, (min(max(p[0], x0), x1), min(max(p[1], y0), y1), min(max(p[2], z0), z1)))
        ends = [("spawn", q) for q in sp] + [(i, q) for i, q in items] + \
               [(n, q) for n, a, apex in self.pads for q in (a, apex)] + \
               [(t[0], q) for t in self.teleporters for q in (t[1], t[3])]
        for hname, _, b, clear in self.hazards:
            for what, q in ends:
                if box_dist(q, b) < clear:
                    probs.append(f"{what} distance to hazard {hname}={box_dist(q, b):.1f} m (requires >={clear:g})")
        # Teleporters: exits >= 3 m from spawns and items (telefrag / instant pickup), gates >= 4 m from them
        # and from every exit.
        others = sp + [q for _, q in items]
        exits = [t[3] for t in self.teleporters]
        for tname, gate, _, exit_pos, _ in self.teleporters:
            near = min((d(exit_pos, q) for q in others), default=99)
            if near < 3:
                probs.append(f"Teleporter {tname} exit distance to spawn/item={near:.1f} m (requires >=3)")
            near = min((d(gate, q) for q in others + exits), default=99)
            if near < 4:
                probs.append(f"Teleporter {tname} gate distance to spawn/item/exit={near:.1f} m (requires >=4)")
        if not self.storm:
            gap, lit = planet_facts(self.planet, self.sun_dir)
            if gap < 2:
                probs.append(f"Star is {gap:.1f} deg outside the planet's edge (requires >=2, or the map would have no sunlight)")
            print(f"  Sky: planet {self.planet['size']:g} deg wide, {100 * lit:.0f}% lit, star {gap:.0f} deg from its edge")
        for p in probs:
            print("  WARNING: " + p)
        print(f"  Layout check: {'no issues' if not probs else f'{len(probs)} issues'}")
        return len(probs)

    def write(self, out_path):
        col = lambda c: f"Color({_f(float(c[0]))}, {_f(float(c[1]))}, {_f(float(c[2]))}, 1)"
        vec = lambda v: f"Vector3({_f(float(v[0]))}, {_f(float(v[1]))}, {_f(float(v[2]))})"
        out = ['[gd_scene format=3]', '',
               f'[ext_resource type="Script" path="{self.script}" id="1_base"]',
               '[ext_resource type="Script" path="res://maps/jump_pad.gd" id="2_pad"]',
               '[ext_resource type="Script" path="res://items/item.gd" id="3_item"]',
               f'[ext_resource type="Shader" path="res://maps/{'storm' if self.storm else 'space'}_sky.gdshader" id="4_sky"]',
               '[ext_resource type="SystemFont" path="res://fonts/sign_font.tres" id="5_font"]',
               *(['[ext_resource type="Script" path="res://maps/teleporter.gd" id="7_tele"]'] if self.teleporters else []),
               *(['[ext_resource type="Script" path="res://maps/hazard.gd" id="8_hazard"]'] if self.hazards else []),
               *([f'[ext_resource type="PackedScene" path="{self.model}" id="6_model"]'] if self.model else []),
               *(['[ext_resource type="PackedScene" path="res://player/player.tscn" id="10_player"]'] if self.player else []),
               *([f'[ext_resource type="LightmapGIData" path="{self.lightmap}" id="9_light"]'] if self.lightmap else []),
               f'[ext_resource type="Texture2D" path="{self.planet_map}" id="11_planet"]',
               *(['[ext_resource type="Script" path="res://maps/planet_lightning.gd" id="12_flash"]'] if self.planet.get("lightning") else []),
               *(['[ext_resource type="Script" path="res://maps/storm_fx.gd" id="13_storm"]'] if self.storm else []), '',
               '[sub_resource type="ShaderMaterial" id="sky_mat"]', 'shader = ExtResource("4_sky")',
               f'shader_parameter/planet_dir = {vec(sky_dir(*self.planet["at"]))}',
               *([] if self.storm else [f'shader_parameter/planet_radius = {_f(math.radians(self.planet["size"] / 2))}']),
               f'shader_parameter/star_dir = {vec([-c for c in self.sun_dir])}',
               'shader_parameter/planet_map = ExtResource("11_planet")',
               *(['shader_parameter/indoors = true',         # In the colors of the ambient light.
                  f'shader_parameter/hall_wall = {col([c * 0.5 for c in self.ambient])}',
                  f'shader_parameter/hall_lamp = {col([c / max(self.ambient) for c in self.ambient])}'] if self.indoors else []), '',
               '[sub_resource type="Sky" id="sky"]', 'sky_material = SubResource("sky_mat")', '',
               '[sub_resource type="Environment" id="env"]', 'background_mode = 2', 'sky = SubResource("sky")',
               f'ambient_light_source = 2', f'ambient_light_color = {col(self.ambient)}',
               f'ambient_light_energy = {_f(float(self.ambient_energy))}', 'tonemap_mode = 2',
               # Faint distance fog gives depth while preserving far-player visibility; exclude the sky to keep stars clear.
               'fog_enabled = true', f'fog_light_color = {col(self.fog_color)}',
               f'fog_density = {_f(float(self.fog_density))}', 'fog_sky_affect = 0.0', *self.env_extra, '',
               *(line for name, footprint, y0, y1 in self.player_clips for line in (
                   f'[sub_resource type="ConvexPolygonShape3D" id="clip_{name}"]',
                   'points = PackedVector3Array(' + ', '.join(
                       f'{_f(float(x))}, {_f(float(y))}, {_f(float(z))}' for y in (y0, y1) for x, z in footprint) + ')', '')),
               f'[node name="{self.root_name}" type="Node3D"]', 'script = ExtResource("1_base")',
               'palette = "station"', f'highlight_items = {"false" if self.layout else "true"}',
               *([f'layout = {json.dumps(self.layout)}'] if self.layout else []), '',
               '[node name="WorldEnvironment" type="WorldEnvironment" parent="."]', 'environment = SubResource("env")', '',
               '[node name="Sun" type="DirectionalLight3D" parent="."]',
               f'transform = Transform3D({self._sun_basis()}, 0, 20, 0)',
               f'light_color = {col(self.sun_color)}',
               'shadow_enabled = true', 'directional_shadow_mode = 0', 'directional_shadow_max_distance = 70.0', '',
               *(['[node name="PlanetLightning" type="MeshInstance3D" parent="."]', 'script = ExtResource("12_flash")',
                  f'storms = {self.planet["lightning"]}', ''] if self.planet.get("lightning") else []),
               *(['[node name="StormFx" type="Node3D" parent="."]', 'script = ExtResource("13_storm")', ''] if self.storm else []),
               '[node name="Level" type="Node3D" parent="."]', '']
        if self.model:
            # Imported visual meshes plus -convcolonly StaticBody3D colliders (bots/bot_nav.gd reads both).
            out += ['[node name="Model" parent="Level" instance=ExtResource("6_model")]', '']
        if self.decor:
            # One non-colliding CSG root combines Decor into a few meshes per material.
            out += ['[node name="Decor" type="CSGCombiner3D" parent="."]', '']
            for name, typ, props in self.decor:
                out += [f'[node name="{name}" type="{typ}" parent="Decor"]', props]
        if self.navlinks:
            # Authored upward bot links; see maps/map_list.gd.
            out += ['[node name="NavLinks" type="Node3D" parent="."]', '']
            for i, (a, b) in enumerate(self.navlinks):
                out += [f'[node name="Link{i}" type="Marker3D" parent="NavLinks"]',
                        f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {_f(float(a[0]))}, {_f(float(a[1]))}, {_f(float(a[2]))})', '',
                        f'[node name="End" type="Marker3D" parent="NavLinks/Link{i}"]',
                        f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {_f(float(b[0] - a[0]))}, {_f(float(b[1] - a[1]))}, {_f(float(b[2] - a[2]))})', '']
        if self.signs:
            out += ['[node name="Signs" type="Node3D" parent="."]', '']
            for name, text, (x, y, z), face, h, c in self.signs:
                # Label3D faces +z; at font_size=128, glyph height is approximately 128*pixel_size.
                out += [f'[node name="{name}" type="Label3D" parent="Signs"]',
                        f'transform = Transform3D({basis_rows(rot_y(math.radians(face)))}, {_f(float(x))}, {_f(float(y))}, {_f(float(z))})',
                        f'pixel_size = {_f(h / 128.0)}', f'shaded = {"false" if self.layout else "true"}', 'alpha_cut = 1',    # Practice signs must read at a glance.
                        f'modulate = {col(c)}', f'text = "{text}"', 'font = ExtResource("5_font")',
                        'font_size = 128', 'outline_size = 0', '']
        if self.lightmap:
            out += ['[node name="Lightmap" type="LightmapGI" parent="."]', 'light_data = ExtResource("9_light")', '']
        out += ['[node name="ThemeLights" type="Node3D" parent="."]', '']
        for name, (x, y, z), energy, rng, c in self.theme_lights:
            out += [f'[node name="{name}" type="OmniLight3D" parent="ThemeLights"]',
                    f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {_f(x)}, {_f(y)}, {_f(z)})',
                    f'light_color = {col(c or self.theme_color)}',
                    f'light_energy = {_f(float(energy))}', f'omni_range = {_f(float(rng))}', '']
        out += ['[node name="JumpPads" type="Node3D" parent="."]', '']
        for name, (x, y, z), apex in self.pads:
            out += [f'[node name="{name}" type="Area3D" parent="JumpPads"]',
                    f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {_f(x)}, {_f(y)}, {_f(z)})',
                    'script = ExtResource("2_pad")', f'apex = {vec(apex)}', f'color = {col(GUIDE)}', '']
        if self.teleporters:
            out += ['[node name="Teleporters" type="Node3D" parent="."]', '']
            for name, (x, y, z), yaw, ex, eyaw in self.teleporters:
                out += [f'[node name="{name}" type="Area3D" parent="Teleporters"]',
                        f'transform = Transform3D({basis_rows(rot_y(yaw))}, {_f(x)}, {_f(y)}, {_f(z)})',
                        'script = ExtResource("7_tele")', f'destination = {vec(ex)}', f'exit_yaw = {_f(eyaw)}',
                        'draw_field = false', '']
        if self.hazards:
            out += ['[node name="Hazards" type="Node3D" parent="."]', '']
            for name, kind, (x0, x1, y0, y1, z0, z1), clear in self.hazards:
                out += [f'[node name="{name}" type="Area3D" parent="Hazards"]',
                        f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {_f((x0 + x1) / 2)}, {_f((y0 + y1) / 2)}, {_f((z0 + z1) / 2)})',
                        'script = ExtResource("8_hazard")', f'kind = "{kind}"', f'size = {vec((x1 - x0, y1 - y0, z1 - z0))}',
                        *([f'metadata/clearance = {_f(clear)}'] if clear != 8.0 else []), '']
        if self.player_clips:
            out += ['[node name="PlayerClips" type="StaticBody3D" parent="."]',
                    f'collision_layer = {PLAYER_CLIP_LAYER}', 'collision_mask = 0', '']
            for name, *_ in self.player_clips:
                out += [f'[node name="{name}" type="CollisionShape3D" parent="PlayerClips"]',
                        f'shape = SubResource("clip_{name}")', '']
        if self.stat_zones:
            out += ['[node name="StatZones" type="Node3D" parent="."]', '']
            for name, (x0, x1, y0, y1, z0, z1) in self.stat_zones:
                out += [f'[node name="{name}" type="Marker3D" parent="StatZones"]',
                        f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {_f((x0 + x1) / 2)}, {_f((y0 + y1) / 2)}, {_f((z0 + z1) / 2)})',
                        f'metadata/size = {vec((x1 - x0, y1 - y0, z1 - z0))}', '']
        out += ['[node name="SpawnPoints" type="Node3D" parent="."]', '']
        for i, ((x, y, z), (tx, tz)) in enumerate(self.spawns):
            out += [f'[node name="Spawn{i + 1}" type="Marker3D" parent="SpawnPoints"]',
                    f'transform = Transform3D({self._yaw_basis(x, z, tx, tz)}, {_f(x)}, {_f(y + 0.1)}, {_f(z)})', '']
        out += ['[node name="Items" type="Node3D" parent="."]', '']
        count = {}
        for item_id, x, y, z in self.items:
            count[item_id] = count.get(item_id, 0) + 1
            out += [f'[node name="{item_id}_{count[item_id]}" type="Node3D" parent="Items"]',
                    f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {_f(x)}, {_f(y)}, {_f(z)})',
                    'script = ExtResource("3_item")', f'item_id = "{item_id}"', '']
        if self.player:
            out += ['[node name="Player" parent="." instance=ExtResource("10_player")]',
                    f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {vec(self.player)[8:-1]})', '']
        out_path = Path(out_path)
        out_path.parent.mkdir(exist_ok=True)
        out_path.write_text("\n".join(out), encoding="utf-8", newline="\n")
        print(f"{out_path}: decor={len(self.decor)} signs={len(self.signs)} "
              f"pads={len(self.pads)} teleporters={len(self.teleporters)} hazards={len(self.hazards)} "
              f"spawns={len(self.spawns)} items={len(self.items)}")
