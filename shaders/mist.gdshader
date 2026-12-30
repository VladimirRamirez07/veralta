shader_type fog;
// La bruma de Veralta. Cubre de noche lo que no esta en el mapa de Lia: la
// densidad sale de la mascara del mapa (blanco = dibujado = sin bruma), se
// pega al suelo usando el mapa de alturas y se aparta alrededor de la
// linterna y de los faroles.

uniform sampler2D reveal_mask : filter_linear;
uniform sampler2D height_map : filter_linear;
uniform float island_size = 1200.0;
uniform float night = 0.0;
uniform float max_density = 0.09;
uniform float mist_height = 7.0;
uniform vec3 albedo : source_color = vec3(0.68, 0.74, 0.86);
uniform vec3 lantern_position = vec3(0.0, -1000.0, 0.0);
uniform float lantern_radius = 0.0;
uniform vec4 lamps[24];
uniform int lamp_count = 0;
uniform vec4 cleared[4];
uniform int cleared_count = 0;
uniform float time_offset = 0.0;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// Ruido de valor 3D barato para que la bruma no sea una pared uniforme.
float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void fog() {
	vec3 wp = WORLD_POSITION;
	vec2 uv = wp.xz / island_size + 0.5;
	float drawn = texture(reveal_mask, uv).r;
	float ground = max(texture(height_map, uv).r, 0.0);
	float above = wp.y - ground;
	float near_ground = 1.0 - smoothstep(0.0, mist_height, above);
	float density = night * (1.0 - smoothstep(0.3, 0.75, drawn)) * near_ground;
	density *= 0.55 + 0.45 * noise(wp * 0.12 + vec3(time_offset * 0.6, 0.0, time_offset * 0.25));
	density *= smoothstep(lantern_radius * 0.55, lantern_radius, distance(wp, lantern_position));
	for (int i = 0; i < lamp_count; i++) {
		density *= smoothstep(lamps[i].w * 0.5, lamps[i].w, distance(wp, lamps[i].xyz));
	}
	for (int i = 0; i < cleared_count; i++) {
		density *= smoothstep(cleared[i].w * 0.85, cleared[i].w, distance(wp.xz, cleared[i].xz));
	}
	DENSITY = density * max_density;
	ALBEDO = albedo;
}
