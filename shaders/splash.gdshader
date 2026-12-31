shader_type spatial;
// Espuma al pie de una cascada: anillos que se abren desde el centro del
// disco y se deshacen al alejarse.
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D foam_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
uniform float ring_speed = 0.35;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x);
	float n = texture(foam_noise, vec2(angle * 0.32, r * 0.8 - TIME * 0.2)).r;
	float rings = smoothstep(0.55, 0.95, sin((r * 9.0 - TIME * ring_speed * 9.0) + n * 3.0) * 0.5 + 0.5);
	float core = 1.0 - smoothstep(0.0, 0.45, r + (n - 0.5) * 0.3);
	float fade = 1.0 - smoothstep(0.55, 1.0, r);
	float foam = clamp(max(core, rings * 0.7) * fade * (0.6 + n * 0.6), 0.0, 1.0);
	ALBEDO = foam_color;
	ROUGHNESS = 0.7;
	ALPHA = foam * 0.85;
}
