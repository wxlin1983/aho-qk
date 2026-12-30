shader_type sky;
// Inside the gas giant's atmosphere (descent): one picture of the whole sky, drawn by tools/bake_planets.sh from
// tools/storm_surface.gdshader. Drawing those clouds live would cost far too much. tools/mapgen.py sets everything.
// Keep TIME out of this shader: Godot would redraw the reflections every frame (what moves: maps/storm_fx.gd).

uniform sampler2D planet_map : source_color, filter_linear_mipmap, repeat_enable;    // Longitude across, north in the middle.
uniform vec3 planet_dir = vec3(1.0, 0.0, 0.0);      // Toward the eye of the storm, for maps/storm_fx.gd.
uniform vec3 star_dir = vec3(0.35, 0.55, -0.75);    // Toward the star behind the clouds: opposite to the Sun node's light.

const float RANGE = 2.0;                            // Brightest value in the picture; same as in storm_surface.gdshader.

void sky() {
	vec2 uv = vec2(atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5, acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI);
	// A fixed mipmap: an automatic one draws a line where the longitude jumps from 1 to 0.
	COLOR = textureLod(planet_map, uv, AT_CUBEMAP_PASS ? 3.0 : 0.0).rgb * RANGE;
}
