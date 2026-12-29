shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Fireball or smoke on one quad facing the camera, eaten away by noise as it ages (weapons/fx.gd).

instance uniform float age = 0.0;         // 0 at the start, 1 when gone.
instance uniform float seed = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.45, 0.2, 1.0);
instance uniform float smoke = 0.0;       // 0 fire, 1 smoke.
instance uniform float pull = 0.0;        // Meters toward the camera in depth only, so that the floor cuts off less.
instance uniform float lift = 100.0;      // Height above the wall or floor, along the node's +Y: fades out toward it.

varying float above;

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

float billow(vec2 p) {
	return 0.55 * noise(p) + 0.29 * noise(p * 2.1 + 7.3) + 0.16 * noise(p * 4.3 + 19.1);
}

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 offset = vec3(VERTEX.xy * size, 0.0);
	above = lift + dot(mat3(INV_VIEW_MATRIX) * offset, normalize(MODEL_MATRIX[1].xyz));
	VERTEX = center + offset;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	vec4 nearer = PROJECTION_MATRIX * vec4(VERTEX - normalize(center) * min(pull, length(center) * 0.5), 1.0);
	POSITION.z = nearer.z / nearer.w * POSITION.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ground = smoothstep(0.0, 0.35, above);
	float turn = seed * 6.28 + r * 0.7 * (1.0 - age);
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	float n = billow(q * mix(3.4, 2.2, age) + seed * 37.0);
	float open = 1.0 - pow(1.0 - age, 3.0);                    // Bursts open, then hangs.
	float body = mix(0.45, 0.92, open) - r + (n - 0.5) * 0.75;
	if (smoke > 0.5) {
		float a = smoothstep(0.0, 0.45, body) * smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.35, 1.0, age));
		ALBEDO = mix(vec3(0.09, 0.085, 0.08), vec3(0.30, 0.29, 0.28), n);
		ALPHA = a * 0.5 * ground;
	} else {
		float left = body - age * age * 0.95;                   // What the noise has not eaten yet.
		float heat = clamp(left * 1.7 + (1.0 - age) * 0.55 - 0.15, 0.0, 1.0);
		vec3 ember = tint.rgb * 0.35;
		vec3 fire = mix(ember, tint.rgb * 1.5, smoothstep(0.05, 0.45, heat));
		ALBEDO = mix(fire, vec3(1.9, 1.7, 1.25), smoothstep(0.5, 0.95, heat));
		ALPHA = smoothstep(0.0, 0.1, left) * (1.0 - smoothstep(0.8, 1.0, age)) * ground;
	}
}
