class_name OceanGuard
extends Node
## Lia puede nadar en el mar, pero si se aleja demasiado de la costa la
## corriente la devuelve al ultimo punto seguro en tierra.

signal returned_to_shore

@export var player_path: NodePath
## Metros mar adentro, desde la costa, donde empieza la corriente.
@export var max_offshore: float = 55.0
## Ningun punto puede quedar mas lejos que esto del centro de la isla.
@export var hard_limit: float = 590.0

var last_safe_position: Vector3

var _player: Player


func _ready() -> void:
	_player = get_node_or_null(player_path)
	if _player:
		last_safe_position = _player.global_position


func _physics_process(_delta: float) -> void:
	if _player == null or _player.in_interior:
		return
	var p := _player.global_position
	if _player.is_on_floor() and p.y > IslandData.SEA_LEVEL + 0.4:
		last_safe_position = p
	elif too_far(p) or p.y < IslandData.SEA_FLOOR - 2.0:
		_return_to_shore()


## El punto esta mas alla de donde la corriente deja nadar.
static func limit_at(angle: float, offshore: float = 55.0, hard: float = 590.0) -> float:
	return minf(IslandData.coast_radius(angle) + offshore, hard)


func too_far(p: Vector3) -> bool:
	var flat := Vector2(p.x, p.z)
	return flat.length() > limit_at(atan2(flat.y, flat.x), max_offshore, hard_limit)


func _return_to_shore() -> void:
	# Un paso hacia tierra desde el ultimo punto seguro, para no quedar en el borde.
	var inland := Vector2(last_safe_position.x, last_safe_position.z)
	inland = inland.move_toward(Vector2.ZERO, 3.0)
	var point := IslandData.ground_point(inland.x, inland.y) + Vector3.UP * 0.2
	var facing := atan2(inland.x, inland.y)
	_player.teleport(point, facing)
	returned_to_shore.emit()
