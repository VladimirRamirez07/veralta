shader_type spatial;
// Pelo con el color de cada personaje. Se usa el brillo de la textura
// original (los mechones) y se tine con hair_color, asi sirve igual para
// pelo negro, castano, rubio o canoso.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D hair_albedo : source_color, filter_linear_mipmap;
uniform sampler2D hair_normal : hint_normal, filter_linear_mipmap;
uniform vec3 hair_color : source_color = vec3(0.25, 0.16, 0.11);
uniform float alpha_cut = 0.5;

void fragment() {
	vec4 tex = texture(hair_albedo, UV);
	float strands = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	// La textura original es castana: se normaliza su brillo medio.
	ALBEDO = hair_color * clamp(strands * 3.2, 0.25, 1.6);
	NORMAL_MAP = texture(hair_normal, UV).rgb;
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
}
