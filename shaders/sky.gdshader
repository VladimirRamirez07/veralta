shader_type sky;
// El cielo de Veralta. Un degradado que sigue la hora del dia, el disco del
// sol con su halo, la luna con su fase, estrellas que titilan y una capa de
// nubes procedurales que se mueve con el viento. DayNight alimenta los
// colores y las direcciones del sol y la luna cada cuadro.

uniform vec3 top_color : source_color = vec3(0.24, 0.45, 0.76);
uniform vec3 horizon_color : source_color = vec3(0.78, 0.83, 0.86);
uniform vec3 ground_color : source_color = vec3(0.2, 0.27, 0.32);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.86);
uniform vec3 sun_direction = vec3(0.0, 0.7, -0.7);
uniform vec3 moon_direction = vec3(0.0, -0.7, 0.7);
uniform float sun_size = 0.035;
uniform float moon_size = 0.045;
// Fase de la luna: 0 nueva, 0.5 llena, 1 nueva otra vez.
uniform float moon_phase = 0.62;
// 0 de dia, 1 de noche cerrada.
uniform float night = 0.0;
// Cercania del sol al horizonte (tonos dorados).
uniform float dusk = 0.0;
uniform float energy = 1.0;
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.46;
uniform float cloud_speed = 0.006;
uniform vec2 wind_direction = vec2(0.8, 0.35);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shadow : source_color = vec3(0.58, 0.64, 0.74);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, int octaves) {
	float total = 0.0;
	float amplitude = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < octaves; i++) {
		total += amplitude * value_noise(p);
		p = rot * p * 2.03 + vec2(17.1, 9.2);
		amplitude *= 0.5;
	}
	return total;
}

// Estrellas: una por celda de una grilla sobre la esfera, con brillo y tamano
// propios y un titileo lento.
vec3 stars(vec3 dir, float time) {
	vec3 result = vec3(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float scale = layer == 0 ? 95.0 : 170.0;
		vec3 p = dir * scale;
		vec3 cell = floor(p);
		vec3 local = fract(p) - 0.5;
		float h = hash13(cell + float(layer) * 71.0);
		float threshold = layer == 0 ? 0.93 : 0.955;
		if (h > threshold) {
			vec3 offset = vec3(hash13(cell + 1.3), hash13(cell + 2.7), hash13(cell + 4.1)) - 0.5;
			float d = length(local - offset * 0.6);
			float size = mix(0.08, 0.2, pow(hash13(cell + 8.9), 3.0)) * (layer == 0 ? 1.0 : 0.75);
			float twinkle = 0.65 + 0.35 * sin(time * mix(0.8, 2.6, hash13(cell + 5.5)) + h * 40.0);
			float brightness = smoothstep(size, 0.0, d) * twinkle;
			float temp = hash13(cell + 3.3);
			vec3 tint = temp < 0.2 ? vec3(1.0, 0.82, 0.7) : (temp > 0.85 ? vec3(0.72, 0.82, 1.0) : vec3(1.0));
			result += tint * brightness * (layer == 0 ? 2.4 : 1.2);
		}
	}
	return result;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;
	vec3 sun_dir = normalize(sun_direction);
	vec3 moon_dir = normalize(moon_direction);

	// Degradado base: cenit, horizonte y suelo lejano.
	float up = clamp(y, 0.0, 1.0);
	vec3 col = mix(horizon_color, top_color, pow(up, 0.55));
	if (y < 0.0) {
		col = mix(horizon_color, ground_color, smoothstep(0.0, 0.35, -y));
	}

	// Resplandor del atardecer hacia donde esta el sol.
	float sun_dot = dot(dir, sun_dir);
	float toward_sun = clamp(sun_dot * 0.5 + 0.5, 0.0, 1.0);
	float horizon_band = exp(-abs(y) * 5.0);
	col += vec3(1.0, 0.48, 0.22) * dusk * horizon_band * pow(toward_sun, 3.0) * 0.85;

	// Halo del sol (Mie) y disco.
	float sun_up = smoothstep(-0.12, 0.05, sun_dir.y);
	col += sun_color * pow(max(sun_dot, 0.0), 220.0) * 1.4 * sun_up;
	col += sun_color * pow(max(sun_dot, 0.0), 12.0) * 0.16 * sun_up;
	float sun_angle = acos(clamp(sun_dot, -1.0, 1.0));
	float sun_disc = smoothstep(sun_size, sun_size * 0.82, sun_angle) * sun_up;

	// Luna: disco con fase (la sombra es la misma esfera desplazada).
	float moon_up = smoothstep(-0.05, 0.08, moon_dir.y) * night;
	float moon_dot = dot(dir, moon_dir);
	float moon_angle = acos(clamp(moon_dot, -1.0, 1.0));
	float moon_disc = smoothstep(moon_size, moon_size * 0.9, moon_angle);
	vec3 moon_right = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
	vec3 moon_upv = cross(moon_right, moon_dir);
	vec2 moon_uv = vec2(dot(dir, moon_right), dot(dir, moon_upv)) / moon_size;
	float phase_shift = cos(moon_phase * TAU) * 2.0;
	float shadow = smoothstep(0.92, 1.05, length(moon_uv - vec2(phase_shift, 0.0)));
	float craters = 0.82 + 0.18 * fbm(moon_uv * 3.0 + 4.0, 3);
	vec3 moon_col = vec3(0.92, 0.94, 1.0) * craters * mix(0.08, 1.0, shadow);
	col += vec3(0.5, 0.6, 0.8) * pow(max(moon_dot, 0.0), 60.0) * 0.18 * moon_up;

	// Estrellas, ocultas por la luna y apagadas cerca del horizonte.
	if (!AT_CUBEMAP_PASS && night > 0.01) {
		float star_fade = smoothstep(0.02, 0.25, y) * night * (1.0 - moon_disc);
		col += stars(dir, TIME) * star_fade;
		// Una franja tenue de la via lactea.
		float band = exp(-pow(dot(dir, normalize(vec3(0.3, 0.2, 0.93))) * 3.2, 2.0));
		col += vec3(0.55, 0.6, 0.85) * band * fbm(dir.xz * 6.0 + dir.y * 3.0, 4) * 0.06 * star_fade;
	}

	col = mix(col, moon_col, moon_disc * moon_up);
	col = mix(col, sun_color * 6.0, sun_disc * (1.0 - night));

	// Nubes: una capa plana proyectada sobre la cupula.
	if (y > 0.0) {
		vec2 uv = dir.xz / (y + 0.12) * 1.6;
		vec2 drift = normalize(wind_direction) * TIME * cloud_speed;
		int octaves = AT_CUBEMAP_PASS ? 3 : 5;
		float base = fbm(uv * 0.9 + drift, octaves);
		float detail = fbm(uv * 3.1 + drift * 2.2, AT_CUBEMAP_PASS ? 2 : 3);
		float shape = base * 0.78 + detail * 0.22;
		float threshold = 1.0 - cloud_coverage;
		float density = smoothstep(threshold - 0.04, threshold + 0.22, shape);
		// La luz del sol atraviesa los bordes de la nube.
		float lit = smoothstep(threshold, threshold + 0.35, fbm(uv * 0.9 + drift - sun_dir.xz * 0.05, octaves));
		vec3 day_cloud = mix(cloud_light, cloud_shadow, lit * 0.75);
		vec3 dusk_cloud = mix(vec3(1.0, 0.66, 0.46), vec3(0.52, 0.38, 0.46), lit);
		vec3 night_cloud = mix(vec3(0.16, 0.19, 0.28), vec3(0.07, 0.08, 0.13), lit);
		vec3 cloud_col = mix(day_cloud, dusk_cloud, dusk);
		cloud_col = mix(cloud_col, night_cloud, night);
		// Borde plateado cuando el sol queda detras de la nube.
		cloud_col += sun_color * pow(max(sun_dot, 0.0), 8.0) * (1.0 - density) * 0.6 * (1.0 - night);
		float horizon_fade = smoothstep(0.0, 0.18, y);
		float alpha = density * horizon_fade * 0.92;
		// La luna se ve a traves de las nubes finas.
		col = mix(col, cloud_col, alpha);
	}

	COLOR = col * energy;
}
