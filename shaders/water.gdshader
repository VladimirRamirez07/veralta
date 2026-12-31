shader_type spatial;
// Agua del mar y de la poza. La superficie es plana para que nadar siga la
// regla de IslandData.water_level_at; el oleaje se dibuja con dos mapas de
// normales que se desplazan en direcciones distintas. El color cambia con la
// profundidad que se lee del buffer de profundidad, hay espuma en la orilla
// con olas que llegan a la playa, y el reflejo del cielo crece en angulos
// rasantes (Fresnel).
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.25, 0.66, 0.68);
uniform vec3 deep_color : source_color = vec3(0.04, 0.2, 0.33);
uniform vec3 foam_color : source_color = vec3(0.95, 0.97, 0.98);
uniform float depth_fade = 7.0;
uniform float clarity = 0.55;
uniform float foam_distance = 1.4;
uniform float shore_waves = 1.0;
uniform float wave_scale = 0.045;
uniform float wave_speed = 0.035;
uniform float wave_strength = 0.65;
uniform vec2 wave_direction_a = vec2(1.0, 0.35);
uniform vec2 wave_direction_b = vec2(-0.45, 1.0);
uniform float roughness_value = 0.06;
uniform sampler2D normal_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float scene_depth(vec2 screen_uv, mat4 inv_projection) {
	float raw = texture(depth_texture, screen_uv).r;
	vec4 ndc = vec4(screen_uv * 2.0 - 1.0, raw, 1.0);
	vec4 view = inv_projection * ndc;
	view.xyz /= view.w;
	return -view.z;
}

void fragment() {
	vec2 uv = world_position.xz * wave_scale;
	float t = TIME * wave_speed;
	vec3 na = texture(normal_a, uv + normalize(wave_direction_a) * t).rgb;
	vec3 nb = texture(normal_b, uv * 1.9 + normalize(wave_direction_b) * t * 1.3).rgb;
	vec3 nc = texture(normal_a, uv * 0.23 - normalize(wave_direction_a) * t * 0.4).rgb;
	NORMAL_MAP = normalize(na + nb + nc * 0.8 - 1.4);
	NORMAL_MAP_DEPTH = wave_strength;

	// Grosor del agua entre la superficie y el fondo, en metros.
	float water_distance = -VERTEX.z;
	float thickness = max(scene_depth(SCREEN_UV, INV_PROJECTION_MATRIX) - water_distance, 0.0);
	float view_factor = clamp(abs(dot(normalize(VIEW), NORMAL)), 0.0, 1.0);
	// Mirando de lado, el agua se ve mas profunda.
	float depth_t = 1.0 - exp(-thickness / depth_fade * mix(2.2, 1.0, view_factor));
	vec3 water = mix(shallow_color, deep_color, depth_t);

	// Espuma: una franja fija pegada a la orilla y olas que llegan a la playa.
	float noise = texture(foam_noise, world_position.xz * 0.09 + vec2(t * 2.0, -t)).r;
	float edge = 1.0 - smoothstep(0.0, foam_distance, thickness + (noise - 0.5) * 0.6);
	float wave_phase = fract(thickness * 0.35 - TIME * 0.12 + noise * 0.35);
	float wave_band = smoothstep(0.0, 0.05, wave_phase) * (1.0 - smoothstep(0.05, 0.14, wave_phase));
	float wave_reach = 1.0 - smoothstep(foam_distance, foam_distance * 4.5, thickness);
	float wave_mask = smoothstep(0.3, 0.6, noise);
	float foam = max(edge, wave_band * wave_reach * shore_waves * wave_mask * 0.8);
	foam = clamp(foam, 0.0, 1.0);

	float fresnel = pow(1.0 - view_factor, 4.0);
	ALBEDO = mix(water, foam_color, foam);
	ROUGHNESS = mix(roughness_value, 0.7, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.55, 0.2, foam);
	// Poca agua deja ver el fondo; en angulo rasante refleja casi todo.
	float alpha = mix(clarity, 0.97, depth_t);
	alpha = max(alpha, fresnel * 0.9);
	ALPHA = clamp(max(alpha, foam), 0.0, 1.0);
	// Un poco de luz dispersa dentro del agua poco profunda.
	EMISSION = shallow_color * 0.04 * (1.0 - depth_t);
}
