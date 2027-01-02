shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Running water of the hydroponics farm: ripples drift north along channel and tunnel to the pumps and fall on
// vertical faces. tools/map_import.gd puts it on the material "water".

uniform vec4 color : source_color = vec4(0.16, 0.27, 0.29, 0.72);
uniform vec4 foam : source_color = vec4(0.62, 0.72, 0.72, 0.85);
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 at;
varying vec3 face;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(face);
	float fall = smoothstep(0.5, 0.8, 1.0 - abs(n.y));
	// Along the flow (y) and across it (x), in meters. Falling water is stretched along its way.
	vec2 level = vec2(at.x, -at.z);
	vec2 drop = vec2(abs(n.x) > abs(n.z) ? at.z : at.x, at.y * 0.3);
	vec2 p = mix(level, drop, fall);
	float speed = mix(0.35, -1.1, fall);
	vec2 a = texture(ripples, p * 0.22 - vec2(0.02, speed) * TIME * 0.22).xy * 2.0 - 1.0;
	vec2 b = texture(ripples, p * 0.5 + vec2(0.37 + 0.015 * TIME, -speed * 0.7 * TIME)).xy * 2.0 - 1.0;
	vec2 slope = a + 0.6 * b;
	// Tilt the face in the directions of p; world to view space.
	vec3 across = fall > 0.5 && abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 along = fall > 0.5 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, -1.0);
	vec3 tilted = normalize(n + (across * slope.x + along * slope.y) * mix(0.14, 0.4, fall));
	NORMAL = normalize((VIEW_MATRIX * vec4(tilted, 0.0)).xyz);
	float crest = smoothstep(0.35, 0.95, length(slope)) * mix(0.05, 0.6, fall);
	vec4 c = mix(color, foam, crest);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ROUGHNESS = mix(0.12, 0.4, crest);
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
