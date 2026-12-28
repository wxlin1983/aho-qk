shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// One flashing storm per quad on the planet's night side (maps/planet_lightning.gd builds the quads).

const vec3 TINT = vec3(0.60, 0.68, 1.0);
const float STRENGTH = 0.6;              // Stays below the sunlit clouds: a backdrop must not draw the eye.

varying flat float flash;
varying flat float seed;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	// Each storm has its own period of 5 to 11 s and stays dark in some of them.
	seed = COLOR.r;
	float period = mix(5.0, 11.0, seed);
	float turn = TIME / period + seed * 19.0;
	float t = fract(turn) * period;
	// Two strokes that fade out within half a second. No more than that: flicker is tiring, and harmful to some people.
	flash = exp(-t * 9.0) + 0.7 * step(0.2, t) * exp(-(t - 0.2) * 7.0);
	flash *= smoothstep(0.25, 0.9, hash(vec2(floor(turn), seed * 91.0)));
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = 0.0;                    // The far plane, like the sky.
	if (flash < 0.004) POSITION = vec4(0.0, 0.0, -1.0, 1.0);      // Dark storms cost no pixels.
}

void fragment() {
	// Clouds lit from inside: blotchy, fading out before the edge of the quad.
	float cloud = 0.0;
	float a = 0.5;
	vec2 p = UV * vec2(4.0, 2.7) + seed * 57.0;
	for (int i = 0; i < 4; i++) {
		cloud += a * noise(p);
		p = p * 2.1 + 5.3;
		a *= 0.5;
	}
	float glow = max(0.0, exp(-4.5 * dot(UV, UV)) - 0.011);
	ALBEDO = TINT * glow * (0.2 + 1.2 * smoothstep(0.25, 0.9, cloud)) * flash * STRENGTH;
}
