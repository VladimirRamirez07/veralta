class_name LightPuzzle
extends Node3D
## El acertijo de luz de un mirador. Lia enciende el brasero, gira los
## espejos y, cuando hace falta, le pide a Kiko que se pare en la placa para
## bajar la compuerta de cristal. Si el rayo llega a la torre, el mirador se
## enciende para siempre (bandera "lit_<id>").

signal solved(id: String)
signal beam_changed

const BEAM_COLOR := Color(1.0, 0.86, 0.5)
const MIRROR_COLOR := Color(0.78, 0.88, 0.95)
const CRYSTAL_COLOR := Color(0.45, 0.75, 1.0)
const STONE := Color(0.45, 0.44, 0.42)
const STONE_LIGHT := Color(0.6, 0.58, 0.54)

var id: String = ""
var kiko: Kiko
var mirror_states: Array = []
var source_lit: bool = false
var is_solved: bool = false
var gate_open: bool = false
## Ultimo recorrido del rayo (ver LookoutData.trace).
var last_trace: Dictionary = {}

var _def: Dictionary
var _mirror_pivots: Array[Node3D] = []
var _mirror_interactables: Array[Interactable] = []
var _source_flame: MeshInstance3D
var _source_interactable: Interactable
var _plate_interactable: Interactable
var _plate_glyph: StandardMaterial3D
var _gate: Node3D
var _beam_root: Node3D
var _beam_pool: Array[MeshInstance3D] = []
var _beam_material: StandardMaterial3D
var _glow_material: StandardMaterial3D
var _glow_pool: Array[MeshInstance3D] = []
var _top_flame: MeshInstance3D
var _top_light: OmniLight3D
var _gate_tween: Tween


func setup(lookout_id: String, guardian: Kiko) -> void:
	id = lookout_id
	kiko = guardian
	_def = LookoutData.LOOKOUTS[id]
	name = id.to_pascal_case() + "Puzzle"
	mirror_states = LookoutData.start_states(id)
	_build()
	if Game.state().has_flag(flag()):
		source_lit = true
		mirror_states = LookoutData.solution(id)
		for k in mirror_states.size():
			_mirror_pivots[k].rotation.y = _mirror_yaw(int(mirror_states[k]))
		_set_solved(false)
	_refresh_beam()


## Bandera que guarda que este mirador ya esta encendido.
func flag() -> String:
	return "lit_" + id


func has_gate() -> bool:
	return _def.has("gate")


## Enciende el brasero que da origen al rayo.
func light_source() -> void:
	if source_lit:
		return
	source_lit = true
	_source_flame.visible = true
	_source_interactable.enabled = false
	_refresh_beam()


## Gira un espejo entre "/" y "\".
func toggle_mirror(index: int) -> void:
	if is_solved or index < 0 or index >= mirror_states.size():
		return
	mirror_states[index] = 1 - int(mirror_states[index])
	var pivot := _mirror_pivots[index]
	var tween := pivot.create_tween()
	tween.tween_property(pivot, "rotation:y", _mirror_yaw(int(mirror_states[index])), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_refresh_beam()


func plate_point() -> Vector3:
	return LookoutData.cell_point(id, _def.plate) + Vector3.UP * 0.25


## Kiko esta parado sobre la placa.
func kiko_on_plate() -> bool:
	if not has_gate() or kiko == null or not kiko.is_awake:
		return false
	var p := plate_point()
	var k := kiko.global_position
	return Vector2(k.x - p.x, k.z - p.z).length() < 1.1 and absf(k.y - p.y) < 1.5


func _physics_process(_delta: float) -> void:
	if not has_gate():
		return
	var open := is_solved or kiko_on_plate()
	if open != gate_open:
		gate_open = open
		_animate_gate()
		_plate_glyph.emission_energy_multiplier = 2.5 if open else 0.2
		_refresh_beam()
	if _plate_interactable:
		_update_plate_prompt()


func _refresh_beam() -> void:
	last_trace = LookoutData.trace(id, mirror_states, gate_open or not has_gate())
	_draw_beam()
	beam_changed.emit()
	if source_lit and not is_solved and last_trace.solved:
		_set_solved(true)


func _set_solved(announce: bool) -> void:
	is_solved = true
	gate_open = true
	_source_flame.visible = true
	_source_interactable.enabled = false
	for i in _mirror_interactables:
		i.enabled = false
	if _plate_interactable:
		_plate_interactable.enabled = false
	if has_gate():
		_animate_gate()
	_top_flame.visible = true
	_top_light.visible = true
	if announce:
		Game.state().set_flag(flag())
		if kiko and kiko.hold_point != null:
			kiko.release()
		solved.emit(id)


# --- construccion -----------------------------------------------------------------------

func _build() -> void:
	_beam_material = StandardMaterial3D.new()
	_beam_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_material.albedo_color = BEAM_COLOR
	_beam_material.emission_enabled = true
	_beam_material.emission = BEAM_COLOR
	_beam_material.emission_energy_multiplier = 3.0
	_glow_material = StandardMaterial3D.new()
	_glow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_material.albedo_color = Color(1.0, 0.8, 0.4, 0.35)
	_beam_root = Node3D.new()
	_beam_root.name = "Beam"
	add_child(_beam_root)
	_build_source()
	for k in _def.mirrors.size():
		_build_mirror(k)
	if has_gate():
		_build_gate()
		_build_plate()
	_build_top()


func _build_source() -> void:
	var src: Dictionary = _def.source
	var root := Node3D.new()
	root.name = "Brazier"
	root.position = LookoutData.cell_point(id, src.cell)
	add_child(root)
	_mesh(root, _cyl(0.7, 0.5, 1.0, 8), STONE, Vector3(0, 0.5, 0))
	_mesh(root, _cyl(0.45, 0.75, 0.4, 8), STONE_LIGHT, Vector3(0, 1.2, 0))
	_source_flame = _mesh(root, _cyl(0.0, 0.4, 0.8, 6), BEAM_COLOR, Vector3(0, 1.8, 0), 4.0)
	_source_flame.visible = false
	var dir: Vector2i = src.dir
	var mouth := _mesh(root, _box(Vector3(0.5, 0.5, 0.5)), STONE_LIGHT, Vector3(dir.x * 0.6, BEAM_HEIGHT_LOCAL, dir.y * 0.6))
	mouth.rotation.y = PI / 4.0
	_source_interactable = Interactable.new()
	_source_interactable.prompt = "Encender el brasero"
	_source_interactable.radius = 2.6
	_source_interactable.priority = 1.0
	_source_interactable.position = Vector3(0, 1.0, 0)
	_source_interactable.interacted.connect(func(_by: Player) -> void: light_source())
	root.add_child(_source_interactable)


const BEAM_HEIGHT_LOCAL: float = LookoutData.BEAM_HEIGHT


func _mirror_yaw(state: int) -> float:
	# El panel queda a lo largo de la diagonal: "/" va de (-1, 1) a (1, -1).
	var d := Vector2(1.0, -1.0) if state == 0 else Vector2(1.0, 1.0)
	return atan2(-d.y, d.x)


func _build_mirror(k: int) -> void:
	var m: Dictionary = _def.mirrors[k]
	var root := Node3D.new()
	root.name = "Mirror%d" % (k + 1)
	root.position = LookoutData.cell_point(id, m.cell)
	add_child(root)
	_mesh(root, _cyl(0.55, 0.45, 0.5, 8), STONE, Vector3(0, 0.25, 0))
	var pivot := Node3D.new()
	pivot.position = Vector3(0, 0.5, 0)
	pivot.rotation.y = _mirror_yaw(int(mirror_states[k]))
	root.add_child(pivot)
	_mesh(pivot, _box(Vector3(2.0, 1.5, 0.14)), STONE_LIGHT, Vector3(0, BEAM_HEIGHT_LOCAL - 0.5, 0))
	_mesh(pivot, _box(Vector3(1.8, 1.3, 0.18)), MIRROR_COLOR, Vector3(0, BEAM_HEIGHT_LOCAL - 0.5, 0), 0.4)
	_mirror_pivots.append(pivot)
	var it := Interactable.new()
	it.prompt = "Girar el espejo"
	it.radius = 2.4
	it.priority = 1.0
	it.position = Vector3(0, 1.0, 0)
	it.interacted.connect(func(_by: Player) -> void: toggle_mirror(k))
	root.add_child(it)
	_mirror_interactables.append(it)
	# Colision baja para que Lia no atraviese el pedestal.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.55
	cyl.height = 2.2
	shape.shape = cyl
	shape.position = Vector3(0, 1.1, 0)
	body.add_child(shape)
	root.add_child(body)


func _build_gate() -> void:
	var root := Node3D.new()
	root.name = "GateBase"
	root.position = LookoutData.cell_point(id, _def.gate)
	add_child(root)
	_mesh(root, _box(Vector3(2.4, 0.3, 2.4)), STONE, Vector3(0, 0.15, 0))
	_gate = Node3D.new()
	_gate.name = "Gate"
	root.add_child(_gate)
	_mesh(_gate, _box(Vector3(1.2, 2.6, 1.2)), CRYSTAL_COLOR, Vector3(0, 1.3, 0), 1.2)


func _animate_gate() -> void:
	if _gate == null:
		return
	if _gate_tween and _gate_tween.is_valid():
		_gate_tween.kill()
	_gate_tween = _gate.create_tween()
	_gate_tween.tween_property(_gate, "position:y", -2.5 if gate_open else 0.0, 0.4).set_trans(Tween.TRANS_QUAD)


func _build_plate() -> void:
	var root := Node3D.new()
	root.name = "Plate"
	root.position = LookoutData.cell_point(id, _def.plate)
	add_child(root)
	_mesh(root, _cyl(1.0, 1.0, 0.2, 10), STONE_LIGHT, Vector3(0, 0.1, 0))
	var glyph := _mesh(root, _cyl(0.45, 0.45, 0.06, 8), CRYSTAL_COLOR, Vector3(0, 0.23, 0), 0.2)
	_plate_glyph = glyph.material_override
	_plate_interactable = Interactable.new()
	_plate_interactable.radius = 2.6
	_plate_interactable.priority = 1.0
	_plate_interactable.position = Vector3(0, 0.6, 0)
	_plate_interactable.interacted.connect(func(_by: Player) -> void: _on_plate())
	root.add_child(_plate_interactable)
	_update_plate_prompt()


func _update_plate_prompt() -> void:
	if kiko == null or not kiko.is_awake:
		_plate_interactable.prompt = "Una placa con el símbolo de Kiko"
	elif kiko.hold_point != null:
		_plate_interactable.prompt = "Llamar a Kiko"
	else:
		_plate_interactable.prompt = "Pedirle a Kiko que se quede aquí"


func _on_plate() -> void:
	if kiko == null or not kiko.is_awake:
		return
	if kiko.hold_point != null:
		kiko.release()
	else:
		kiko.hold_at(plate_point())


func _build_top() -> void:
	var top := Vector3(LookoutData.center(id).x, LookoutData.top_height(id) + 16.9, LookoutData.center(id).y)
	_top_flame = _mesh(self, _cyl(0.0, 0.9, 1.8, 6), BEAM_COLOR, top, 5.0)
	_top_flame.top_level = true
	_top_flame.global_position = top
	_top_flame.visible = false
	_top_light = OmniLight3D.new()
	_top_light.light_color = BEAM_COLOR
	_top_light.light_energy = 3.0
	_top_light.omni_range = 34.0
	_top_light.top_level = true
	add_child(_top_light)
	_top_light.global_position = top + Vector3.UP * 0.6
	_top_light.visible = false


# --- el rayo ----------------------------------------------------------------------------

## Puntos del rayo en el mundo, de esquina en esquina.
func beam_points() -> PackedVector3Array:
	var pts := PackedVector3Array()
	if not source_lit or last_trace.is_empty():
		return pts
	var path: Array = last_trace.path
	var up := Vector3.UP * LookoutData.BEAM_HEIGHT
	for k in path.size():
		var cell: Vector2i = path[k]
		var p := LookoutData.cell_point(id, cell) + up
		var last := k == path.size() - 1
		if last and k > 0:
			var prev: Vector2i = path[k - 1]
			var dir := Vector3(cell.x - prev.x, 0, cell.y - prev.y)
			if last_trace.solved:
				p -= dir * 2.0
			elif last_trace.blocked:
				p -= dir * 0.7
			else:
				# Se pierde fuera de la plataforma.
				p -= dir * (LookoutData.CELL * 0.5 - 0.4)
		pts.append(p)
	return pts


func _draw_beam() -> void:
	var pts := beam_points()
	var segments := maxi(pts.size() - 1, 0)
	while _beam_pool.size() < segments:
		_beam_pool.append(_beam_segment(0.12, _beam_material))
		_glow_pool.append(_beam_segment(0.34, _glow_material))
	for k in _beam_pool.size():
		for mi in [_beam_pool[k], _glow_pool[k]]:
			if k >= segments:
				mi.visible = false
				continue
			var a := pts[k]
			var b := pts[k + 1]
			var length := a.distance_to(b)
			mi.visible = length > 0.01
			if not mi.visible:
				continue
			var dir := (b - a) / length
			var beam_basis := Basis(Quaternion(Vector3.UP, dir)) * Basis.from_scale(Vector3(1.0, length, 1.0))
			mi.global_transform = Transform3D(beam_basis, (a + b) * 0.5)


func _beam_segment(radius: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	mi.mesh = cyl
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	_beam_root.add_child(mi)
	return mi


# --- utilidades --------------------------------------------------------------------------

func _mesh(parent: Node3D, mesh: PrimitiveMesh, color: Color, pos: Vector3, emission: float = 0.0) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(bottom: float, top: float, height: float, sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return m


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m
