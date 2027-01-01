class_name ChimneySmoke
extends RefCounted
## Humo de chimenea: bocanadas grises que suben, se abren y se van con el
## viento. Todas las chimeneas comparten el mismo material y mesh.

static var _process: ParticleProcessMaterial
static var _pass: QuadMesh


static func create() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Smoke"
	p.amount = 14
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.randomness = 0.4
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 12, 12))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.process_material = _material()
	p.draw_pass_1 = _quad()
	return p


static func _material() -> ParticleProcessMaterial:
	if _process:
		return _process
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.12
	m.direction = Vector3.UP
	m.spread = 10.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 0.8
	m.gravity = Vector3(WorldMaterials.WIND.x * 0.35, 0.12, WorldMaterials.WIND.y * 0.35)
	m.damping_min = 0.05
	m.damping_max = 0.1
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.angular_velocity_min = -12.0
	m.angular_velocity_max = 12.0
	m.scale_min = 0.5
	m.scale_max = 0.8
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.6))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	m.scale_curve = grow_tex
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.55, 0.55, 0.56, 0.0))
	ramp.set_color(1, Color(0.7, 0.7, 0.72, 0.0))
	ramp.add_point(0.12, Color(0.5, 0.5, 0.52, 0.42))
	ramp.add_point(0.6, Color(0.62, 0.62, 0.64, 0.22))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	m.color_ramp = ramp_tex
	_process = m
	return m


static func _quad() -> QuadMesh:
	if _pass:
		return _pass
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = _puff_texture()
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = mat
	_pass = q
	return q


## Mancha redonda y blanda generada (sin imagenes externas).
static func _puff_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.09
	noise.seed = 11
	for y in size:
		for x in size:
			var d := Vector2(x - size * 0.5 + 0.5, y - size * 0.5 + 0.5).length() / (size * 0.5)
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (0.6 + n * 0.6)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
