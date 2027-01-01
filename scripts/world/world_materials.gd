class_name WorldMaterials
extends RefCounted
## Materiales compartidos del mundo: terreno, arboles con viento, hierba y
## cascadas. Se crean una sola vez y todas las piezas usan la misma instancia,
## asi el motor los agrupa al dibujar.

## Direccion del viento en el plano XZ; la usan arboles, hierba y nubes.
const WIND := Vector2(0.8, 0.35)

static var _cache: Dictionary = {}


static func terrain() -> ShaderMaterial:
	return _shader_material("terrain", "res://shaders/terrain.gdshader", {
		"detail_noise": detail_noise(),
	})


static func foliage() -> ShaderMaterial:
	return _shader_material("foliage", "res://shaders/foliage.gdshader", {
		"wind_direction": WIND,
	})


static func grass() -> ShaderMaterial:
	return _shader_material("grass", "res://shaders/grass.gdshader", {
		"wind_direction": WIND,
	})


static func waterfall() -> ShaderMaterial:
	return _shader_material("waterfall", "res://shaders/waterfall.gdshader", {
		"streaks": detail_noise(),
	})


static func splash() -> ShaderMaterial:
	return _shader_material("splash", "res://shaders/splash.gdshader", {
		"foam_noise": streak_noise(),
	})


## Construcciones hechas con MeshKit (casas, muelle, muebles).
static func props() -> ShaderMaterial:
	return _shader_material("props", "res://shaders/props.gdshader", {
		"detail_noise": detail_noise(),
	})


## Vidrio de las ventanas; cada casa enciende el suyo con "lit".
static func window() -> ShaderMaterial:
	return _shader_material("window", "res://shaders/window.gdshader", {})


## Vidrio de los faroles de pared (todos se encienden juntos de noche).
static func lantern_glass() -> StandardMaterial3D:
	if _cache.has("lantern_glass"):
		return _cache.lantern_glass
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.86, 0.6)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.36)
	mat.emission_energy_multiplier = 0.2
	mat.roughness = 0.3
	_cache.lantern_glass = mat
	return mat


## Ruido suave para las manchas del terreno.
static func detail_noise() -> NoiseTexture2D:
	if _cache.has("detail_noise"):
		return _cache.detail_noise
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	noise.seed = IslandData.SEED
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	_cache.detail_noise = tex
	return tex


## Ruido estirado para las vetas del agua que cae.
static func streak_noise() -> NoiseTexture2D:
	if _cache.has("streak_noise"):
		return _cache.streak_noise
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_DIV
	noise.seed = 77
	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.noise = noise
	_cache.streak_noise = tex
	return tex


static func _shader_material(id: String, path: String, params: Dictionary) -> ShaderMaterial:
	if _cache.has(id):
		return _cache[id]
	var mat := ShaderMaterial.new()
	mat.shader = load(path)
	for key in params:
		mat.set_shader_parameter(key, params[key])
	_cache[id] = mat
	return mat
