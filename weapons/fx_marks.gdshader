shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
// Bullet holes and scorch marks: darken whatever baked light is on the wall (weapons/fx_marks.gd).

uniform float now = 0.0;                  // Seconds, on the clock of INSTANCE_CUSTOM.x.
uniform float hold = 8.0;
uniform float fade = 2.0;

varying flat vec4 mark;                   // Birth, seed, 1 for a scorch mark.

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	mark = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ragged = noise(p * mix(3.0, 5.0, mark.z) + mark.y * 53.0) - 0.5;
	float dark;
	if (mark.z > 0.5) {
		float ray = noise(vec2(atan(p.y, p.x) * 4.0, mark.y * 91.0)) - 0.5;
		dark = (1.0 - smoothstep(0.15, 0.95, r + ragged * 0.35 + ray * 0.35)) * 0.95;
	} else {
		dark = (1.0 - smoothstep(0.35, 0.55, r + ragged * 0.3)) * 0.95 + (1.0 - smoothstep(0.4, 1.0, r)) * 0.4;
	}
	dark = clamp(dark, 0.0, 0.95) * (1.0 - smoothstep(0.85, 1.0, r)) * (1.0 - smoothstep(hold, hold + fade, now - mark.x));
	ALBEDO = vec3(0.012);
	ALPHA = dark;
}
