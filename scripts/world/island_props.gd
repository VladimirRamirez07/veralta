class_name IslandProps
extends Node3D
## Pone los objetos de la isla sobre el terreno: arboles y rocas repartidos por
## zona, y los puntos de referencia (pueblo, muelle, faro, miradores, molinos,
## barcos encallados y el Corazon). Son piezas low-poly hechas con
## primitivas; los arboles se mecen con el viento (shaders/foliage.gdshader).

const PALETTE := {
	"pine": Color(0.24, 0.43, 0.27),
	"pine_dark": Color(0.18, 0.34, 0.22),
	"leaf": Color(0.38, 0.56, 0.3),
	"trunk": Color(0.42, 0.29, 0.2),
	"stone": Color(0.6, 0.58, 0.54),
	"stone_dark": Color(0.45, 0.44, 0.42),
	"wood": Color(0.52, 0.37, 0.24),
	"wood_dark": Color(0.36, 0.25, 0.17),
	"roof": Color(0.66, 0.27, 0.2),
	"roof_alt": Color(0.36, 0.42, 0.5),
	"white": Color(0.92, 0.9, 0.86),
	"red": Color(0.75, 0.25, 0.22),
	"glow": Color(1.0, 0.82, 0.45),
}

## Colores de las casas del pueblo.
const HOUSE_COLORS: Array[Color] = [
	Color(0.93, 0.82, 0.6), Color(0.55, 0.72, 0.78), Color(0.85, 0.55, 0.45),
	Color(0.68, 0.78, 0.55), Color(0.92, 0.9, 0.84), Color(0.78, 0.62, 0.75),
]

## Distancia minima entre arboles por zona (metros) y probabilidad de que un
## punto de la grilla lleve arbol. Fuera de las zonas se usa "default".
const TREE_DENSITY := {
	"bosque": [9.0, 0.85],
	"puerto_niebla": [26.0, 0.25],
	"cascadas": [16.0, 0.55],
	"costa": [30.0, 0.15],
	"llanos": [40.0, 0.2],
	"pico": [22.0, 0.4],
	"default": [18.0, 0.45],
}

## Radio libre de arboles alrededor de cada punto de referencia.
const CLEAR_RADIUS := {
	"plaza": 75.0, "lookout_bosque": 32.0, "lookout_cascadas": 32.0,
	"lookout_costa": 36.0, "lighthouse": 16.0, "heart": 30.0,
	"windmill_1": 10.0, "windmill_2": 10.0, "windmill_3": 10.0,
	"wreck_1": 14.0, "wreck_2": 14.0,
}

const LAMP_CLEAR_RADIUS: float = 5.0

const TREE_MAX_SLOPE: float = 32.0
const TREE_MAX_HEIGHT: float = 70.0

var tree_positions: PackedVector3Array = []
## Posicion de la llama de cada farol (para recargar la linterna y la bruma).
var lamp_positions: PackedVector3Array = []
var lamp_lights: Array[OmniLight3D] = []
var rock_positions: PackedVector3Array = []
var bush_positions: PackedVector3Array = []
var landmark_nodes: Dictionary = {}

var _materials: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _tree_colliders: StaticBody3D
var _trunk_shape: CylinderShape3D
var _windmill_blades: Array[Node3D] = []
var lighthouse_beam: Node3D
## Altura del empedrado de la plaza sobre su centro, y la fuente.
var plaza_floor_height: float = 0.0
var fountain: Node3D
var lighthouse_lit: bool = false
var _lighthouse_glass: StandardMaterial3D


func _ready() -> void:
	_rng.seed = IslandData.SEED
	_tree_colliders = StaticBody3D.new()
	_tree_colliders.name = "TreeColliders"
	add_child(_tree_colliders)
	_trunk_shape = CylinderShape3D.new()
	_trunk_shape.radius = 0.35
	_trunk_shape.height = 3.0
	_scatter_trees_and_rocks()
	_build_village()
	_build_dock()
	_build_lighthouse()
	for id in ["lookout_bosque", "lookout_cascadas", "lookout_costa"]:
		_build_lookout(id)
	for id in ["windmill_1", "windmill_2", "windmill_3"]:
		_build_windmill(id)
	_build_wreck("wreck_1", 0.4)
	_build_wreck("wreck_2", -0.9)
	_build_heart()
	_build_lamps()


## Enciende o apaga las luces de los faroles (de noche se encienden).
func set_lamps_lit(lit: bool) -> void:
	for light in lamp_lights:
		light.visible = lit
	for glass in get_tree().get_nodes_in_group("lamp_glass"):
		var mat := (glass as MeshInstance3D).material_override as StandardMaterial3D
		mat.emission_energy_multiplier = 3.0 if lit else 0.3


func _process(delta: float) -> void:
	for blades in _windmill_blades:
		blades.rotate_z(0.6 * delta)
	if lighthouse_beam and lighthouse_beam.visible:
		lighthouse_beam.rotate_y(0.9 * delta)


# --- arboles y rocas ------------------------------------------------------------

## Que parte de los arboles de cada zona son de copa redonda (el resto, pinos).
const BROADLEAF_SHARE := {
	"puerto_niebla": 1.0, "costa": 0.9, "llanos": 0.85, "cascadas": 0.45,
	"bosque": 0.2, "pico": 0.0, "default": 0.5,
}
## Probabilidad de un arbusto en una celda sin arbol, por zona.
const BUSH_CHANCE := {
	"bosque": 0.12, "cascadas": 0.1, "llanos": 0.06, "puerto_niebla": 0.05,
	"costa": 0.04, "pico": 0.05, "default": 0.07,
}


func _scatter_trees_and_rocks() -> void:
	# Las variantes, tamanos y tonos salen de otro generador, asi el reparto de
	# arboles (y las pruebas que lo cuentan) no cambia al tocar su aspecto.
	var style := RandomNumberGenerator.new()
	style.seed = IslandData.SEED + 17
	var pines: Array = []
	var broadleaves: Array = []
	var bushes: Array = []
	for k in TreeMeshes.PINE_VARIANTS:
		pines.append([[], []])
	for k in TreeMeshes.BROADLEAF_VARIANTS:
		broadleaves.append([[], []])
	for k in TreeMeshes.BUSH_VARIANTS:
		bushes.append([[], []])
	var rock_points: Array[Transform3D] = []
	var half := IslandData.SIZE / 2.0
	var step := 9.0
	var z := -half
	while z < half:
		var x := -half
		while x < half:
			var px := x + _rng.randf_range(-3.5, 3.5)
			var pz := z + _rng.randf_range(-3.5, 3.5)
			var roll := _rng.randf()
			var zone := IslandData.zone_at(px, pz)
			var zone_id: String = zone.get("id", "default")
			var density: Array = TREE_DENSITY.get(zone_id, TREE_DENSITY.default)
			# Una celda de 9 m lleva arbol con la probabilidad de la zona, ajustada
			# a su espaciado.
			var chance: float = density[1] * pow(step / density[0], 2.0)
			if roll < chance and _can_place(px, pz, TREE_MAX_SLOPE):
				var ground := IslandData.ground_point(px, pz)
				var tree_basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.35))
				var t := Transform3D(tree_basis, ground)
				var share: float = BROADLEAF_SHARE.get(zone_id, BROADLEAF_SHARE.default)
				if ground.y > 55.0:
					share = 0.0
				var tint := _tint(style)
				if style.randf() < share:
					var bucket: Array = broadleaves[style.randi() % broadleaves.size()]
					bucket[0].append(t)
					bucket[1].append(tint)
				else:
					var bucket: Array = pines[style.randi() % pines.size()]
					bucket[0].append(t)
					bucket[1].append(tint)
				tree_positions.append(ground)
				_add_trunk_collider(ground)
			elif roll > 0.985 and _can_place(px, pz, 40.0):
				var ground2 := IslandData.ground_point(px, pz)
				var s := _rng.randf_range(0.6, 2.2)
				var rb := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s))
				rock_points.append(Transform3D(rb, ground2 + Vector3.UP * 0.2 * s))
				rock_positions.append(ground2)
			elif style.randf() < BUSH_CHANCE.get(zone_id, BUSH_CHANCE.default) and _can_place(px, pz, 30.0):
				var bx := px + style.randf_range(-2.0, 2.0)
				var bz := pz + style.randf_range(-2.0, 2.0)
				var bs := style.randf_range(0.75, 1.4)
				var bb := Basis(Vector3.UP, style.randf() * TAU).scaled(Vector3(bs, bs * style.randf_range(0.8, 1.1), bs))
				var bucket: Array = bushes[style.randi() % bushes.size()]
				bucket[0].append(Transform3D(bb, IslandData.ground_point(bx, bz) + Vector3.DOWN * 0.05))
				bucket[1].append(_tint(style))
				bush_positions.append(IslandData.ground_point(bx, bz))
			x += step
		z += step
	for k in pines.size():
		_add_multimesh("Pines%d" % k, TreeMeshes.pine(k), pines[k][0], pines[k][1], WorldMaterials.foliage())
	for k in broadleaves.size():
		_add_multimesh("Broadleaf%d" % k, TreeMeshes.broadleaf(k), broadleaves[k][0], broadleaves[k][1], WorldMaterials.foliage())
	for k in bushes.size():
		var bush_mm := _add_multimesh("Bushes%d" % k, TreeMeshes.bush(k), bushes[k][0], bushes[k][1], WorldMaterials.foliage())
		bush_mm.visibility_range_end = 170.0
		bush_mm.visibility_range_end_margin = 20.0
		bush_mm.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	_add_multimesh("Rocks", _rock_mesh(), rock_points)


## Un tono propio por planta: algunas mas amarillas, otras mas oscuras.
func _tint(rng: RandomNumberGenerator) -> Color:
	var v := rng.randf_range(0.86, 1.08)
	var warm := rng.randf_range(-0.05, 0.07)
	return Color(v + warm, v + warm * 0.4, v - warm * 0.6)


func _can_place(x: float, z: float, max_slope: float) -> bool:
	var h := IslandData.height_at(x, z)
	if h < 2.6 or h > TREE_MAX_HEIGHT:
		return false
	if IslandData.slope_deg(x, z) > max_slope:
		return false
	if Vector2(x, z).distance_to(IslandData.POND_CENTER) < IslandData.POND_RADIUS + 18.0:
		return false
	if Vector2(x, z).distance_to(Vector2(IslandData.SPAWN.x, IslandData.SPAWN.z)) < 12.0:
		return false
	for id in CLEAR_RADIUS:
		if Vector2(x, z).distance_to(IslandData.LANDMARKS[id]) < CLEAR_RADIUS[id]:
			return false
	for lamp in IslandData.LAMPS:
		if Vector2(x, z).distance_to(lamp) < LAMP_CLEAR_RADIUS:
			return false
	return true


func _add_trunk_collider(ground: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = _trunk_shape
	collision.position = ground + Vector3.UP * 1.5
	_tree_colliders.add_child(collision)


func _add_multimesh(node_name: String, mesh: Mesh, points: Array, tints: Array = [], material: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not tints.is_empty()
	mm.mesh = mesh
	mm.instance_count = points.size()
	for i in points.size():
		mm.set_instance_transform(i, points[i])
		if mm.use_colors:
			mm.set_instance_color(i, tints[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = mm
	if material:
		instance.material_override = material
	add_child(instance)
	return instance


# --- mallas de las piezas ------------------------------------------------------

func _rock_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(st, Vector3.ZERO, 1.0, PALETTE.stone)
	return _finish(st)


func _finish(st: SurfaceTool, material: Material = null) -> ArrayMesh:
	var mesh := st.commit()
	mesh.surface_set_material(0, material if material else _vertex_color_material())
	return mesh


## Cono o tronco de cono (top_radius 0 = cono) con caras planas.
func _add_cone(st: SurfaceTool, base: Vector3, radius: float, top_radius: float, height: float, sides: int, color: Color) -> void:
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var b0 := base + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var b1 := base + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var t0 := base + Vector3(cos(a0) * top_radius, height, sin(a0) * top_radius)
		var t1 := base + Vector3(cos(a1) * top_radius, height, sin(a1) * top_radius)
		var axis_mid := base + Vector3.UP * height * 0.5
		_tri(st, b0, t1, b1, color, axis_mid)
		if top_radius > 0.0:
			_tri(st, b0, t0, t1, color, axis_mid)
			_tri(st, base + Vector3.UP * height, t1, t0, color, base)


## Bola low-poly (octaedro subdividido una vez y deformado).
func _add_blob(st: SurfaceTool, center: Vector3, radius: float, color: Color) -> void:
	var v := [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	var faces := [[0, 4, 3], [0, 3, 5], [0, 5, 2], [0, 2, 4], [1, 3, 4], [1, 5, 3], [1, 2, 5], [1, 4, 2]]
	for f in faces:
		var a: Vector3 = v[f[0]]
		var b: Vector3 = v[f[1]]
		var c: Vector3 = v[f[2]]
		var ab := (a + b).normalized()
		var bc := (b + c).normalized()
		var ca := (c + a).normalized()
		for tri in [[a, ab, ca], [ab, b, bc], [ca, bc, c], [ab, bc, ca]]:
			var p0: Vector3 = center + _wobble(tri[0]) * radius
			var p1: Vector3 = center + _wobble(tri[1]) * radius
			var p2: Vector3 = center + _wobble(tri[2]) * radius
			_tri(st, p0, p1, p2, color, center)


func _wobble(dir: Vector3) -> Vector3:
	var n := sin(dir.x * 7.1 + dir.z * 3.7) * 0.08 + cos(dir.y * 5.3) * 0.06
	return dir * (1.0 + n)


## Triangulo con normal plana que mira hacia afuera de inside (un punto dentro
## de la pieza). Godot toma como cara frontal la que tiene los vertices en
## sentido horario vista de frente, asi que se emiten a, c, b.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, inside: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	st.set_color(color)
	for v in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)


func _vertex_color_material() -> StandardMaterial3D:
	if not _materials.has("_vertex"):
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 1.0
		_materials["_vertex"] = mat
	return _materials["_vertex"]


func _material(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var key := color.to_html() + str(emission)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 1.0
		if emission > 0.0:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = emission
		_materials[key] = mat
	return _materials[key]


# --- piezas con colision ---------------------------------------------------------

## Agrega una pieza solida: mesh primitivo + colision de la misma forma.
func _solid(parent: Node3D, mesh: PrimitiveMesh, color: Color, xform: Transform3D, collide: bool = true) -> MeshInstance3D:
	mesh.material = _material(color)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	if collide:
		var body := StaticBody3D.new()
		body.transform = xform
		parent.add_child(body)
		body.add_child(instance)
		var collision := CollisionShape3D.new()
		collision.shape = mesh.create_convex_shape(true, true)
		body.add_child(collision)
	else:
		instance.transform = xform
		parent.add_child(instance)
	return instance


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _cylinder(bottom: float, top: float, height: float, sides: int = 8) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return m


func _prism(size: Vector3) -> PrismMesh:
	var m := PrismMesh.new()
	m.size = size
	return m


## Altura del empedrado: un poco por encima del punto mas alto del suelo
## dentro de la plaza.
func _plaza_paving_height(center: Vector3) -> float:
	var highest := -INF
	for ring in [0.0, 3.0, 6.0, 8.6]:
		for k in 24:
			var a := TAU * k / 24.0
			var p: Vector3 = center + Vector3(cos(a), 0.0, sin(a)) * float(ring)
			highest = maxf(highest, IslandData.height_at(p.x, p.z) - center.y)
	return maxf(highest, 0.0) + 0.06


## La fuente de la plaza: una pila de piedra hueca con agua, una columna con
## un plato arriba, y el agua que cae del plato en cortina y gotas.
func _build_fountain(plaza: Node3D, floor_y: float) -> void:
	fountain = Node3D.new()
	fountain.name = "Fountain"
	fountain.position = Vector3(0, floor_y, 0)
	plaza.add_child(fountain)
	const RADIUS := 1.9
	const WALL := 0.26
	const WALL_H := 0.62
	const WATER_Y := 0.46
	# Piso de la pila, un poco hundido.
	_solid(fountain, _cylinder(RADIUS, RADIUS, 0.12, 20), PALETTE.stone_dark.darkened(0.2), Transform3D(Basis(), Vector3(0, 0.02, 0)), false)
	# Pared en segmentos, cada uno con su colision.
	var segments := 16
	for k in segments:
		var a := TAU * (k + 0.5) / segments
		var seg_len := TAU * RADIUS / segments + 0.08
		var t := Transform3D(Basis(Vector3.UP, -a + PI / 2.0), Vector3(cos(a), 0.0, sin(a)) * (RADIUS - WALL / 2.0) + Vector3.UP * WALL_H / 2.0)
		_solid(fountain, _box(Vector3(seg_len, WALL_H, WALL)), PALETTE.stone_dark, t)
	# Borde redondeado encima de la pared.
	var lip := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS - WALL - 0.02
	torus.outer_radius = RADIUS + 0.04
	torus.rings = 32
	torus.ring_segments = 8
	lip.mesh = torus
	lip.material_override = _material(PALETTE.stone)
	lip.scale = Vector3(1.0, 0.55, 1.0)
	lip.position.y = WALL_H
	fountain.add_child(lip)
	# Agua de la pila.
	var water := MeshInstance3D.new()
	water.name = "Water"
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS - WALL + 0.02
	disc.bottom_radius = disc.top_radius
	disc.height = 0.02
	disc.radial_segments = 32
	water.mesh = disc
	water.material_override = WaterSurface.make_material(WaterSurface.Preset.FOUNTAIN)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position.y = WATER_Y
	fountain.add_child(water)
	# Columna y plato.
	_solid(fountain, _cylinder(0.22, 0.3, 1.5, 10), PALETTE.stone, Transform3D(Basis(), Vector3(0, 0.75, 0)))
	_solid(fountain, _cylinder(0.62, 0.32, 0.18, 14), PALETTE.stone, Transform3D(Basis(), Vector3(0, 1.55, 0)), false)
	_solid(fountain, _cylinder(0.12, 0.16, 0.35, 8), PALETTE.stone, Transform3D(Basis(), Vector3(0, 1.78, 0)), false)
	var bowl_water := MeshInstance3D.new()
	var small := CylinderMesh.new()
	small.top_radius = 0.56
	small.bottom_radius = 0.56
	small.height = 0.01
	small.radial_segments = 20
	bowl_water.mesh = small
	bowl_water.material_override = water.material_override
	bowl_water.position.y = 1.63
	fountain.add_child(bowl_water)
	# Cortina de agua que rebalsa el plato y cae a la pila.
	var curtain := MeshInstance3D.new()
	curtain.name = "Curtain"
	curtain.mesh = _curtain_mesh(0.6, 0.78, 1.62, WATER_Y)
	curtain.material_override = WorldMaterials.waterfall()
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fountain.add_child(curtain)
	# Chorro que sube del centro y gotas que caen.
	fountain.add_child(_fountain_spray(Vector3(0, 1.95, 0)))
	var splash := MeshInstance3D.new()
	var ring := PlaneMesh.new()
	ring.size = Vector2(2.2, 2.2)
	splash.mesh = ring
	splash.material_override = WorldMaterials.splash()
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash.position.y = WATER_Y + 0.015
	fountain.add_child(splash)


## Tubo abierto que baja del borde del plato hasta el agua, con la forma de
## una cortina que se abre al caer.
func _curtain_mesh(top_r: float, bottom_r: float, top_y: float, bottom_y: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 24
	var rows := 6
	var height := top_y - bottom_y
	for r in rows:
		for k in sides:
			var quad := []
			for c in [[k, r], [k + 1, r], [k + 1, r + 1], [k, r + 1]]:
				var t: float = float(c[1]) / rows
				var a: float = TAU * float(c[0]) / sides
				# Cae en curva: sale hacia afuera y luego baja casi recto.
				var radius := lerpf(top_r, bottom_r, sqrt(t))
				var y := top_y - height * t
				quad.append([Vector3(cos(a) * radius, y, sin(a) * radius), Vector2(float(c[0]) / sides * 3.0, t * height * 8.0), t])
			for i in [0, 1, 2, 0, 2, 3]:
				var v: Array = quad[i]
				st.set_color(Color(0.55, smoothstep(0.7, 1.0, v[2]), 0.0, 1.0))
				st.set_uv(v[1])
				st.add_vertex(v[0])
	st.generate_normals()
	return st.commit()


## Gotas del chorro central: suben un poco y caen en la pila.
func _fountain_spray(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Spray"
	p.amount = 90
	p.lifetime = 1.1
	p.preprocess = 1.0
	p.position = at
	p.visibility_aabb = AABB(Vector3(-2.2, -2.2, -2.2), Vector3(4.4, 3.2, 4.4))
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 16.0
	m.initial_velocity_min = 1.8
	m.initial_velocity_max = 2.6
	m.gravity = Vector3(0, -9.0, 0)
	m.scale_min = 0.5
	m.scale_max = 1.0
	m.color = Color(0.9, 0.96, 1.0, 0.75)
	p.process_material = m
	var drop := SphereMesh.new()
	drop.radius = 0.025
	drop.height = 0.07
	drop.radial_segments = 6
	drop.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.94, 1.0, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.1
	mat.vertex_color_use_as_albedo = true
	drop.material = mat
	p.draw_pass_1 = drop
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _landmark_root(id: String) -> Node3D:
	var p: Vector2 = IslandData.LANDMARKS[id]
	var root := Node3D.new()
	root.name = id.to_pascal_case()
	root.position = IslandData.ground_point(p.x, p.y)
	add_child(root)
	landmark_nodes[id] = root
	return root


# --- puntos de referencia ----------------------------------------------------------

func _build_village() -> void:
	var plaza := _landmark_root("plaza")
	# Plaza empedrada: siempre por encima del suelo y con el borde en rampa,
	# asi se camina encima sin tropezar.
	var paving_top := _plaza_paving_height(plaza.position)
	plaza_floor_height = paving_top
	var paving := _solid(plaza, _cylinder(9.9, 9.0, paving_top + 0.6, 24), PALETTE.stone, Transform3D(Basis(), Vector3(0, (paving_top - 0.6) / 2.0, 0)))
	paving.get_parent().name = "Paving"
	_build_fountain(plaza, paving_top)
	# Casas en anillo alrededor de la plaza, de cara a ella. La posada es la mas grande.
	var count := 11
	for k in count:
		var angle := TAU * k / count + 0.2
		var radius := 30.0 + (k % 3) * 9.0
		var local := Vector3(cos(angle) * radius, 0, sin(angle) * radius)
		var world := plaza.position + local
		var ground_y := IslandData.height_at(world.x, world.z) - plaza.position.y
		var is_inn := k == 0
		var size := Vector3(10, 6, 8) if is_inn else Vector3(6, 4.2, 6.5)
		# La cara +Z de la casa (la puerta) mira hacia el centro de la plaza.
		var house_basis := Basis(Vector3.UP, atan2(-local.x, -local.z))
		var house := Node3D.new()
		house.name = "Posada" if is_inn else "Casa%d" % k
		house.transform = Transform3D(house_basis, Vector3(local.x, ground_y, local.z))
		plaza.add_child(house)
		var wall_color: Color = HOUSE_COLORS[k % HOUSE_COLORS.size()]
		_solid(house, _box(size), wall_color, Transform3D(Basis(), Vector3(0, size.y / 2.0, 0)))
		var roof_color: Color = PALETTE.roof if k % 2 == 0 else PALETTE.roof_alt
		_solid(house, _prism(Vector3(size.x + 0.8, 2.2, size.z + 0.8)), roof_color, Transform3D(Basis(), Vector3(0, size.y + 1.1, 0)))
		# Puerta mirando a la plaza.
		_solid(house, _box(Vector3(1.2, 2.2, 0.15)), PALETTE.wood_dark, Transform3D(Basis(), Vector3(0, 1.1, size.z / 2.0 + 0.05)), false)


func _build_dock() -> void:
	var dock := Node3D.new()
	dock.name = "Dock"
	add_child(dock)
	landmark_nodes["dock"] = dock
	var deck_y := 2.0
	var start_z := 455.0
	var length := 52.0
	_solid(dock, _box(Vector3(4, 0.3, length)), PALETTE.wood, Transform3D(Basis(), Vector3(0, deck_y, start_z + length / 2.0)))
	# Rampa suave desde la playa hasta la tabla del muelle.
	var ramp_len := 10.0
	var low := IslandData.height_at(0.0, start_z - ramp_len) - 0.05
	var rise := deck_y + 0.15 - low
	var tilt := atan2(rise, ramp_len)
	_solid(dock, _box(Vector3(4, 0.3, ramp_len / cos(tilt))), PALETTE.wood, Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(0, low + rise / 2.0 - 0.15, start_z - ramp_len / 2.0)))
	var z := start_z + 4.0
	while z < start_z + length:
		for x in [-1.8, 1.8]:
			_solid(dock, _cylinder(0.18, 0.18, 6.0, 6), PALETTE.wood_dark, Transform3D(Basis(), Vector3(x, deck_y - 2.6, z)), false)
		z += 6.0
	# El ferry de la capitana Rosa, amarrado al final del muelle.
	var ferry := Node3D.new()
	ferry.name = "Ferry"
	ferry.position = Vector3(7.0, 0.4, start_z + length - 10.0)
	dock.add_child(ferry)
	_solid(ferry, _box(Vector3(6, 2.2, 16)), PALETTE.white, Transform3D(Basis(), Vector3(0, 1.1, 0)))
	_solid(ferry, _box(Vector3(4, 2.4, 5)), PALETTE.red, Transform3D(Basis(), Vector3(0, 3.4, 2.0)))


func _build_lighthouse() -> void:
	var root := _landmark_root("lighthouse")
	_solid(root, _cylinder(3.2, 2.2, 16.0, 10), PALETTE.white, Transform3D(Basis(), Vector3(0, 8, 0)))
	_solid(root, _cylinder(2.3, 2.3, 1.6, 10), PALETTE.red, Transform3D(Basis(), Vector3(0, 13.5, 0)), false)
	var glass := _solid(root, _cylinder(1.6, 1.6, 2.2, 8), PALETTE.glow, Transform3D(Basis(), Vector3(0, 17.1, 0)), false)
	_lighthouse_glass = StandardMaterial3D.new()
	_lighthouse_glass.albedo_color = Color(0.55, 0.52, 0.45)
	_lighthouse_glass.emission_enabled = true
	_lighthouse_glass.emission = PALETTE.glow
	_lighthouse_glass.emission_energy_multiplier = 0.0
	glass.material_override = _lighthouse_glass
	_solid(root, _cylinder(2.4, 0.0, 2.0, 10), PALETTE.red, Transform3D(Basis(), Vector3(0, 19.2, 0)), false)
	# El haz giratorio: dos conos de luz opuestos y un foco que los acompana.
	lighthouse_beam = Node3D.new()
	lighthouse_beam.name = "Beam"
	lighthouse_beam.position = Vector3(0, 17.1, 0)
	lighthouse_beam.visible = false
	root.add_child(lighthouse_beam)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(1.0, 0.9, 0.6, 0.16)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for side in [-1.0, 1.0]:
		var cone := MeshInstance3D.new()
		var cm := _cylinder(0.0, 7.0, 60.0, 12)
		cm.material = beam_mat
		cone.mesh = cm
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.rotation.z = side * PI / 2.0
		cone.position = Vector3(side * -30.0, 0, 0)
		lighthouse_beam.add_child(cone)
	var spot := SpotLight3D.new()
	spot.light_color = Color(1.0, 0.9, 0.65)
	spot.light_energy = 6.0
	spot.spot_range = 140.0
	spot.spot_angle = 10.0
	spot.rotation.y = -PI / 2.0
	lighthouse_beam.add_child(spot)


## Enciende el faro de Ulises (la luz gira de noche).
func set_lighthouse_lit(lit: bool, night: bool) -> void:
	lighthouse_lit = lit
	_lighthouse_glass.emission_energy_multiplier = (3.0 if night else 1.0) if lit else 0.0
	lighthouse_beam.visible = lit and night


func _build_lookout(id: String) -> void:
	var def: Dictionary = LookoutData.LOOKOUTS[id]
	var c := LookoutData.center(id)
	var top := LookoutData.top_height(id)
	var low := INF
	for i in 5:
		for j in 5:
			var x := c.x - LookoutData.HALF + LookoutData.HALF * i * 0.5
			var z := c.y - LookoutData.HALF + LookoutData.HALF * j * 0.5
			low = minf(low, IslandData.height_at(x, z))
	# Plataforma de piedra antigua (escalable en las cascadas).
	var side := LookoutData.HALF * 2.0
	var platform := ClimbRocks.build_rock(self, id.to_pascal_case() + "Platform", c, Vector2(side, side), low - 1.0, top, def.climbable)
	platform.add_to_group("lookout_platform")
	if def.access == "ramp":
		_build_ramp(c, top)
	var root := _landmark_root(id)
	root.position = Vector3(c.x, top, c.y)
	# Torre: base, fuste, mirador y el brasero apagado de la cima.
	_solid(root, _cylinder(2.6, 2.2, 1.0, 8), PALETTE.stone_dark, Transform3D(Basis(), Vector3(0, 0.5, 0)))
	_solid(root, _cylinder(2.1, 1.7, 14.0, 8), PALETTE.stone, Transform3D(Basis(), Vector3(0, 8.0, 0)))
	_solid(root, _cylinder(3.0, 3.0, 0.6, 8), PALETTE.stone_dark, Transform3D(Basis(), Vector3(0, 15.3, 0)))
	_solid(root, _cylinder(0.9, 0.55, 1.0, 6), PALETTE.stone_dark, Transform3D(Basis(), Vector3(0, 16.1, 0)))


## Rampa de piedra en el lado este de la plataforma del bosque.
func _build_ramp(c: Vector2, top: float) -> void:
	var foot_x := c.x + LookoutData.HALF + 12.0
	var foot := IslandData.height_at(foot_x, c.y)
	var rise := maxf(top - foot, 0.3)
	var run := LookoutData.HALF + 12.0 - LookoutData.HALF
	var length := sqrt(run * run + rise * rise)
	var angle := atan2(rise, run)
	var mid := Vector3(c.x + LookoutData.HALF + run * 0.5, (top + foot) * 0.5 - 0.25, c.y)
	var tilt := Basis(Vector3.BACK, -angle)
	_solid(self, _box(Vector3(length + 0.6, 0.5, 5.0)), PALETTE.stone_dark, Transform3D(tilt, mid))


func _build_windmill(id: String) -> void:
	var root := _landmark_root(id)
	_solid(root, _cylinder(2.6, 1.7, 9.0, 8), PALETTE.white, Transform3D(Basis(), Vector3(0, 4.5, 0)))
	_solid(root, _cylinder(2.0, 0.0, 2.4, 8), PALETTE.roof, Transform3D(Basis(), Vector3(0, 10.2, 0)), false)
	var blades := Node3D.new()
	blades.name = "Blades"
	blades.position = Vector3(0, 8.4, -2.1)
	root.add_child(blades)
	for k in 4:
		var b := Basis(Vector3.BACK, TAU * k / 4.0)
		_solid(blades, _box(Vector3(0.9, 6.5, 0.12)), PALETTE.wood, Transform3D(b, b * Vector3(0, 3.4, 0)), false)
	_windmill_blades.append(blades)


func _build_wreck(id: String, yaw: float) -> void:
	var root := _landmark_root(id)
	var hull := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, 0.35)
	_solid(root, _box(Vector3(4.5, 2.6, 13)), PALETTE.wood_dark, Transform3D(hull, Vector3(0, 0.6, 0)))
	_solid(root, _cylinder(0.25, 0.2, 9.0, 6), PALETTE.wood, Transform3D(hull * Basis(Vector3.RIGHT, 0.2), hull * Vector3(0, 5.5, 1.5)), false)


func _build_heart() -> void:
	var root := _landmark_root("heart")
	_solid(root, _cylinder(1.6, 2.2, 3.0, 8), PALETTE.stone_dark, Transform3D(Basis(), Vector3(0, 1.5, 0)))
	_solid(root, _cylinder(0.9, 0.9, 0.9, 8), PALETTE.glow, Transform3D(Basis(), Vector3(0, 3.4, 0)), false).material_override = _material(PALETTE.glow, 2.0)
	for k in 8:
		var angle := TAU * k / 8.0
		var p := Vector3(cos(angle) * 12.0, 0, sin(angle) * 12.0)
		var world := root.position + p
		var gy := IslandData.height_at(world.x, world.z) - root.position.y
		_solid(root, _box(Vector3(1.6, 6.0, 1.2)), PALETTE.stone, Transform3D(Basis(Vector3.UP, -angle), Vector3(p.x, gy + 2.6, p.z)))


func _build_lamps() -> void:
	var root := Node3D.new()
	root.name = "Lamps"
	add_child(root)
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color(1.0, 0.85, 0.55)
	glass_material.emission_enabled = true
	glass_material.emission = Color(1.0, 0.72, 0.38)
	glass_material.emission_energy_multiplier = 0.3
	for k in IslandData.LAMPS.size():
		var p: Vector2 = IslandData.LAMPS[k]
		var post := Node3D.new()
		post.name = "Lamp%d" % (k + 1)
		post.position = IslandData.ground_point(p.x, p.y)
		root.add_child(post)
		_solid(post, _cylinder(0.12, 0.09, 3.0, 6), PALETTE.wood_dark, Transform3D(Basis(), Vector3(0, 1.5, 0)))
		_solid(post, _box(Vector3(0.5, 0.08, 0.5)), PALETTE.wood_dark, Transform3D(Basis(), Vector3(0, 3.05, 0)), false)
		var glass := _solid(post, _cylinder(0.16, 0.16, 0.42, 6), PALETTE.glow, Transform3D(Basis(), Vector3(0, 3.3, 0)), false)
		glass.material_override = glass_material
		glass.add_to_group("lamp_glass")
		_solid(post, _cylinder(0.3, 0.0, 0.3, 6), PALETTE.wood_dark, Transform3D(Basis(), Vector3(0, 3.66, 0)), false)
		var light := OmniLight3D.new()
		light.position = Vector3(0, 3.3, 0)
		light.light_color = Color(1.0, 0.78, 0.5)
		light.light_energy = 2.2
		light.omni_range = 13.0
		light.omni_attenuation = 1.2
		light.light_volumetric_fog_energy = 1.2
		light.visible = false
		post.add_child(light)
		lamp_lights.append(light)
		lamp_positions.append(post.position + Vector3(0, 1.2, 0))
