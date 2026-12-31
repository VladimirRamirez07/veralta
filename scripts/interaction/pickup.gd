class_name Pickup
extends Node3D
## Algo que Lia recoge con E: una pagina del diario, un Eco de piedra, un
## ingrediente, una caja, el tesoro, o una vista para dibujar. Cada uno tiene
## un id unico; al recogerlo se guarda la bandera "picked:<id>" para que no
## vuelva a aparecer al cargar la partida.

signal picked(pickup: Pickup)

## page, echo, ingredient, crate, treasure, vista
@export var kind: String = "echo"
@export var item_id: String = "echo"
@export var pickup_id: String = ""
@export var prompt_text: String = "Recoger"
## Bandera necesaria para poder recogerlo (vacio = siempre).
@export var requires_flag: String = ""
@export var locked_prompt: String = ""
## Nombre que completa prompt_text ("Recoger %s"), si hace falta.
@export var prompt_arg: String = ""

var interactable: Interactable
var _visual: Node3D
var _spin: float = 0.0


func _ready() -> void:
	interactable = Interactable.new()
	interactable.radius = 2.4
	interactable.position = Vector3(0, 0.6, 0)
	interactable.interacted.connect(_on_interacted)
	add_child(interactable)
	_visual = Node3D.new()
	add_child(_visual)
	_build_visual()
	_spin = hash(pickup_id) % 100 / 100.0 * TAU
	refresh_prompt()


func available() -> bool:
	return requires_flag == "" or Game.state().has_flag(requires_flag)


func refresh_prompt() -> void:
	var open := available() or locked_prompt == ""
	interactable.prompt = prompt_text if open else locked_prompt
	interactable.prompt_arg = prompt_arg if open else ""


func _on_interacted(_by: Player) -> void:
	if not available():
		return
	Game.state().set_flag("picked:" + pickup_id)
	picked.emit(self)
	queue_free()


func _process(delta: float) -> void:
	refresh_prompt()
	if kind in ["page", "echo", "gear"]:
		_spin += delta * 1.6
		_visual.rotation.y = _spin
		_visual.position.y = 0.15 + sin(_spin * 1.3) * 0.08


func _build_visual() -> void:
	match kind:
		"page":
			var paper := _mat(Color(0.95, 0.9, 0.78), 0.4)
			_add(_box(Vector3(0.32, 0.42, 0.02)), paper, Vector3(0, 0.75, 0), Vector3(0.2, 0, 0.15))
		"echo":
			var glow := _mat(Color(0.5, 0.92, 0.95), 2.2)
			var prism := CylinderMesh.new()
			prism.top_radius = 0.0
			prism.bottom_radius = 0.16
			prism.height = 0.34
			prism.radial_segments = 5
			prism.rings = 1
			_add(prism, glow, Vector3(0, 0.82, 0), Vector3.ZERO)
			var bottom := prism.duplicate() as CylinderMesh
			_add(bottom, glow, Vector3(0, 0.48, 0), Vector3(PI, 0, 0))
			var light := OmniLight3D.new()
			light.light_color = Color(0.5, 0.92, 0.95)
			light.light_energy = 0.8
			light.omni_range = 3.0
			light.position = Vector3(0, 0.65, 0)
			_visual.add_child(light)
		"ingredient":
			var leaf := _mat(Color(Inventory.definition(item_id).get("color", "#6fae5a")), 0.15)
			for k in 5:
				var a := TAU * k / 5.0
				_add(_box(Vector3(0.08, 0.32, 0.03)), leaf, Vector3(cos(a) * 0.08, 0.16, sin(a) * 0.08), Vector3(0.3 * cos(a), a, 0.3 * sin(a)))
		"crate":
			var wood := _mat(Color(0.6, 0.45, 0.3), 0.0)
			_add(_box(Vector3(0.8, 0.6, 0.6)), wood, Vector3(0, 0.3, 0), Vector3(0, 0.4, 0.06))
			_add(_box(Vector3(0.84, 0.08, 0.64)), _mat(Color(0.4, 0.3, 0.2), 0.0), Vector3(0, 0.45, 0), Vector3(0, 0.4, 0.06))
		"treasure":
			var stone := _mat(Color(0.55, 0.54, 0.5), 0.0)
			_add(_box(Vector3(0.9, 0.5, 0.7)), stone, Vector3(0, 0.2, 0), Vector3(0.1, 0.6, 0.05))
		"gear":
			var bronze := _mat(Color(0.79, 0.62, 0.3), 0.25)
			var ring := CylinderMesh.new()
			ring.top_radius = 0.28
			ring.bottom_radius = 0.28
			ring.height = 0.08
			ring.radial_segments = 10
			ring.rings = 1
			_add(ring, bronze, Vector3(0, 0.7, 0), Vector3(PI / 2.0, 0, 0))
			for k in 8:
				var a := TAU * k / 8.0
				_add(_box(Vector3(0.1, 0.1, 0.08)), bronze, Vector3(cos(a) * 0.32, 0.7 + sin(a) * 0.32, 0), Vector3(0, 0, a))
		"vista":
			var stone2 := _mat(Color(0.6, 0.58, 0.54), 0.0)
			for k in 3:
				var s := 0.36 - k * 0.09
				_add(_box(Vector3(s, 0.16, s)), stone2, Vector3(0, 0.08 + k * 0.16, 0), Vector3(0, k * 0.5, 0))
			_add(_box(Vector3(0.03, 0.9, 0.03)), _mat(Color(0.42, 0.3, 0.2), 0.0), Vector3(0, 0.9, 0), Vector3.ZERO)
			_add(_box(Vector3(0.32, 0.18, 0.01)), _mat(Color(0.8, 0.3, 0.25), 0.0), Vector3(0.17, 1.22, 0), Vector3.ZERO)


func _add(mesh: PrimitiveMesh, mat: Material, pos: Vector3, rot: Vector3) -> void:
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	_visual.add_child(mi)


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _mat(color: Color, emission: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m
