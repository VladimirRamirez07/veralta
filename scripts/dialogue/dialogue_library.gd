class_name DialogueLibrary
extends RefCounted
## Lee los dialogos de data/dialogues_<idioma>.json y elige la conversacion
## que toca segun las banderas de la partida y si es de noche. Las
## conversaciones de cada personaje se revisan en orden: gana la primera cuyas
## condiciones se cumplen, asi la ultima suele ser la de siempre ("default").
##
## Condiciones posibles en "if": flag, not_flag, night (true o false).

const PATH := "res://data/dialogues_%s.json"

static var _cache: Dictionary = {}


static func data(language: String = "es") -> Dictionary:
	if not _cache.has(language):
		var text := FileAccess.get_file_as_string(PATH % language)
		var parsed: Variant = JSON.parse_string(text)
		_cache[language] = parsed if parsed is Dictionary else {}
	return _cache[language]


static func has_character(id: String) -> bool:
	return data().has(id)


## Conversacion que corresponde ahora a un personaje, o vacio si no tiene.
static func pick(id: String, is_night: bool) -> Dictionary:
	for convo in data().get(id, []):
		if _matches(convo.get("if", {}), is_night):
			return convo
	return {}


static func _matches(cond: Dictionary, is_night: bool) -> bool:
	if cond.has("flag") and not Game.state().has_flag(cond.flag):
		return false
	if cond.has("not_flag") and Game.state().has_flag(cond.not_flag):
		return false
	if cond.has("night") and bool(cond.night) != is_night:
		return false
	return true
