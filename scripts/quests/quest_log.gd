class_name QuestLog
extends RefCounted
## Misiones de la partida. Cada mision tiene objetivos en orden; se avanza al
## cumplirse el actual. Tipos de objetivo:
##   collect: tener "count" del objeto "item" en el inventario
##   flag:    que la bandera "flag" este puesta (los dialogos las ponen)
##   visit:   llegar a "radius" metros del punto de referencia "landmark"
## Una mision empieza cuando se pone su "start_flag" (vacio = al empezar el
## juego). Mientras un objetivo esta activo, la bandera "q:<mision>:<objetivo>"
## esta puesta, para que los dialogos sepan que ofrecer.

signal quest_started(id: String)
signal objective_completed(id: String, objective: Dictionary)
signal quest_completed(id: String)
signal changed

const PATH := "res://data/quests_%s.json"

static var _defs: Dictionary = {}

## id -> {"state": "active" | "done", "step": indice del objetivo actual}
var progress: Dictionary = {}
var tracked: String = ""
var _evaluating: bool = false
var _pending: bool = false

var _inventory: Inventory
var _state: Node
var _rewards: Callable


static var _translated: Dictionary = {}


## Las misiones con sus textos en el idioma actual (los datos estan en espanol).
static func definitions() -> Dictionary:
	if _defs.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH % "es"))
		_defs = parsed if parsed is Dictionary else {}
	var locale := TranslationServer.get_locale()
	if not _translated.has(locale):
		var out := {}
		for id in _defs:
			var d: Dictionary = (_defs[id] as Dictionary).duplicate(true)
			for key in ["title", "description", "giver"]:
				if d.has(key):
					d[key] = TranslationServer.translate(str(d[key]))
			for obj in d.get("objectives", []):
				obj.text = TranslationServer.translate(str(obj.text))
			out[id] = d
		_translated[locale] = out
	return _translated[locale]


## rewards: funcion que recibe (id, reward) para aplicar premios que no son
## objetos ni banderas (capacidad de aceite, revelar la costa...).
func setup(inventory: Inventory, game_state: Node, rewards: Callable) -> void:
	_inventory = inventory
	_state = game_state
	_rewards = rewards
	_inventory.item_added.connect(func(_id: String, _c: int, _t: int) -> void: evaluate())
	_state.flag_changed.connect(func(_f: String, _v: Variant) -> void: evaluate())
	evaluate()


func state(id: String) -> String:
	return progress.get(id, {}).get("state", "inactive")


func is_active(id: String) -> bool:
	return state(id) == "active"


func is_done(id: String) -> bool:
	return state(id) == "done"


func step(id: String) -> int:
	return int(progress.get(id, {}).get("step", 0))


func current_objective(id: String) -> Dictionary:
	var objectives: Array = definitions()[id].objectives
	var s := step(id)
	return objectives[s] if s < objectives.size() else {}


func active_ids() -> Array[String]:
	var out: Array[String] = []
	for id in definitions():
		if is_active(id):
			out.append(id)
	return out


func done_ids() -> Array[String]:
	var out: Array[String] = []
	for id in definitions():
		if is_done(id):
			out.append(id)
	return out


## Progreso de un objetivo de recoleccion, por ejemplo [2, 5].
func objective_progress(objective: Dictionary) -> Array:
	if objective.get("type") == "collect":
		return [mini(_inventory.count(objective.item), int(objective.count)), int(objective.count)]
	if objective.get("type") == "flags":
		return [mini(_flags_set(objective), int(objective.count)), int(objective.count)]
	return []


## Revisa todo: misiones que empiezan y objetivos que se cumplen.
func evaluate(player_position: Variant = null) -> void:
	# Marcar banderas aqui adentro vuelve a llamar a evaluate (flag_changed);
	# esas llamadas se juntan en una vuelta mas en vez de anidarse.
	if _evaluating:
		_pending = true
		return
	_evaluating = true
	_pending = true
	var any := false
	while _pending:
		_pending = false
		if _evaluate_once(player_position):
			any = true
	_evaluating = false
	if any:
		changed.emit()


func _evaluate_once(player_position: Variant) -> bool:
	var any := false
	for id in definitions():
		var def: Dictionary = definitions()[id]
		if state(id) == "inactive":
			var start: String = def.get("start_flag", "")
			if start == "" or _state.has_flag(start):
				progress[id] = {"state": "active", "step": 0}
				for item in def.get("start_items", {}):
					_inventory.add(item, int(def.start_items[item]))
				# La mision principal siempre gana el seguimiento en pantalla.
				if tracked == "" or def.get("kind") == "main":
					tracked = id
				_mark_step(id)
				quest_started.emit(id)
				any = true
		while is_active(id) and _objective_met(current_objective(id), player_position):
			var done_obj := current_objective(id)
			_state.clear_flag("q:%s:%s" % [id, done_obj.id])
			progress[id].step = step(id) + 1
			objective_completed.emit(id, done_obj)
			any = true
			if step(id) >= (def.objectives as Array).size():
				_complete(id)
			else:
				_mark_step(id)
	return any


func _mark_step(id: String) -> void:
	var obj := current_objective(id)
	if not obj.is_empty():
		_state.set_flag("q:%s:%s" % [id, obj.id])


func _objective_met(obj: Dictionary, player_position: Variant) -> bool:
	if obj.is_empty():
		return false
	match obj.get("type"):
		"collect":
			return _inventory.has(obj.item, int(obj.count))
		"flag":
			return _state.has_flag(obj.flag)
		"flags":
			return _flags_set(obj) >= int(obj.count)
		"visit":
			if player_position == null:
				return false
			var p: Vector2 = IslandData.LANDMARKS.get(obj.landmark, Vector2(INF, INF))
			var pp: Vector3 = player_position
			return Vector2(pp.x, pp.z).distance_to(p) <= float(obj.get("radius", 15.0))
	return false


## Cuantas de las banderas de un objetivo "flags" estan puestas.
func _flags_set(obj: Dictionary) -> int:
	var n := 0
	for f in obj.get("flags", []):
		if _state.has_flag(f):
			n += 1
	return n


func _complete(id: String) -> void:
	progress[id].state = "done"
	var reward: Dictionary = definitions()[id].get("reward", {})
	for item in reward.get("consume", {}):
		_inventory.remove(item, int(reward.consume[item]))
	for item in reward.get("items", {}):
		_inventory.add(item, int(reward.items[item]))
	if _rewards.is_valid():
		_rewards.call(id, reward)
	if reward.has("flag"):
		_state.set_flag(reward.flag)
	if tracked == id:
		var remaining := active_ids()
		tracked = remaining[0] if not remaining.is_empty() else ""
	quest_completed.emit(id)


func to_dict() -> Dictionary:
	return {"progress": progress.duplicate(true), "tracked": tracked}


func from_dict(data: Dictionary) -> void:
	progress = (data.get("progress", {}) as Dictionary).duplicate(true)
	tracked = str(data.get("tracked", ""))
	changed.emit()
