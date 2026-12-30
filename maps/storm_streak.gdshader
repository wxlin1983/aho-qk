shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Shreds of cloud rushing up past the ship (maps/storm_fx.gd): the only thing that says how fast it falls.

const vec3 TINT = vec3(0.13, 0.05, 0.034);
const float HEIGHT = 150.0;              // Each shred climbs this far, then starts again below.
const float SPEED = 34.0;                // Meters per second.

varying flat float strength;

void vertex() {
	// INSTANCE_CUSTOM: random start, length, width, strength.
	vec3 at = MODEL_MATRIX[3].xyz;
	float climb = fract(INSTANCE_CUSTOM.x + TIME * SPEED * (0.8 + 0.4 * INSTANCE_CUSTOM.w) / HEIGHT);
	at.y += (climb - 0.5) * HEIGHT;
	vec3 to_camera = CAMERA_POSITION_WORLD - at;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_camera));
	at += side * VERTEX.x * INSTANCE_CUSTOM.z + vec3(0.0, VERTEX.y * INSTANCE_CUSTOM.y, 0.0);
	strength = (0.10 + 0.16 * INSTANCE_CUSTOM.w) * smoothstep(0.0, 0.2, climb) * smoothstep(1.0, 0.8, climb);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float soft = (1.0 - p.x * p.x) * (1.0 - p.y * p.y);
	ALBEDO = TINT;
	ALPHA = strength * soft * soft;
}
