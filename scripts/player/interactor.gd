class_name Interactor
extends Node
## Busca lo interactuable mas cercano delante de Lia y lo activa con E.

signal focus_changed(target: Interactable)
## Lia uso algo (para la animacion de tocar o recoger).
signal used(target: Interactable)

## Que tan de frente tiene que estar (producto punto con la mirada).
const FACING_MIN: float = 0.1

var player: Player
var focused: Interactable


func _ready() -> void:
	player = get_parent() as Player


func _physics_process(_delta: float) -> void:
	var best: Interactable = null
	if player.input_enabled and not Game.state().ui_busy:
		best = find_best()
	if best != focused:
		focused = best
		focus_changed.emit(focused)


func find_best() -> Interactable:
	var origin := player.global_position
	var yaw := player.model.rotation.y
	var facing := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var best: Interactable = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("interactables"):
		var it := node as Interactable
		if it == null or not it.enabled or not it.is_visible_in_tree():
			continue
		var to := it.global_position - origin
		# Algo muy arriba o muy abajo (otro piso, un interior) no cuenta.
		if absf(to.y) > 3.5:
			continue
		to.y = 0.0
		var d := to.length()
		var score := d - it.priority * 2.0
		if d > it.radius or score >= best_d:
			continue
		if d > 0.6 and facing.dot(to / d) < FACING_MIN:
			continue
		best = it
		best_d = score
	return best


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and focused and player.input_enabled and not Game.state().ui_busy:
		get_viewport().set_input_as_handled()
		var target := focused
		used.emit(target)
		target.interact(player)
