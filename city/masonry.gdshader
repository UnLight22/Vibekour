shader_type spatial;
render_mode cull_back;

// Proceduralne cegły, bruk i dachówki w przestrzeni świata (bez tekstur i UV).
uniform vec2 tile_size = vec2(0.9, 0.45);
uniform float mortar = 0.07;
uniform float mortar_shade = 0.62;
uniform float variation = 0.22;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.92;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec2 uv = world_pos.xz;
	if (abs(n.y) < 0.95) {
		vec3 tangent = normalize(cross(vec3(0.0, 1.0, 0.0), n));
		uv = vec2(dot(world_pos, tangent), world_pos.y);
	}
	vec2 p = uv / tile_size;
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 cell = floor(p);
	vec2 f = fract(p) * tile_size;
	float line = 1.0 - step(mortar, f.x) * step(mortar, f.y);
	float shade = 1.0 - variation * 0.5 + variation * hash(cell);
	shade = mix(shade, mortar_shade, line);
	// Z daleka wzór zanika, żeby nie migotał.
	float footprint = max(fwidth(p.x), fwidth(p.y));
	shade = mix(shade, 0.95, smoothstep(0.25, 0.8, footprint));
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * shade;
	ROUGHNESS = roughness_value;
}
