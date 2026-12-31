shader_type spatial;
// Arboles: color por vertice y un vaiven con el viento. Cuanto mas alto el
// vertice, mas se mueve; el tronco queda casi quieto. Cada arbol usa su
// posicion para tener su propio ritmo, asi el bosque no se mueve en bloque.
render_mode diffuse_lambert_wrap, specular_disabled;

uniform float sway = 0.16;
uniform float wind_speed = 1.15;
uniform float rigid_height = 1.4;
uniform float sway_height = 6.5;
uniform vec2 wind_direction = vec2(0.8, 0.35);
uniform float gust_scale = 0.012;
uniform float backlight = 0.18;

// Los colores de los vertices se eligieron en sRGB; se pasan a lineal para
// que la luz los trate bien y no se vean lavados.
vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float h = clamp((VERTEX.y - rigid_height) / sway_height, 0.0, 1.4);
	float phase = origin.x * 0.11 + origin.z * 0.07;
	// Rafagas: una onda lenta que recorre la isla en la direccion del viento.
	float gust = 0.55 + 0.45 * sin(dot(origin.xz, normalize(wind_direction)) * gust_scale - TIME * 0.6);
	float bend = (sin(TIME * wind_speed + phase) * 0.6 + sin(TIME * wind_speed * 2.3 + phase * 1.7) * 0.22) * gust;
	vec3 local_wind = transpose(mat3(MODEL_MATRIX)) * vec3(wind_direction.x, 0.0, wind_direction.y);
	VERTEX += normalize(local_wind) * bend * sway * h * h;
	// Las hojas tiemblan un poco por su cuenta.
	VERTEX.y += sin(TIME * 3.1 + VERTEX.x * 2.0 + phase) * 0.02 * h;
}

void fragment() {
	vec3 base = to_linear(COLOR.rgb);
	ALBEDO = base;
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(backlight) * base;
}
