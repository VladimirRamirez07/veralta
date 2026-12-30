class_name ZoneTracker
extends Node
## Revisa en que zona de la isla esta Lia y avisa al entrar a una nueva.
## Guarda las zonas visitadas (el mapa de la Fase 3 las va a usar).

signal zone_entered(zone: Dictionary, first_visit: bool)

@export var target_path: NodePath
@export var check_interval: float = 0.25

var current_zone_id: String = ""
var visited: Dictionary = {}

var _target: Node3D
var _timer: float = 0.0


func _ready() -> void:
	_target = get_node_or_null(target_path)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = check_interval
	check_now()


## Revisa la zona en este momento, sin esperar el intervalo.
func check_now() -> void:
	if _target == null:
		return
	var p := _target.global_position
	var zone := IslandData.zone_at(p.x, p.z)
	# Entre zonas (campo abierto) se conserva la ultima.
	if zone.is_empty() or zone.id == current_zone_id:
		return
	current_zone_id = zone.id
	var first := not visited.has(zone.id)
	visited[zone.id] = true
	zone_entered.emit(zone, first)
