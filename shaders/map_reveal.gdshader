shader_type canvas_item;
// Tapa con papel en blanco lo que Lia todavia no dibujo. El borde entre lo
// dibujado y lo blanco se rompe con ruido para que parezca trazo de lapiz.

uniform sampler2D reveal_mask : filter_linear;
uniform vec4 paper : source_color = vec4(0.94, 0.89, 0.78, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 drawn = texture(TEXTURE, UV);
	float mask = texture(reveal_mask, UV).r;
	float grain = hash(floor(UV * 320.0));
	float edge = smoothstep(0.38, 0.62, mask + (grain - 0.5) * 0.3);
	// Una linea de lapiz suave justo en el borde de lo dibujado.
	float pencil = (1.0 - abs(edge - 0.5) * 2.0) * 0.35;
	vec3 color = mix(paper.rgb * (0.97 + grain * 0.03), drawn.rgb, edge);
	color = mix(color, vec3(0.42, 0.33, 0.24), pencil * step(0.05, edge) * step(edge, 0.95));
	COLOR = vec4(color, 1.0);
}
