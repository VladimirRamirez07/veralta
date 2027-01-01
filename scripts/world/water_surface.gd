class_name WaterSurface
extends MeshInstance3D
## Superficie de agua con el shader de Veralta (shaders/water.gdshader).
## "sea" es el mar abierto alrededor de la isla; "pond" la poza de las
## cascadas, mas clara, verde y tranquila. "fountain" la pila de la plaza. Los mapas de normales y la espuma
## salen de ruido generado al arrancar, asi no hay texturas que mantener.

enum Preset { SEA, POND, FOUNTAIN }

@export var preset: Preset = Preset.SEA

const PRESETS := {
	Preset.SEA: {
		"shallow_color": Color(0.22, 0.64, 0.66),
		"deep_color": Color(0.035, 0.18, 0.31),
		"depth_fade": 7.0,
		"clarity": 0.5,
		"foam_distance": 0.9,
		"shore_waves": 1.0,
		"wave_scale": 0.04,
		"wave_speed": 0.035,
		"wave_strength": 0.7,
	},
	Preset.FOUNTAIN: {
		"shallow_color": Color(0.38, 0.72, 0.72),
		"deep_color": Color(0.12, 0.38, 0.44),
		"depth_fade": 0.9,
		"clarity": 0.45,
		"foam_distance": 0.08,
		"shore_waves": 0.0,
		"wave_scale": 0.5,
		"wave_speed": 0.05,
		"wave_strength": 0.35,
	},
	Preset.POND: {
		"shallow_color": Color(0.34, 0.68, 0.58),
		"deep_color": Color(0.07, 0.3, 0.33),
		"depth_fade": 3.2,
		"clarity": 0.42,
		"foam_distance": 0.9,
		"shore_waves": 0.0,
		"wave_scale": 0.09,
		"wave_speed": 0.02,
		"wave_strength": 0.4,
	},
}

static var _textures: Dictionary = {}


func _ready() -> void:
	material_override = make_material(preset)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func make_material(which: Preset) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	for key in PRESETS[which]:
		mat.set_shader_parameter(key, PRESETS[which][key])
	mat.set_shader_parameter("normal_a", _texture("normal_a"))
	mat.set_shader_parameter("normal_b", _texture("normal_b"))
	mat.set_shader_parameter("foam_noise", _texture("foam"))
	return mat


## Texturas de ruido compartidas por todas las superficies de agua.
static func _texture(id: String) -> NoiseTexture2D:
	if _textures.has(id):
		return _textures[id]
	var noise := FastNoiseLite.new()
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	match id:
		"normal_a":
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.frequency = 0.018
			noise.fractal_octaves = 4
			noise.seed = 11
			tex.as_normal_map = true
			tex.bump_strength = 6.0
		"normal_b":
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.03
			noise.fractal_octaves = 2
			noise.seed = 29
			tex.as_normal_map = true
			tex.bump_strength = 3.5
		_:
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.045
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			noise.seed = 5
	tex.noise = noise
	tex.generate_mipmaps = true
	_textures[id] = tex
	return tex
