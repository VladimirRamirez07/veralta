class_name Inventory
extends RefCounted
## Objetos de Lia: cantidad por id. Las definiciones (nombre, descripcion,
## categoria, color) vienen de data/items_<idioma>.json.

signal item_added(id: String, count: int, total: int)
signal item_removed(id: String, count: int, total: int)

const PATH := "res://data/items_%s.json"

static var _defs: Dictionary = {}

var items: Dictionary = {}


static var _translated: Dictionary = {}


## Los objetos con nombre y descripcion en el idioma actual. El archivo de
## datos esta en espanol; el resto sale de las traducciones.
static func definitions() -> Dictionary:
	if _defs.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH % "es"))
		_defs = parsed if parsed is Dictionary else {}
	var locale := TranslationServer.get_locale()
	if not _translated.has(locale):
		var out := {}
		for id in _defs:
			var d: Dictionary = (_defs[id] as Dictionary).duplicate()
			d.name = TranslationServer.translate(str(d.get("name", id)))
			d.description = TranslationServer.translate(str(d.get("description", "")))
			out[id] = d
		_translated[locale] = out
	return _translated[locale]


static func definition(id: String) -> Dictionary:
	return definitions().get(id, {"name": id, "description": "", "category": "quest", "color": "#cccccc"})


func count(id: String) -> int:
	return int(items.get(id, 0))


func has(id: String, amount: int = 1) -> bool:
	return count(id) >= amount


func add(id: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	items[id] = count(id) + amount
	item_added.emit(id, amount, count(id))


func remove(id: String, amount: int = 1) -> bool:
	if not has(id, amount):
		return false
	items[id] = count(id) - amount
	if items[id] == 0:
		items.erase(id)
	item_removed.emit(id, amount, count(id))
	return true


## Ids presentes de una categoria (quest, key, collectible), ordenados.
func ids_in(category: String) -> Array[String]:
	var out: Array[String] = []
	for id in items:
		if definition(id).get("category") == category:
			out.append(id)
	out.sort()
	return out


func to_dict() -> Dictionary:
	return {"items": items.duplicate()}


func from_dict(data: Dictionary) -> void:
	items = (data.get("items", {}) as Dictionary).duplicate()
