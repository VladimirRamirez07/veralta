extends Node
## Guardado de partidas. La ranura 0 es la automatica (al dormir, al encender
## un mirador y al cambiar de zona); las ranuras 1 a 3 son manuales, desde la
## pausa. Cada partida es un JSON en user://saves.
##
## Cargar es en dos pasos: begin_load pone las banderas de la historia en
## GameState y deja la partida en "pending"; la isla la termina de aplicar
## (posicion, inventario, mapa, misiones) en su _ready.

signal saved(slot: int)

const AUTO_SLOT: int = 0
const MANUAL_SLOTS: int = 3
const VERSION: int = 1

var save_dir: String = "user://saves"
## Partida a aplicar cuando la isla termine de armarse, o vacio.
var pending: Dictionary = {}
## Ranura de la que vino la partida actual (-1 si es nueva).
var current_slot: int = -1


func slot_path(slot: int) -> String:
	return "%s/slot_%d.json" % [save_dir, slot]


func write(slot: int, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(save_dir)
	var payload := data.duplicate(true)
	payload["version"] = VERSION
	payload["slot"] = slot
	payload["saved_at"] = int(Time.get_unix_time_from_system())
	# Primero a un archivo temporal: si algo falla, la partida anterior sigue sana.
	var tmp := slot_path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	if FileAccess.file_exists(slot_path(slot)):
		DirAccess.remove_absolute(slot_path(slot))
	if DirAccess.rename_absolute(tmp, slot_path(slot)) != OK:
		return false
	current_slot = slot
	saved.emit(slot)
	return true


func read(slot: int) -> Dictionary:
	if not FileAccess.file_exists(slot_path(slot)):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(slot_path(slot))) != OK:
		return {}
	var data: Variant = json.data
	if not data is Dictionary or int(data.get("version", 0)) < 1:
		return {}
	return data


func exists(slot: int) -> bool:
	return not read(slot).is_empty()


func delete(slot: int) -> void:
	if FileAccess.file_exists(slot_path(slot)):
		DirAccess.remove_absolute(slot_path(slot))


## Resumen para mostrar en los menus: zona, fecha, tiempo jugado, acto.
func info(slot: int) -> Dictionary:
	var data := read(slot)
	if data.is_empty():
		return {"exists": false}
	return {
		"exists": true,
		"zone": str(data.get("zone_name", "")),
		"saved_at": int(data.get("saved_at", 0)),
		"playtime": float(data.get("playtime", 0.0)),
		"map": float(data.get("map_ratio", 0.0)),
		"chapter": str(data.get("chapter", "")),
	}


## La ranura guardada mas reciente, o -1 si no hay ninguna.
func latest_slot() -> int:
	var best := -1
	var best_time := -1
	for slot in range(0, MANUAL_SLOTS + 1):
		var data := read(slot)
		if data.is_empty():
			continue
		var t := int(data.get("saved_at", 0))
		if t > best_time:
			best_time = t
			best = slot
	return best


func has_any() -> bool:
	return latest_slot() >= 0


## Prepara una partida nueva.
func begin_new() -> void:
	pending = {}
	current_slot = -1
	get_node("/root/GameState").reset()


## Prepara la carga de una ranura (antes de entrar a la isla).
func begin_load(slot: int) -> bool:
	var data := read(slot)
	if data.is_empty():
		return false
	var gs := get_node("/root/GameState")
	gs.reset()
	gs.from_dict(data.get("state", {}))
	pending = data
	current_slot = slot
	return true


## La isla toma la partida pendiente (una sola vez).
func take_pending() -> Dictionary:
	var data := pending
	pending = {}
	return data


## "1:05:30" o "12:04".
static func format_playtime(seconds: float) -> String:
	var s := int(seconds)
	@warning_ignore("integer_division")
	var h := s / 3600
	@warning_ignore("integer_division")
	var m := (s % 3600) / 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, s % 60]
	return "%d:%02d" % [m, s % 60]


static func format_date(unix: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return "%02d/%02d/%d %02d:%02d" % [d.day, d.month, d.year, d.hour, d.minute]
