shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Clouds of the gas giant as one map sees them, drawn once by tools/bake_planets.gd into maps/planets/<id>.webp.
// The square covers the visible disc: right and up as the viewer sees them. There is no light in the picture;
// maps/space_sky.gdshader lights it at run time with the map's own star.
// This shader is far too slow for every frame (about 60 noise lookups per pixel), which is why it is baked.

// All angles are in radians. The red storm is at latitude -0.36, longitude 0.35.
uniform float planet_radius = 0.42;          // Angular radius. A near planet shows only a cap of its sphere.
uniform vec2 face = vec2(0.0);               // Latitude and longitude in the middle of the disc.
uniform float roll = 0.0;                    // Tilt of the bands, clockwise.
uniform float storm = 0.15;                  // 0 calm .. 1 violent: wavier bands and up to five extra vortices.
uniform float marks = 0.0;                   // Number of dark impact marks in a row, 0..8.
uniform vec2 mark = vec2(-0.17, -0.62);      // Latitude and longitude of the first mark.
uniform vec2 mark_fit = vec2(0.235, 1.0);    // Longitude between marks, and their size.

const vec3 PLANET = vec3(0.571, 0.214, 0.084);   // Linear colors: #C78052, #734733, #E6C79E, #9E4229.
const vec3 BAND = vec3(0.171, 0.064, 0.033);
const vec3 PALE = vec3(0.787, 0.571, 0.342);
const vec3 RED = vec3(0.342, 0.055, 0.022);

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 6; i++) {
		v += a * noise3(p);
		p = p * 2.03 + 7.1;
		a *= 0.5;
	}
	return v;
}

vec3 at(float lat, float lon) {
	return vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
}

// Turn the lookup point around a vortex center, more strongly near the middle.
vec3 swirl(vec3 p, vec3 c, float r, float turns) {
	vec3 o = p - c;
	o.y *= 1.7;
	float k = length(o) / r;
	if (k > 1.0) return p;
	float a = turns * (1.0 - k) * (1.0 - k);
	return normalize(p * cos(a) + cross(c, p) * sin(a) + c * dot(c, p) * (1.0 - cos(a)));
}

vec3 clouds(vec3 q) {
	vec3 red = at(-0.36, 0.35);              // The old red storm, the planet's own landmark.
	vec3 m = swirl(q, red, 0.34, 5.0);
	vec3 eye[5];
	eye[0] = at(0.30, -0.45);
	eye[1] = at(0.05, 0.75);
	eye[2] = at(0.52, 0.25);
	eye[3] = at(-0.12, -0.85);
	eye[4] = at(-0.62, -0.25);
	float eyes = 0.0;
	for (int i = 0; i < 5; i++) {            // The vortices grow one after another as the storm gets worse.
		float r = (0.20 + 0.05 * float(i % 3)) * smoothstep(float(i) * 0.16, float(i) * 0.16 + 0.35, storm);
		if (r > 0.02) {
			m = swirl(m, eye[i], r * 1.5, 6.5);
			vec3 o = q - eye[i];
			o.y *= 1.7;
			eyes = max(eyes, smoothstep(r * 0.75, r * 0.15, length(o)));
		}
	}
	float lat = asin(clamp(m.y, -1.0, 1.0));
	float warp = fbm(m * vec3(2.2, 9.0, 2.2) + 3.0) - 0.5;
	float curl = fbm(m * vec3(7.0, 22.0, 7.0) + warp * 3.0) - 0.5;
	float wob = warp * (0.16 + 0.30 * storm) + curl * (0.05 + 0.13 * storm);
	float bands = mix(sin((lat + wob) * 15.0), sin((lat + wob * 1.3) * 37.0), 0.33) * 0.5 + 0.5;
	float fine = fbm(vec3(m.x * 4.0, (lat + wob * 0.6) * 46.0, m.z * 4.0));
	vec3 c = mix(PLANET, BAND, smoothstep(0.32, 0.82, bands));
	c = mix(c, PALE, smoothstep(0.5, 0.78, fine) * (0.5 + 0.2 * storm));
	vec3 ro = q - red;
	ro.y *= 1.9;
	c = mix(c, RED, smoothstep(0.24, 0.13, length(ro) + curl * 0.06) * 0.8);
	c = mix(c, PALE * 0.95, eyes * (0.45 + curl));
	// Impact marks: a dark core, a wider smudge and a thin plume arc on one side, like comet Shoemaker-Levy 9 on Jupiter.
	for (int i = 0; i < 8; i++) {
		if (float(i) >= marks) break;
		float size = 0.085 + 0.05 * hash13(vec3(float(i), 2.0, 5.0));
		vec3 o = (q - at(mark.x + 0.03 * mark_fit.y * sin(float(i) * 2.1), mark.y + mark_fit.x * float(i))) / mark_fit.y;
		float rough = curl * 0.09 + warp * 0.05;
		float core = smoothstep(size, size * 0.55, length(o) + rough * 0.45);
		float smear = smoothstep(size * 2.0, size * 0.9, length(o * vec3(1.0, 1.2, 1.0) + vec3(-0.035, 0.035, 0.0)) + rough * 1.4);
		float far = length(o + vec3(-0.02, 0.02, 0.0)) / size;
		float side = smoothstep(-0.1, 0.8, dot(normalize(o + vec3(1e-4)), normalize(vec3(0.7, -0.7, 0.0))));
		smear = max(smear, smoothstep(0.32, 0.0, abs(far - 2.1 + curl * 0.8)) * side * 0.55);
		c *= mix(vec3(1.0), vec3(0.34, 0.27, 0.24), smear * 0.75);
		c *= mix(vec3(1.0), vec3(0.18, 0.14, 0.13), core);
	}
	return c;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	p /= max(1.0, length(p) * 1.0005);       // Outside the disc, repeat the edge so that smaller mipmaps stay clean.
	float s = sin(planet_radius);            // The planet is a sphere of radius s at distance 1.
	float z = sqrt(1.0 - dot(p, p) * s * s);
	float t = z - sqrt(max(0.0, s * s - 1.0 + z * z));       // Distance to the sphere along this line of sight.
	vec3 middle = at(face.x, face.y);
	vec3 east = vec3(cos(face.y), 0.0, -sin(face.y));
	vec3 north = cross(middle, east);
	vec3 right = east * cos(roll) + north * sin(roll);
	vec3 up = north * cos(roll) - east * sin(roll);
	vec3 q = right * p.x * t + up * p.y * t + middle * (1.0 - z * t) / s;    // Where that line meets the clouds.
	vec3 c = clamp(clouds(q), 0.0, 1.0);
	COLOR = vec4(mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)), 1.0);
}
