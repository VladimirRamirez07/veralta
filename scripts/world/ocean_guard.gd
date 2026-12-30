class_name OceanGuard
extends Node
## Si Lia se mete demasiado al mar, la corriente la devuelve al ultimo punto
## seguro en tierra. Nadar llega en la Fase 7; por ahora el mar es el limite.

signal returned_to_shore

@export var player_path: NodePath
## Profundidad bajo el nivel del mar a la que se activa la corriente.
@export var max_depth: float = 0.9

var last_safe_position: Vector3

var _player: Player


func _ready() -> void:
	_player = get_node_or_null(player_path)
	if _player:
		last_safe_position = _player.global_position


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	var p := _player.global_position
	if _player.is_on_floor() and p.y > IslandData.SEA_LEVEL + 0.4:
		last_safe_position = p
	elif p.y < IslandData.SEA_LEVEL - max_depth:
		_return_to_shore()


func _return_to_shore() -> void:
	# Un paso hacia tierra desde el ultimo punto seguro, para no quedar en el borde.
	var inland := Vector2(last_safe_position.x, last_safe_position.z)
	inland = inland.move_toward(Vector2.ZERO, 3.0)
	var point := IslandData.ground_point(inland.x, inland.y) + Vector3.UP * 0.2
	var facing := atan2(inland.x, inland.y)
	_player.teleport(point, facing)
	returned_to_shore.emit()
