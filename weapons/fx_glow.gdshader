shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Ball of light on a quad facing the camera: plasma bolts and the flame of a rocket (Fx.glow).

instance uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	VERTEX = center + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0);
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float core = 1.0 - smoothstep(0.16, 0.34, r);
	float halo = pow(clamp(1.0 - r, 0.0, 1.0), 2.5);
	ALBEDO = mix(tint.rgb * halo * 1.6, vec3(1.0) * 1.7, core * 0.85);
}
