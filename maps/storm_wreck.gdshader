shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Pieces of the station drifting into the eye of the storm (maps/storm_fx.gd). Tiny and dark: they give the storm its size.

uniform vec3 eye;                        // Where they all end.
uniform vec3 star;                       // Toward the star.

const vec3 DARK = vec3(0.012, 0.007, 0.007);
const vec3 LIT = vec3(0.075, 0.042, 0.034);
const float FALL = 200.0;                // Seconds from the first sight to the end.

varying flat float shade;

mat3 turn(vec3 axis, float a) {
	float s = sin(a);
	float c = cos(a);
	vec3 t = axis * (1.0 - c);
	return mat3(t.x * axis + vec3(c, axis.z * s, -axis.y * s), t.y * axis + vec3(-axis.z * s, c, axis.x * s),
			t.z * axis + vec3(axis.y * s, -axis.x * s, c));
}

void vertex() {
	// INSTANCE_CUSTOM: random start, tumbling speed, size, unused.
	vec3 start = MODEL_MATRIX[3].xyz;
	float way = fract(INSTANCE_CUSTOM.x + TIME / FALL);
	vec3 axis = normalize(start.zxy);
	mat3 spin = turn(axis, TIME * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x * TAU);
	float size = INSTANCE_CUSTOM.z * smoothstep(0.0, 0.06, way) * smoothstep(1.0, 0.75, way);
	vec3 at = mix(start, eye, way * way) + spin * VERTEX * size;
	shade = max(dot(spin * NORMAL, star), 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	ALBEDO = mix(DARK, LIT, shade);
}
