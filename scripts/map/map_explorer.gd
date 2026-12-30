class_name MapExplorer
extends Node
## Dibuja el mapa alrededor de Lia mientras camina.

@export var target_path: NodePath
@export var interval: float = 0.2

var map_data: MapData

var _target: Node3D
var _timer: float = 0.0


func _ready() -> void:
	_target = get_node_or_null(target_path)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = interval
	explore_now()


func explore_now() -> void:
	if map_data and _target:
		map_data.reveal(_target.global_position.x, _target.global_position.z)
