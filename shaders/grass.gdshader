shader_type spatial;
// Matas de hierba. Cada instancia trae el color del suelo donde crece; la
// punta se aclara y se mueve con el viento. Lejos de la camara la mata se
// achica hasta desaparecer, asi el borde del campo de hierba no salta.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform float sway = 0.22;
uniform float wind_speed = 1.6;
uniform vec2 wind_direction = vec2(0.8, 0.35);
uniform float fade_start = 60.0;
uniform float fade_end = 80.0;
uniform vec3 tip_tint : source_color = vec3(1.18, 1.14, 0.82);

varying float tip;

// Los colores de los vertices se eligieron en sRGB; se pasan a lineal para
// que la luz los trate bien y no se vean lavados.
vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	tip = clamp(VERTEX.y / 0.8, 0.0, 1.0);
	float distance_to_camera = length(CAMERA_POSITION_WORLD - origin);
	float grow = 1.0 - smoothstep(fade_start, fade_end, distance_to_camera);
	VERTEX *= grow;
	float phase = origin.x * 0.31 + origin.z * 0.23;
	float gust = 0.6 + 0.4 * sin(dot(origin.xz, normalize(wind_direction)) * 0.03 - TIME * 0.9);
	float bend = (sin(TIME * wind_speed + phase) * 0.7 + sin(TIME * wind_speed * 2.7 + phase * 1.3) * 0.3) * gust;
	vec3 local_wind = transpose(mat3(MODEL_MATRIX)) * vec3(wind_direction.x, 0.0, wind_direction.y);
	VERTEX += normalize(local_wind) * bend * sway * tip * tip;
}

void fragment() {
	vec3 base = to_linear(COLOR.rgb);
	ALBEDO = mix(base * 0.62, base * tip_tint, tip);
	ROUGHNESS = 1.0;
	BACKLIGHT = base * 0.3 * tip;
	// Las caras de las hojas miran hacia arriba para que la luz no las vuelva
	// negras al verlas por detras.
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.7));
}
