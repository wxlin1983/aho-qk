shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The sky of descent (maps/planets/descent.webp), drawn once by tools/bake_planets.sh: a sea of clouds with a giant
// storm tilted toward the ship and a glowing eye. The game only shows the picture (maps/storm_sky.gdshader).
// Units are about a kilometer, with the ship at the origin; +x is the bow.

uniform vec4 tile = vec4(0.0, 0.0, 1.0, 1.0);        // Part of the picture this draw covers: offset, size.
uniform vec3 star_dir = vec3(0.35, 0.55, -0.75);     // Toward the star.
uniform vec3 eye_pos = vec3(9.0, 5.41, 0.0);         // Center of the storm.
uniform float eye_size = 2.3;                         // Width of the eye.
uniform float tilt = 0.86;                           // Storm disc against the horizon, radians.
uniform vec3 cloud_dark = vec3(0.022, 0.007, 0.007);
uniform vec3 cloud_lit = vec3(0.34, 0.095, 0.045);
uniform vec3 haze_dark = vec3(0.040, 0.014, 0.012);
uniform vec3 haze_lit = vec3(0.15, 0.045, 0.026);
uniform vec3 core = vec3(2.0, 0.52, 0.10);           // Furnace light in the eye, and on the clouds around it.
uniform vec3 core_rim = vec3(0.70, 0.08, 0.015);

const float RANGE = 2.0;                             // Same as in maps/storm_sky.gdshader.

const float DECK = -1.9;                             // Height of the cloud sea around the storm.
const int TOWERS = 7;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 near = vec4(hash13(i), hash13(i + vec3(1, 0, 0)), hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)));
	vec4 far = vec4(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)));
	vec4 e = mix(near, far, f.z);
	return mix(mix(e.x, e.y, f.x), mix(e.z, e.w, f.x), f.y);
}

float fbm(vec3 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		v += a * noise(p);
		p = p * 2.03 + 7.1;
		a *= 0.5;
	}
	return v;
}

// Coordinates on the tilted storm disc: x and z along it, y above it.
vec3 to_disc(vec3 p) {
	vec3 q = p - eye_pos;
	float s = sin(tilt);
	float c = cos(tilt);
	return vec3(q.x * c + q.y * s, -q.x * s + q.y * c, q.z);
}

// Above 0 inside a cloud.
float density(vec3 p, int octaves) {
	vec3 q = to_disc(p);
	float r = length(q.xz);
	float turn = 2.4 * log(r + 0.6);                 // Winds the noise into spiral bands.
	vec3 w = vec3(q.x * cos(turn) - q.z * sin(turn), q.y, q.x * sin(turn) + q.z * cos(turn));
	float e = r / eye_size;
	float storm = -q.y - 5.5 * exp(-e * e / 5.0);    // The pit of the eye,
	storm += 0.9 * exp(-pow(e - 3.6, 2.0) * 0.6);    // the wall around it,
	storm += 0.55 * sin(atan(w.z, w.x) * 3.0) * smoothstep(1.0, 4.0, e);      // three arms,
	storm -= 0.07 * pow(max(r - 12.0, 0.0), 2.0);    // and an edge that bends away.

	float tower = 0.0;
	for (int i = 0; i < TOWERS; i++) {               // Thunderheads all around, except in front of the storm.
		float n = float(i + 1);
		float a = n * 0.698 + 0.45;
		vec2 at = vec2(cos(a), sin(a)) * (9.0 + 5.0 * hash13(vec3(n, 2.0, 5.0)));
		float wide = 1.7 + hash13(vec3(n, 3.0, 3.0)) + 0.9 * smoothstep(0.5, 4.0, p.y);
		tower = max(tower, (3.0 + 4.5 * hash13(vec3(n, 7.0, 1.0))) * exp(-pow(distance(p.xz, at) / wide, 2.0)));
	}
	float sea = DECK + tower - p.y;

	float d = max(storm, sea) + 0.25 * exp(-abs(storm - sea));
	if (d < -2.2) {                                  // Too far away for the noise to matter.
		return d + 0.6;
	}
	float m = smoothstep(-0.8, 0.8, storm - sea);
	float n = 0.0;
	if (m < 1.0) {
		n += (1.0 - m) * fbm(p * 0.9 + 3.0, octaves);
	}
	if (m > 0.0) {
		n += m * fbm(w * 0.95 + 20.0, octaves);
	}
	return d + (n - 0.5) * 3.4;
}

vec3 linear_to_srgb(vec3 c) {
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

void fragment() {
	vec2 at = tile.xy + UV * tile.zw;                // Longitude (north in the middle) and angle from the zenith.
	float lon = (at.x - 0.5) * TAU;
	float zenith = at.y * PI;
	vec3 d = vec3(sin(lon) * sin(zenith), cos(zenith), -cos(lon) * sin(zenith));
	vec3 l = normalize(star_dir);
	vec3 haze = mix(haze_dark, haze_lit, pow(dot(d, l) * 0.5 + 0.5, 3.0));

	// High overcast.
	vec3 back = mix(haze, haze * 0.22, smoothstep(0.0, 0.75, d.y));
	if (d.y > 0.0) {
		vec2 p = d.xz / (d.y + 0.12) * vec2(1.04, 2.21) + 30.0;
		float veil = fbm(vec3(p, 4.0), 6);
		back = mix(back, haze * (0.25 + 1.5 * veil * veil), smoothstep(0.35, 0.7, veil) * 0.75);
	}

	// March through the clouds, front to back.
	vec3 sum = vec3(0.0);
	float through = 1.0;
	float t = 0.7 + 0.1 * hash13(d * 911.0);
	for (int i = 0; i < 220 && t < 48.0 && through > 0.01; i++) {
		vec3 p = d * t;
		float k = density(p, 6);
		float dt = 0.024 + t * 0.009;
		if (k <= 0.0) {
			t += max(dt, -k * 0.45);
			continue;
		}
		float a = 1.0 - exp(-k * 3.2 * dt / (0.12 + t * 0.02));
		float lit = clamp(0.42 + (k - density(p + l * 0.55, 4)) * 0.75, 0.0, 1.0);     // Thinner toward the star: lit.
		lit *= mix(0.45, 1.0, smoothstep(-3.0, -0.6, p.y));
		lit *= mix(0.62, 1.0, smoothstep(-0.2, 0.6, d.x));      // Dim beside and behind the ship, where players stand out against it.
		lit *= mix(1.0, 0.72, smoothstep(0.35, 0.8, d.z));
		lit *= mix(0.68, 1.0, smoothstep(0.02, 0.24, d.y));     // Same reason: players on the deck are seen against the horizon.
		vec3 q = to_disc(p);
		float r = length(q.xz) / eye_size;
		float pit = exp(-r * r / 3.2) * smoothstep(0.5, -3.5, q.y);
		float rim = exp(-r / 2.6) * smoothstep(1.5, -1.5, q.y);
		vec3 c = mix(cloud_dark, cloud_lit, lit * lit * lit) * (1.0 - 0.85 * pit);
		float glow = mix(0.2, 1.0, smoothstep(0.06, 0.36, d.y));  // And again: an orange player would vanish in the glow.
		c += core * pit * (0.55 + 0.9 * lit) * glow + core_rim * rim * (1.0 - lit);
		c = mix(c, haze, (1.0 - exp(-max(t - 4.0, 0.0) * 0.022)) * (1.0 - 0.9 * max(pit, rim * 0.7)));
		sum += through * a * c;
		through *= 1.0 - a;
		t += dt;
	}
	sum += through * back;
	vec3 stored = linear_to_srgb(clamp(sum / RANGE, 0.0, 1.0));
	COLOR = vec4(stored + (hash13(vec3(at * 4096.0, 1.0)) - 0.5) / 255.0, 1.0);        // Dither the dark gradients.
}
