shader_type sky;
// Shared station sky: distant stars, the star that lights the map, and the gas giant ANVIL-7 is falling into.
// The clouds are one picture per map (maps/planets/, drawn by tools/bake_planets.sh). Only the light is computed here,
// always from star_dir, so the planet's bright side agrees with the shadows on the map. tools/mapgen.py sets everything.
// Keep TIME out of this shader: Godot would redraw the reflections every frame (lightning: maps/planet_lightning.gd).

uniform vec3 planet_dir = vec3(0.0, 0.3, -1.0);
uniform float planet_radius = 0.42;                 // Angular radius in radians.
uniform vec3 star_dir = vec3(-0.35, 0.9, -0.25);    // Toward the star: opposite to the light of the Sun node.
uniform sampler2D planet_map : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 space_top : source_color = vec3(0.012, 0.014, 0.025);
uniform vec3 space_horizon : source_color = vec3(0.04, 0.035, 0.05);
uniform bool indoors = false;                       // Metal reflects a hall instead of the black sky.
uniform vec3 hall_wall : source_color = vec3(0.26);
uniform vec3 hall_lamp : source_color = vec3(1.0);

const float RIM = 0.35;                             // Strength of the light scattered in the planet's atmosphere.

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 stars(vec3 d) {
	vec3 col = vec3(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float scale = layer == 0 ? 180.0 : 420.0;
		vec3 p = d * scale;
		vec3 cell = floor(p);
		float h = hash13(cell + float(layer) * 17.0);
		if (h > 0.985) {
			vec3 c = cell + vec3(hash13(cell + 1.3), hash13(cell + 2.7), hash13(cell + 5.1));
			float dist = length(p - c);
			float b = smoothstep(0.35, 0.0, dist) * (h - 0.985) / 0.015;
			vec3 tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.88, 0.75), hash13(cell + 9.0));
			col += tint * b * (layer == 0 ? 2.2 : 1.0);
		}
	}
	return col * 0.9;
}

// What metal reflects indoors: rows of lamp strips under a dark roof, walls and a dark floor. One picture for the whole
// map costs nothing per frame; reflection probes cost 1 ms and let the furnace shine through walls.
vec3 hall(vec3 d) {
	vec3 col = hall_wall * mix(0.25, 1.0, smoothstep(-0.5, 0.05, d.y)) * mix(1.0, 0.35, smoothstep(0.1, 0.7, d.y));
	if (d.y > 0.02) {
		vec2 p = d.xz / d.y;                        // Where the ray meets a ceiling one unit up.
		float row = abs(fract(p.x * 0.55 + 0.5) - 0.5) / 0.55;
		float strip = 1.0 - smoothstep(0.07, 0.13, row);
		float gap = smoothstep(0.12, 0.2, abs(fract(p.y * 0.3) - 0.5));
		col += hall_lamp * strip * gap * 6.0 * exp(-0.12 * length(p));
	}
	return col;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 n = normalize(planet_dir);
	vec3 l = normalize(star_dir);
	vec3 right = normalize(cross(n, vec3(0.0, 1.0, 0.0)));
	float s = sin(planet_radius);                   // The planet is a sphere of radius s at distance 1.
	// Sample outside any branch, so that the mipmap choice has no seam at the planet's edge.
	vec3 surface = texture(planet_map, vec2(dot(d, right), -dot(d, cross(right, n))) / s * 0.5 + 0.5).rgb;

	float b = dot(d, n);
	float outside = acos(clamp(b, -1.0, 1.0)) - planet_radius;       // Angle from the planet's edge.
	// Light in the atmosphere at the nearest point of the edge, stronger when the star is behind the planet.
	vec3 side = normalize(d - n * b + vec3(1e-6));
	float edge_lit = smoothstep(-0.35, 0.5, dot(side * cos(planet_radius) - n * s, l));
	float behind = smoothstep(cos(planet_radius * 1.15), cos(planet_radius * 0.75), dot(l, n));
	edge_lit = max(edge_lit, behind * (0.5 + 0.5 * dot(side, normalize(l - n * dot(l, n) + vec3(1e-5)))));
	float forward = pow(clamp(dot(d, l) * 0.5 + 0.5, 0.0, 1.0), 6.0);
	vec3 air = mix(vec3(0.95, 0.62, 0.38), vec3(1.0, 0.9, 0.78), forward) * edge_lit * RIM;

	// Space darkens overhead with faint purple-brown at the horizon to blend into fog.
	vec3 col = mix(space_horizon, space_top, smoothstep(-0.1, 0.6, d.y)) + stars(d);
	col += air * exp(-max(outside, 0.0) / (0.006 + planet_radius * 0.012)) * (0.16 + 2.0 * forward);
	if (!AT_CUBEMAP_PASS) {                         // Reflections get the star from the Sun light itself.
		float to_star = acos(clamp(dot(d, l), -1.0, 1.0));
		col += vec3(1.0, 0.9, 0.78) * (smoothstep(0.0125, 0.0105, to_star) * 6.0 + 0.5 * exp(-to_star / 0.018));
	}
	col += (hash13(d * 911.0) - 0.5) * 0.0012;      // Dither the dark gradients.

	float hit = s * s - 1.0 + b * b;
	if (hit > 0.0 && b > 0.0) {
		vec3 normal = (d * (b - sqrt(hit)) - n) / s;
		float facing = clamp(dot(normal, -d), 0.0, 1.0);            // 1 in the middle of the disc, 0 at its edge.
		float sun = dot(normal, l);
		vec3 warm = mix(vec3(1.25, 0.62, 0.38), vec3(1.0), smoothstep(0.0, 0.28, sun));     // Sunset colors.
		float lit = smoothstep(-0.06, 0.16, sun) * clamp(sun * 0.85 + 0.2, 0.0, 1.0);
		vec3 ball = surface * warm * lit * mix(0.62, 1.0, sqrt(facing)) * 1.1;
		ball += surface * 0.022 * smoothstep(0.08, -0.12, sun);     // The night side stays barely visible.
		ball += air * pow(1.0 - facing, 6.0) * (0.4 + 2.4 * forward);
		col = mix(col, ball, smoothstep(0.0, 0.0022, -outside));    // One pixel of soft edge at 1080p.
	}
	COLOR = AT_CUBEMAP_PASS && indoors ? hall(d) : col;
}
