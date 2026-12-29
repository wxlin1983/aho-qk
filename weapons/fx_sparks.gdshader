shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, world_vertex_coords;
// A burst of glowing streaks in one draw call. Each quad carries its own direction and speed in CUSTOM0 (fx.gd builds
// the mesh); this shader flies it, so a burst costs the CPU nothing but its age.

instance uniform float age = 0.0;         // Seconds.
instance uniform float life = 0.4;        // Seconds until the last one is out.
instance uniform float width = 0.012;     // Half width in meters.
instance uniform vec4 tint : source_color = vec4(1.0);

const float GRAVITY = 14.0;
const float DRAG = 3.0;

varying float glow;

void vertex() {
	vec3 v = mat3(MODEL_MATRIX) * CUSTOM0.xyz;             // The node's scale is the speed of the burst.
	float slow = exp(-DRAG * age);
	vec3 at = MODEL_MATRIX[3].xyz + v * (1.0 - slow) / DRAG + vec3(0.0, -0.5 * GRAVITY * age * age, 0.0);
	vec3 now = v * slow + vec3(0.0, -GRAVITY * age, 0.0);
	float mine = life * CUSTOM0.w;                          // Each one burns out at its own time.
	glow = clamp(1.0 - age / mine, 0.0, 1.0);
	vec3 along = normalize(now + vec3(0.0, 0.0001, 0.0));
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - at) + vec3(0.00001));
	float len = clamp(length(now) * 0.022, 0.02, 0.5);
	float wide = max(width, distance(CAMERA_POSITION_WORLD, at) * 0.0011);       // At least a pixel or so far away.
	VERTEX = at + (side * (UV.x * 2.0 - 1.0) * wide - along * UV.y * len) * step(0.001, glow);
}

void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	float fade = glow * edge * (1.0 - UV.y);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.95, 0.8), glow * 0.6) * fade * 2.2;
}
