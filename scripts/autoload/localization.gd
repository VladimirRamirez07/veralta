class_name Localization
extends Node
## Traducciones. El juego se escribe en espanol y ese texto es la clave: el
## ingles sale de translations/en.json ({"texto en espanol": "english"}).
## Con el idioma en espanol, tr() devuelve la clave tal cual.

const EN_PATH := "res://translations/en.json"

static var _loaded: bool = false


func _ready() -> void:
	load_translations()


static func load_translations() -> void:
	if _loaded:
		return
	_loaded = true
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(EN_PATH))
	if not data is Dictionary:
		push_error("No se pudo leer " + EN_PATH)
		return
	# El espanol es el texto base: una traduccion vacia hace que "es" no
	# caiga al idioma de respaldo.
	var es := Translation.new()
	es.locale = "es"
	TranslationServer.add_translation(es)
	var english := Translation.new()
	english.locale = "en"
	for key in data:
		english.add_message(key, data[key])
	TranslationServer.add_translation(english)


## Traduce un texto desde cualquier lugar (tambien codigo estatico).
static func t(text: String) -> String:
	return TranslationServer.translate(text)


static func is_english() -> bool:
	return TranslationServer.get_locale().begins_with("en")
