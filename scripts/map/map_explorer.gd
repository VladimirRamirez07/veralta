class_name MapExplorer
extends Node
## Dibuja el mapa alrededor de Lia mientras camina.

@export var target_path: NodePath
@export var interval: float = 0.2

var map_data: MapData
## Radio de dibujo actual en metros (0 = no dibuja). La isla lo cambia segun
## sea de dia o de noche y la linterna.
var radius: float = MapData.REVEAL_RADIUS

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
	if map_data and _target and radius > 0.0:
		map_data.reveal(_target.global_position.x, _target.global_position.z, radius)
