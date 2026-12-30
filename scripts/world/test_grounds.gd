extends Node3D
## Zona de pruebas de movimiento (Fase 1). Se arma por datos al iniciar:
## bloques de salto de varias alturas, rampas caminable y empinada, plataformas
## con huecos y un muro para probar la colision de la camara.
## La isla real la reemplaza en la Fase 2.

const SPAWN_POINT := Vector3(0.0, 0.0, 6.0)

## Alturas de bloques que se deben poder subir saltando y una que no.
const REACHABLE_HEIGHTS: Array[float] = [0.5, 1.0, 1.2]
const UNREACHABLE_HEIGHT: float = 2.0

## Huecos entre plataformas: el primero se salta caminando, los otros corriendo.
const GAPS: Array[float] = [2.0, 3.5, 4.5]

## Centro del muro para probar la colision de la camara.
const CAMERA_WALL_X: float = 22.0

const COLORS := {
	"grass": Color(0.47, 0.63, 0.35),
	"sand": Color(0.86, 0.77, 0.56),
	"stone": Color(0.58, 0.56, 0.53),
	"blocked": Color(0.68, 0.4, 0.36),
	"wood": Color(0.55, 0.4, 0.27),
	"slate": Color(0.4, 0.45, 0.5),
}

## Cada bloque: nombre, tamano, posicion del centro, rotacion en X (grados), color.
var blocks: Array[Dictionary] = []

var _materials: Dictionary = {}

@onready var player: Player = $Player
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	_build_layout()
	for block in blocks:
		_spawn_block(block)
	var version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Veralta  v%s  -  Fase 1" % version
	player.teleport(SPAWN_POINT, 0.0)


func _build_layout() -> void:
	blocks.append(_block("Ground", Vector3(80, 1, 80), Vector3(0, -0.5, 0), 0.0, "grass"))
	# Bloques de salto, de izquierda a derecha.
	var x := -9.0
	for i in REACHABLE_HEIGHTS.size():
		var h := REACHABLE_HEIGHTS[i]
		blocks.append(_block(step_name(i), Vector3(3, h, 3), Vector3(x, h / 2.0, -8), 0.0, "sand"))
		x += 4.0
	blocks.append(_block("StepTooHigh", Vector3(3, UNREACHABLE_HEIGHT, 3), Vector3(x, UNREACHABLE_HEIGHT / 2.0, -8), 0.0, "blocked"))
	# Rampa caminable (25 grados) con una plataforma arriba.
	blocks.append(_ramp("RampGentle", 25.0, 10.0, Vector3(8, 0, -6), "stone"))
	var top := _ramp_top(25.0, 10.0, Vector3(8, 0, -6))
	blocks.append(_block("RampGentleTop", Vector3(4, 0.4, 4), Vector3(8, top.y - 0.2, top.z - 2.0), 0.0, "stone"))
	# Rampa demasiado empinada (55 grados).
	blocks.append(_ramp("RampSteep", 55.0, 8.0, Vector3(14, 0, -6), "blocked"))
	# Plataformas con huecos crecientes, todas con la parte de arriba a 1 m.
	var z := 0.0
	blocks.append(_block("GapStart", Vector3(3, 1, 3), Vector3(-16, 0.5, z), 0.0, "wood"))
	for i in GAPS.size():
		z -= 3.0 + GAPS[i]
		blocks.append(_block("Gap_%d" % (i + 1), Vector3(3, 1, 3), Vector3(-16, 0.5, z), 0.0, "wood"))
	# Muro alto a la derecha, para probar la colision de la camara.
	blocks.append(_block("CameraWall", Vector3(1, 8, 20), Vector3(CAMERA_WALL_X, 4, 0), 0.0, "slate"))


## Nombre del bloque de salto numero i (los nombres de nodo no admiten puntos).
static func step_name(i: int) -> String:
	return "Step_%d" % (i + 1)


func _block(block_name: String, size: Vector3, center: Vector3, tilt_deg: float, color: String) -> Dictionary:
	return {"name": block_name, "size": size, "center": center, "tilt": tilt_deg, "color": color}


## Rampa que sube hacia -Z desde base (borde bajo a nivel del suelo).
func _ramp(block_name: String, angle_deg: float, length: float, base: Vector3, color: String) -> Dictionary:
	var a := deg_to_rad(angle_deg)
	# Se baja medio grosor para que la cara de arriba arranque al ras del suelo.
	var center := base + Vector3(0.0, sin(a) * length / 2.0 - 0.2 / cos(a), -cos(a) * length / 2.0)
	return _block(block_name, Vector3(4, 0.4, length), center, angle_deg, color)


func _ramp_top(angle_deg: float, length: float, base: Vector3) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return base + Vector3(0.0, sin(a) * length, -cos(a) * length)


func _spawn_block(data: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = data.name
	body.collision_layer = 1
	body.position = data.center
	body.rotation.x = deg_to_rad(data.tilt)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = data.size
	box.material = _material(data.color)
	mesh.mesh = box
	body.add_child(mesh)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = data.size
	collision.shape = shape
	body.add_child(collision)
	$Blocks.add_child(body)


func _material(color_name: String) -> StandardMaterial3D:
	if not _materials.has(color_name):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = COLORS[color_name]
		mat.roughness = 1.0
		_materials[color_name] = mat
	return _materials[color_name]
