shader_type spatial;
// Material de las construcciones hechas con MeshKit. El color viene por
// vertice (en sRGB) y el alfa dice el tipo de material; aca se agrega el
// detalle de cada uno en espacio de mundo: revoque con manchas, vetas de
// madera, bloques de piedra con junta, tejas desparejas, metal y tela.

uniform sampler2D detail_noise : filter_linear_mipmap, repeat_enable;
// Altura de las hiladas de piedra (metros).
uniform float course_height = 0.32;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Ruido triplanar con escala distinta a lo largo y a lo ancho (vetas).
float tri_noise(vec2 scale) {
	vec3 b = pow(abs(world_nrm), vec3(4.0));
	b /= (b.x + b.y + b.z);
	float x = texture(detail_noise, world_pos.zy * scale).r;
	float y = texture(detail_noise, world_pos.xz * scale).r;
	float z = texture(detail_noise, world_pos.xy * scale).r;
	return x * b.x + y * b.y + z * b.z;
}

// Coordenada horizontal a lo largo de la pared (sirve para cualquier giro).
float along_wall() {
	vec2 t = normalize(vec2(-world_nrm.z, world_nrm.x) + vec2(1e-4));
	return dot(world_pos.xz, t);
}

void fragment() {
	vec3 base = to_linear(COLOR.rgb);
	float kind = COLOR.a;
	float big = tri_noise(vec2(0.6));
	float fine = tri_noise(vec2(5.0));
	float shade = 1.0;
	float rough = 0.92;
	float metal = 0.0;
	if (kind > 0.93) {
		// Revoque: manchas suaves y un poco de suciedad abajo.
		shade = 0.9 + big * 0.16 + (fine - 0.5) * 0.08;
		rough = 0.97;
	} else if (kind > 0.78) {
		// Madera: vetas largas.
		float grain = tri_noise(vec2(0.7, 9.0));
		float grain2 = tri_noise(vec2(9.0, 0.7));
		float g = abs(world_nrm.y) > 0.6 ? grain : mix(grain2, grain, step(0.5, abs(world_nrm.x)));
		shade = 0.82 + g * 0.3 + (fine - 0.5) * 0.06;
		rough = 0.85;
	} else if (kind > 0.62) {
		// Mamposteria: hiladas desfasadas, bloques de tono distinto y junta.
		float y = world_pos.y / course_height;
		float row = floor(y);
		float u = along_wall() / (course_height * 1.7) + row * 0.5;
		vec2 cell = vec2(floor(u), row);
		float fx = fract(u);
		float fy = fract(y);
		float joint = smoothstep(0.0, 0.06, fx) * smoothstep(1.0, 0.94, fx) * smoothstep(0.0, 0.08, fy) * smoothstep(1.0, 0.92, fy);
		if (abs(world_nrm.y) > 0.7) {
			joint = 1.0;
		}
		shade = (0.8 + hash(cell) * 0.32) * mix(0.55, 1.0, joint) * (0.92 + fine * 0.16);
		rough = 0.95;
	} else if (kind > 0.47) {
		// Tejas: cada teja con su tono y un borde oscuro.
		float u = along_wall() * 3.2 + floor(world_pos.y * 4.0) * 0.5;
		float t = hash(vec2(floor(u), floor(world_pos.y * 4.0)));
		float edge = smoothstep(0.0, 0.1, fract(u)) * smoothstep(1.0, 0.9, fract(u));
		shade = (0.8 + t * 0.35) * mix(0.75, 1.0, edge) * (0.9 + big * 0.2);
		rough = 0.8;
	} else if (kind > 0.32) {
		// Metal: hierro oscuro, algo brillante.
		shade = 0.85 + fine * 0.2;
		rough = 0.45;
		metal = 0.6;
	} else if (kind > 0.17) {
		// Tela: trama fina.
		shade = 0.88 + fine * 0.12 + sin(world_pos.x * 90.0) * sin(world_pos.z * 90.0 + world_pos.y * 90.0) * 0.03;
		rough = 1.0;
	} else {
		shade = 0.96 + (fine - 0.5) * 0.06;
	}
	ALBEDO = base * shade;
	ROUGHNESS = rough;
	METALLIC = metal;
}
