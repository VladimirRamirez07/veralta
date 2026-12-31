class_name Waterfalls
extends Node3D
## Las Cascadas de Altamira: arroyos que cruzan la meseta y caen por la ladera
## hasta la poza. Cada cascada es una cinta que sigue el relieve real (asi
## nunca queda flotando ni enterrada), con espuma y bruma donde llega al agua.
## Las posiciones salen del terreno: se buscan los tramos del borde de la poza
## con mas desnivel, lejos del mirador.

## Cuantas cascadas hay y cuanto se separan entre si (grados alrededor de la poza).
const COUNT: int = 3
const MIN_SEPARATION_DEG: float = 55.0
## Ancho de cada cascada en metros (la primera es la principal).
const WIDTHS: Array[float] = [9.0, 6.0, 4.5]
## Largo del arroyo sobre la meseta antes de caer.
const STREAM_LENGTH: float = 26.0
const SAMPLE_STEP: float = 1.5
const LIFT: float = 0.22

## Centro de cada cascada al pie, sobre la poza (para la bruma y el sonido).
var bases: PackedVector3Array = []
## Angulo de cada cascada alrededor de la poza, en radianes.
var angles: PackedFloat32Array = []
var _mist: Array[GPUParticles3D] = []


func _ready() -> void:
	build()


func build() -> void:
	for child in get_children():
		child.queue_free()
	bases.clear()
	angles.clear()
	_mist.clear()
	var chosen := _choose_angles()
	for i in chosen.size():
		angles.append(chosen[i])
		_build_fall(i, chosen[i], WIDTHS[mini(i, WIDTHS.size() - 1)])


## Enciende o apaga la bruma de particulas segun la calidad grafica.
func set_mist_enabled(enabled: bool) -> void:
	for mist in _mist:
		mist.emitting = enabled
		mist.visible = enabled


## Elige los angulos con mas desnivel entre la meseta y la poza.
func _choose_angles() -> Array[float]:
	var center := IslandData.POND_CENTER
	var lookout: Vector2 = IslandData.LANDMARKS.lookout_cascadas - center
	var avoid := atan2(lookout.y, lookout.x)
	var candidates: Array = []
	for k in 72:
		var a := TAU * k / 72.0
		if absf(angle_difference(a, avoid)) < deg_to_rad(40.0):
			continue
		var top := _rim_height(a)
		candidates.append([top, a])
	candidates.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var chosen: Array[float] = []
	for c in candidates:
		var ok := true
		for a in chosen:
			if absf(angle_difference(a, c[1])) < deg_to_rad(MIN_SEPARATION_DEG):
				ok = false
				break
		if ok:
			chosen.append(c[1])
		if chosen.size() == COUNT:
			break
	return chosen


func _rim_height(angle: float) -> float:
	var dir := Vector2(cos(angle), sin(angle))
	var best := -INF
	var r := IslandData.POND_RADIUS + 10.0
	while r < IslandData.POND_RADIUS + 26.0:
		var p := IslandData.POND_CENTER + dir * r
		best = maxf(best, IslandData.height_at(p.x, p.y))
		r += 2.0
	return best


## Una cinta desde la meseta hasta un poco dentro de la poza.
func _build_fall(index: int, angle: float, width: float) -> void:
	var center := IslandData.POND_CENTER
	var dir := Vector2(cos(angle), sin(angle))
	var side := Vector2(-dir.y, dir.x)
	# Puntos del eje, desde el arroyo (lejos) hasta el agua (cerca del centro).
	var start_r := IslandData.POND_RADIUS + 16.0 + STREAM_LENGTH
	var end_r := IslandData.POND_RADIUS - 3.0
	var points: Array[Vector3] = []
	var r := start_r
	while r >= end_r:
		var p := center + dir * r
		var h := maxf(IslandData.height_at(p.x, p.y), IslandData.POND_LEVEL - 0.05)
		points.append(Vector3(p.x, h, p.y))
		r -= SAMPLE_STEP
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var travelled := 0.0
	var rows: Array = []
	for i in points.size():
		var p: Vector3 = points[i]
		if i > 0:
			travelled += p.distance_to(points[i - 1])
		var next: Vector3 = points[mini(i + 1, points.size() - 1)]
		var prev: Vector3 = points[maxi(i - 1, 0)]
		var drop := clampf((prev.y - next.y) / (SAMPLE_STEP * 2.0) * 1.2, 0.0, 1.0)
		# El agua se abre un poco al caer y se angosta en el arroyo.
		var low := 1.0 - smoothstep(0.0, 5.0, p.y - IslandData.POND_LEVEL)
		var w := width * lerpf(0.55, 1.0, smoothstep(0.0, 0.5, drop)) * (1.0 + low * 0.3)
		var fade := smoothstep(0.0, 6.0, travelled)
		var normal := IslandData.normal_at(p.x, p.z, 2.0)
		var lift := normal * LIFT + Vector3.UP * 0.05 * drop
		var left := p + Vector3(side.x, 0.0, side.y) * w * 0.5 + lift
		var right := p - Vector3(side.x, 0.0, side.y) * w * 0.5 + lift
		left.y = maxf(left.y, IslandData.height_at(left.x, left.z) + LIFT)
		right.y = maxf(right.y, IslandData.height_at(right.x, right.z) + LIFT)
		rows.append([left, right, travelled, Color(drop, low, 0.0, fade)])
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		_vertex(st, a[0], Vector2(0.0, a[2]), a[3])
		_vertex(st, a[1], Vector2(1.0, a[2]), a[3])
		_vertex(st, b[0], Vector2(0.0, b[2]), b[3])
		_vertex(st, a[1], Vector2(1.0, a[2]), a[3])
		_vertex(st, b[1], Vector2(1.0, b[2]), b[3])
		_vertex(st, b[0], Vector2(0.0, b[2]), b[3])
	st.generate_normals()
	var mesh := st.commit()
	var ribbon := MeshInstance3D.new()
	ribbon.name = "Fall%d" % index
	ribbon.mesh = mesh
	ribbon.material_override = WorldMaterials.waterfall()
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon)
	# Donde la cinta toca la poza: espuma y bruma.
	var base_r := IslandData.POND_RADIUS + 1.0
	for k in 24:
		var p := center + dir * (IslandData.POND_RADIUS + 14.0 - k)
		if IslandData.height_at(p.x, p.y) <= IslandData.POND_LEVEL + 0.4:
			base_r = IslandData.POND_RADIUS + 14.0 - k
			break
	var foot2 := center + dir * (base_r - 1.5)
	var foot := Vector3(foot2.x, IslandData.POND_LEVEL + 0.04, foot2.y)
	bases.append(foot)
	var splash := MeshInstance3D.new()
	splash.name = "Splash%d" % index
	var quad := PlaneMesh.new()
	quad.size = Vector2(width * 1.9, width * 1.9)
	splash.mesh = quad
	splash.material_override = WorldMaterials.splash()
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash.position = foot
	add_child(splash)
	_add_mist(index, foot, width)


func _vertex(st: SurfaceTool, p: Vector3, uv: Vector2, color: Color) -> void:
	st.set_color(color)
	st.set_uv(uv)
	st.add_vertex(p)


func _add_mist(index: int, at: Vector3, width: float) -> void:
	var particles := GPUParticles3D.new()
	particles.name = "Mist%d" % index
	particles.amount = 40
	particles.lifetime = 3.2
	particles.preprocess = 3.0
	particles.position = at + Vector3.UP * 0.4
	particles.visibility_aabb = AABB(Vector3(-width, -1.0, -width), Vector3(width * 2.0, 8.0, width * 2.0))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = width * 0.45
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 35.0
	process.initial_velocity_min = 0.4
	process.initial_velocity_max = 1.1
	process.gravity = Vector3(0.0, 0.15, 0.0)
	process.damping_min = 0.3
	process.damping_max = 0.6
	process.scale_min = 2.2
	process.scale_max = 4.0
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.4))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1.0, 1.2))
	var scale_curve := CurveTexture.new()
	scale_curve.curve = curve
	process.scale_curve = scale_curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(1, 1, 1, 0.5))
	fade.add_point(0.65, Color(1, 1, 1, 0.28))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	process.color_ramp = fade_tex
	particles.process_material = process
	var puff := QuadMesh.new()
	puff.size = Vector2(1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff_texture()
	mat.disable_receive_shadows = true
	puff.material = mat
	particles.draw_pass_1 = puff
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	_mist.append(particles)


static func _puff_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex
