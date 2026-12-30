class_name ShadowSpawner
extends Node3D
## Hace aparecer Sombras alrededor de Lia mientras ella esta dentro de la
## bruma. Recuerda el ultimo punto mapeado donde estuvo, que es hacia donde
## las Sombras la empujan.

signal shadow_spawned(shadow: MistShadow)
signal player_pushed

const SPAWN_INTERVAL: float = 2.5
const MAX_SHADOWS: int = 3
const SPAWN_DISTANCE_MIN: float = 9.0
const SPAWN_DISTANCE_MAX: float = 14.0

var player: Player
var mist: Mist
var last_mapped_point: Vector3
var push_count: int = 0

var _timer: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(who: Player, the_mist: Mist) -> void:
	player = who
	mist = the_mist
	last_mapped_point = player.global_position
	_rng.seed = IslandData.SEED + 99


func active_shadows() -> Array[MistShadow]:
	var list: Array[MistShadow] = []
	for child in get_children():
		if child is MistShadow and not (child as MistShadow).is_dissolving:
			list.append(child)
	return list


func player_in_mist() -> bool:
	return mist != null and player != null and mist.is_in_mist(player.global_position)


func _process(delta: float) -> void:
	if player == null or mist == null:
		return
	var p := player.global_position
	if not player_in_mist() and player.is_on_floor():
		last_mapped_point = p
	if not player_in_mist():
		_timer = minf(_timer, 0.6)
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = SPAWN_INTERVAL
		if active_shadows().size() < MAX_SHADOWS:
			spawn_near_player()


## Crea una Sombra a unos metros de Lia, dentro de la bruma y fuera de la luz.
func spawn_near_player() -> MistShadow:
	for attempt in 8:
		var angle := _rng.randf() * TAU
		var dist := _rng.randf_range(SPAWN_DISTANCE_MIN, SPAWN_DISTANCE_MAX)
		var p := player.global_position + Vector3(cos(angle), 0.0, sin(angle)) * dist
		p.y = IslandData.height_at(p.x, p.z) + 0.9
		if p.y < IslandData.SEA_LEVEL + 1.0:
			continue
		if not mist.is_in_mist(p) or mist.lit_by_lantern(p):
			continue
		var shadow := MistShadow.new()
		shadow.player = player
		shadow.mist = mist
		shadow.safe_point = func() -> Vector3: return last_mapped_point
		shadow.pushed_player.connect(_on_pushed)
		add_child(shadow)
		shadow.global_position = p
		shadow_spawned.emit(shadow)
		return shadow
	return null


func clear_all() -> void:
	for s in active_shadows():
		s.dissolve()


func _on_pushed() -> void:
	push_count += 1
	player_pushed.emit()
