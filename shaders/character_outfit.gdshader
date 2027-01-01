shader_type spatial;
// Ropa pintada sobre el cuerpo base de Quaternius. Cada vertice sabe de que
// huesos depende (BONE_INDICES y BONE_WEIGHTS): segun la region del hueso se
// pinta camisa, mangas, pantalon o zapatos, y lo demas queda con la piel de
// la textura original. Los bordes caen naturalmente en cuello, munecas,
// cintura y tobillos, y se mueven con el cuerpo al animarse.
render_mode diffuse_burley, specular_schlick_ggx;

// Region de cada hueso del skin: 0 piel, 1 torso y brazo, 2 piernas,
// 3 pies, 4 antebrazo.
uniform int bone_region[80];
uniform sampler2D skin_albedo : source_color, filter_linear_mipmap;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap;
uniform sampler2D skin_roughness : hint_default_white, filter_linear_mipmap;
uniform sampler2D fabric_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 skin_tint : source_color = vec3(1.0);
uniform vec3 shirt_color : source_color = vec3(0.8, 0.55, 0.3);
uniform vec3 pants_color : source_color = vec3(0.22, 0.27, 0.34);
uniform vec3 shoe_color : source_color = vec3(0.3, 0.2, 0.14);
uniform vec3 apron_color : source_color = vec3(0.95, 0.93, 0.88);
uniform float long_sleeves = 1.0;
uniform float apron = 0.0;
// Altura del modelo en reposo, para ubicar el delantal.
uniform float model_height = 1.75;

varying vec4 regions;
varying vec3 model_position;
varying vec3 model_normal;

void vertex() {
	vec4 r = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		int region = bone_region[int(BONE_INDICES[i])];
		float w = BONE_WEIGHTS[i];
		if (region == 1) {
			r.x += w;
		} else if (region == 2) {
			r.y += w;
		} else if (region == 3) {
			r.z += w;
		} else if (region == 4) {
			r.w += w;
		}
	}
	regions = r;
	model_position = VERTEX;
	model_normal = NORMAL;
}

void fragment() {
	vec3 skin = texture(skin_albedo, UV).rgb * skin_tint;
	float shirt = smoothstep(0.42, 0.58, regions.x + regions.w * long_sleeves);
	float pants = smoothstep(0.42, 0.58, regions.y);
	float shoes = smoothstep(0.4, 0.6, regions.z);
	// Trama de la tela: dos escalas de ruido sobre las UV.
	float weave = texture(fabric_noise, UV * 9.0).r * 0.6 + texture(fabric_noise, UV * 31.0).r * 0.4;
	float cloth_shade = 0.9 + weave * 0.2;
	// Costura oscura donde termina cada prenda.
	float seam = (1.0 - smoothstep(0.0, 0.07, abs(regions.x + regions.w * long_sleeves - 0.5)))
		+ (1.0 - smoothstep(0.0, 0.07, abs(regions.y - 0.5)));
	vec3 shirt_col = shirt_color * cloth_shade;
	float h = model_position.y / model_height;
	// Delantal: la tela que mira hacia adelante, de la cintura a las rodillas.
	float front = smoothstep(0.15, 0.4, normalize(model_normal).z);
	float apron_mask = apron * front * smoothstep(0.33, 0.35, h) * (1.0 - smoothstep(0.69, 0.71, h));
	apron_mask *= max(shirt, pants);
	vec3 col = skin;
	col = mix(col, shirt_col, shirt);
	col = mix(col, pants_color * cloth_shade, pants);
	col = mix(col, apron_color * cloth_shade, apron_mask);
	// Cinta del delantal en la cintura.
	float tie = apron * max(shirt, pants) * (1.0 - smoothstep(0.0, 0.012, abs(h - 0.69)));
	col = mix(col, apron_color * 0.55, tie);
	col = mix(col, shoe_color * (0.85 + weave * 0.15), shoes);
	float cloth = max(max(shirt, pants), shoes);
	col *= 1.0 - clamp(seam, 0.0, 1.0) * 0.25 * cloth;
	ALBEDO = col;
	vec3 skin_n = texture(skin_normal, UV).rgb;
	NORMAL_MAP = mix(skin_n, vec3(0.5, 0.5, 1.0), cloth * 0.85);
	ROUGHNESS = mix(texture(skin_roughness, UV).r, mix(0.92, 0.55, shoes), cloth);
	SPECULAR = mix(0.5, 0.3, cloth);
}
