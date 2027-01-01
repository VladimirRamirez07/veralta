class_name FireFX
extends RefCounted
## Fuego de chimenea y llamas de vela. Las llamas son particulas aditivas que
## suben y se achican; las chispas saltan de vez en cuando. Todo comparte
## materiales.

static var _flame_process: ParticleProcessMaterial
static var _ember_process: ParticleProcessMaterial
static var _flame_quad: QuadMesh
static var _ember_quad: QuadMesh
static var _candle: StandardMaterial3D


## Fuego de una chimenea (ancho en metros).
static func hearth(width: float = 0.8) -> Node3D:
	var root := Node3D.new()
	root.name = "Fire"
	var flames := GPUParticles3D.new()
	flames.name = "Flames"
	flames.amount = 28
	flames.lifetime = 0.9
	flames.preprocess = 1.0
	flames.randomness = 0.5
	flames.process_material = _flames(width)
	flames.draw_pass_1 = _quad("flame")
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flames.visibility_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 2, 2))
	root.add_child(flames)
	var embers := GPUParticles3D.new()
	embers.name = "Embers"
	embers.amount = 10
	embers.lifetime = 1.6
	embers.randomness = 0.7
	embers.process_material = _embers()
	embers.draw_pass_1 = _quad("ember")
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	embers.visibility_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 3, 2))
	root.add_child(embers)
	return root


## Material de la llama de las velas (siempre encendida).
static func candle_material() -> StandardMaterial3D:
	if _candle:
		return _candle
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.78, 0.4)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.62, 0.25)
	m.emission_energy_multiplier = 4.0
	_candle = m
	return m


static func _flames(width: float) -> ParticleProcessMaterial:
	if _flame_process:
		return _flame_process
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(width * 0.4, 0.02, 0.12)
	m.direction = Vector3.UP
	m.spread = 8.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 0.9
	m.gravity = Vector3(0, 0.6, 0)
	m.scale_min = 0.55
	m.scale_max = 1.0
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.6))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	m.scale_curve = shrink_tex
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.9, 0.5, 1.0))
	ramp.set_color(1, Color(0.8, 0.15, 0.02, 0.0))
	ramp.add_point(0.4, Color(1.0, 0.5, 0.12, 0.9))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	m.color_ramp = ramp_tex
	_flame_process = m
	return m


static func _embers() -> ParticleProcessMaterial:
	if _ember_process:
		return _ember_process
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.3, 0.05, 0.1)
	m.direction = Vector3.UP
	m.spread = 25.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 1.4
	m.gravity = Vector3(0, 0.2, 0)
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.6
	m.scale_min = 0.6
	m.scale_max = 1.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.8, 0.4, 1.0))
	ramp.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	m.color_ramp = ramp_tex
	_ember_process = m
	return m


static func _quad(kind: String) -> QuadMesh:
	if kind == "flame" and _flame_quad:
		return _flame_quad
	if kind == "ember" and _ember_quad:
		return _ember_quad
	var q := QuadMesh.new()
	q.size = Vector2(0.32, 0.42) if kind == "flame" else Vector2(0.03, 0.03)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _soft_texture(kind == "flame")
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = mat
	if kind == "flame":
		_flame_quad = q
	else:
		_ember_quad = q
	return q


## Mancha blanda; la de la llama es una gota que se afina hacia arriba.
static func _soft_texture(teardrop: bool) -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (x + 0.5) / size * 2.0 - 1.0
			var v := (y + 0.5) / size * 2.0 - 1.0
			if teardrop:
				# Mas ancha abajo (v > 0), en punta arriba.
				u /= clampf(0.35 + (v + 1.0) * 0.4, 0.2, 1.0)
			var d := sqrt(u * u + v * v)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
