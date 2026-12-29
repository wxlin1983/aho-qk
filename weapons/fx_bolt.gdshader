shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, world_vertex_coords;
// Lightning and rail trails on one ribbon that turns toward the camera (Fx.make_line). The arcs and the spiral are drawn
// on it here, so a trail across the whole map is as cheap as a short one.

instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float rail = 0.0;        // 0 lightning, 1 rail: a straight core with a spiral around it.
instance uniform float age = 0.0;         // 0..1 for trails that fade; lightning stays at 0.
instance uniform float seed = 0.0;

const float HALF = 0.2;                   // Half width of the ribbon in meters.

varying float along;                      // Meters from the start.
varying float left_over;                  // Meters to the end.

float hash(float n) {
	return fract(sin(n * 127.1 + seed * 311.7) * 43758.5453);
}

float wander(float x) {
	float i = floor(x);
	return mix(hash(i), hash(i + 1.0), smoothstep(0.0, 1.0, x - i)) * 2.0 - 1.0;
}

// How bright a thin line at offset c is at x; both in meters across the ribbon.
float line(float x, float c, float w) {
	float d = abs(x - c) / w;
	return exp(-d * d);
}

void vertex() {
	vec3 span = -MODEL_MATRIX[2].xyz;                       // The mesh runs from 0 to 1 along -Z, scaled to the length.
	float len = length(span);
	vec3 at = MODEL_MATRIX[3].xyz + span * UV.y;
	vec3 side = normalize(cross(span, CAMERA_POSITION_WORLD - at) + vec3(0.0, 0.00001, 0.0));
	VERTEX = at + side * (UV.x * 2.0 - 1.0) * HALF
			* clamp(distance(CAMERA_POSITION_WORLD, at) * 0.3, 0.1, 1.0);      // Narrow at the own gun: it is next to the eye.
	along = len * UV.y;
	left_over = len - along;
}

void fragment() {
	float x = (UV.x * 2.0 - 1.0) * HALF;
	float px = max(fwidth(x), 0.0005);                      // Never thinner than a pixel, or it flickers far away.
	float glow;
	float white;
	if (rail > 0.5) {
		float turn = along * 11.0 + seed * 6.28;
		float open = 0.035 + 0.075 * sqrt(age);                // The spiral opens while it fades.
		float front = 0.45 + 0.55 * cos(turn);                 // Its near side is brighter than its far side.
		float coil = line(x, sin(turn) * open, max(0.009, px)) * (0.35 + 0.65 * front) * smoothstep(0.2, 1.2, along);
		float core = line(x, 0.0, max(0.011, px)) * pow(1.0 - age, 3.0);
		float halo = line(x, 0.0, 0.05) * 0.3 * (1.0 - age);
		glow = (coil * 0.9 + halo) * (1.0 - age) + core;
		white = core * 0.8;
	} else {
		float tick = floor(TIME * 40.0);                      // A new shape 40 times a second.
		float calm = smoothstep(0.0, 0.8, along) * smoothstep(0.0, 0.25, left_over);     // Pinned at both ends.
		float bend = (wander(along * 1.7 + tick * 7.0) * 0.07 + wander(along * 6.0 + tick * 13.0) * 0.03) * calm;
		float branch = bend + (wander(along * 3.1 + tick * 31.0) * 0.12 + wander(along * 11.0 + tick * 17.0) * 0.02) * calm;
		float core = line(x, bend, max(0.010, px));
		float twig = line(x, branch, max(0.005, px)) * step(0.45, hash(floor(along * 1.3) + tick * 3.0));
		glow = core + twig * 0.7 + line(x, bend * 0.5, 0.065) * 0.4;
		white = core * 0.85;
	}
	ALBEDO = mix(tint.rgb, vec3(1.0), clamp(white, 0.0, 1.0)) * glow * 1.7 * (1.0 - smoothstep(0.8, 1.0, abs(x) / HALF));
}
