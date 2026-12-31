shader_type spatial;
// Terreno low-poly: cada triangulo trae su color (zona, roca, arena, nieve)
// y aqui se le suma variacion a dos escalas para que las laderas no se vean
// lisas, arena mojada junto al mar y un leve brillo en la nieve.
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

uniform sampler2D detail_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float patch_scale = 0.018;
uniform float grain_scale = 0.16;
uniform float patch_strength = 0.2;
uniform float grain_strength = 0.08;
uniform float wet_sand_height = 0.9;

varying vec3 world_position;

// Los colores de los vertices se eligieron en sRGB; se pasan a lineal para
// que la luz los trate bien y no se vean lavados.
vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 srgb = COLOR.rgb;
	vec3 base = to_linear(srgb);
	float patches = texture(detail_noise, world_position.xz * patch_scale).r;
	float grain = texture(detail_noise, world_position.xz * grain_scale + 0.37).r;
	vec3 col = base * (1.0 + (patches - 0.5) * patch_strength * 2.0);
	col *= 1.0 + (grain - 0.5) * grain_strength * 2.0;
	// Las manchas tiran un poco hacia el amarillo en la hierba.
	float green = clamp((srgb.g - max(srgb.r, srgb.b)) * 5.0, 0.0, 1.0);
	col = mix(col, col * vec3(1.08, 1.04, 0.86), green * smoothstep(0.55, 0.8, patches) * 0.6);
	// Arena mojada por el mar.
	float wet = 1.0 - smoothstep(wet_sand_height - 0.5, wet_sand_height + 0.4, world_position.y);
	wet *= step(-0.6, world_position.y);
	col *= mix(1.0, 0.72, wet);
	float snow = smoothstep(0.86, 0.92, min(min(srgb.r, srgb.g), srgb.b));
	ALBEDO = col;
	ROUGHNESS = mix(0.96, 0.55, max(wet * 0.6, snow * 0.5));
	SPECULAR = mix(0.25, 0.45, max(wet, snow));
}
