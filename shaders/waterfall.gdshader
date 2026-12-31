shader_type spatial;
// Agua que cae por la ladera de las cascadas. UV.x cruza la cinta de un borde
// al otro; UV.y avanza en metros cuesta abajo. COLOR.r es la pendiente del
// tramo (0 arroyo tranquilo, 1 caida): donde cae, el agua corre mas rapido.
// COLOR.g marca la llegada a la poza (espuma) y COLOR.a apaga la cinta en su
// nacimiento.
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D streaks : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 water_color : source_color = vec3(0.42, 0.74, 0.78);
uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
uniform float flow_speed = 0.55;
uniform float fall_speed = 1.6;

void fragment() {
	float steep = COLOR.r;
	// COLOR.g crece al llegar a la poza: ahi el agua revienta en espuma.
	float impact = COLOR.g;
	float speed = mix(flow_speed, fall_speed, steep);
	float t = TIME * speed;
	// Vetas largas en el sentido de la caida: ruido estirado a lo largo.
	float a = texture(streaks, vec2(UV.x * 0.9, UV.y * 0.018 - t * 0.02)).r;
	float b = texture(streaks, vec2(UV.x * 2.2 + 0.37, UV.y * 0.035 - t * 0.034)).r;
	float c = texture(streaks, vec2(UV.x * 4.5 + 0.71, UV.y * 0.08 - t * 0.07)).r;
	float streak = smoothstep(0.42, 0.78, a * 0.45 + b * 0.35 + c * 0.3);
	float foam = clamp(streak * mix(0.25, 0.8, steep) + impact * (0.6 + c * 0.4), 0.0, 1.0);
	// Bordes de la cinta mas finos y deshilachados.
	float edge = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.82, UV.x);
	edge *= smoothstep(0.15, 0.4, b + edge * 0.7);
	ALBEDO = mix(water_color, foam_color, foam);
	ROUGHNESS = mix(0.1, 0.6, foam);
	SPECULAR = 0.5;
	EMISSION = foam_color * foam * 0.05;
	ALPHA = clamp(mix(mix(0.45, 0.7, steep), 0.95, foam) * edge * COLOR.a, 0.0, 1.0);
}
