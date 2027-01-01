shader_type spatial;
// Vidrio de las ventanas. De dia refleja el cielo; de noche, cuando hay gente
// en casa, brilla con luz calida de vela, con cortinas a los lados y la
// sombra de los muebles de adentro. "lit" va de 0 (apagada) a 1 (encendida)
// y lo maneja VillageLife por casa.

instance uniform float lit : hint_range(0.0, 1.0) = 0.0;
instance uniform float seed = 0.0;
uniform vec3 warm : source_color = vec3(1.0, 0.68, 0.34);
uniform vec3 curtain : source_color = vec3(0.78, 0.36, 0.28);
uniform float glow = 3.2;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	vec2 uv = UV;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	// Reflejo de dia: cielo frio con un brillo diagonal.
	float sheen = smoothstep(0.08, 0.0, abs(uv.x - uv.y * 0.6 - 0.25)) * 0.35;
	vec3 day = mix(vec3(0.08, 0.11, 0.14), vec3(0.42, 0.52, 0.6), fres * 0.8 + sheen);
	// Adentro: luz calida mas fuerte abajo, muebles oscuros y cortinas.
	float flicker = 0.9 + 0.1 * sin(TIME * (7.0 + seed) + seed * 11.0) * sin(TIME * 3.1 + seed);
	float room = mix(0.55, 1.0, uv.y) * flicker;
	float furniture = step(0.72, uv.y) * step(0.25, uv.x) * step(uv.x, 0.6 + hash(seed) * 0.2) * 0.6;
	float shelf = step(0.28, uv.y) * step(uv.y, 0.32) * 0.5 * step(0.5, hash(seed + 3.0));
	float side = smoothstep(0.26, 0.18, uv.x) + smoothstep(0.74, 0.82, uv.x);
	side = clamp(side, 0.0, 1.0);
	float folds = 0.75 + 0.25 * sin(uv.x * 80.0);
	vec3 inside = warm * room * (1.0 - furniture - shelf);
	inside = mix(inside, curtain * 0.55 * room * folds, side);
	ALBEDO = day * (1.0 - lit * 0.85);
	EMISSION = inside * glow * lit;
	ROUGHNESS = mix(0.08, 0.6, lit);
	METALLIC = 0.0;
	SPECULAR = 0.7;
}
