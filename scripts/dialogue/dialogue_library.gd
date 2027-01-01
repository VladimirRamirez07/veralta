class_name DialogueLibrary
extends RefCounted
## Lee los dialogos y elige la conversacion que toca.
##
## 1. data/dialogues_<idioma>.json: conversaciones de historia y misiones.
##    Se revisan en orden y gana la primera cuyas condiciones se cumplen.
## 2. data/npc_talk_<idioma>.json: la charla de todos los dias de cada
##    habitante. Cuando ninguna conversacion de historia aplica (o solo queda
##    la "default"), se arma una charla con saludo segun la hora y si ya
##    hablaron hoy, y un menu: novedades del pueblo (segun como va la
##    historia), algo de su vida (una parte nueva cada vez) o despedirse.
##    Tambien trae frases cortas para las burbujas: saludos al pasar y lo que
##    se dicen entre vecinos.
##
## Condiciones posibles en "if": flag, not_flag, night (true o false),
## hour_min y hour_max (hora del dia).

const PATH := "res://data/dialogues_%s.json"
const TALK_PATH := "res://data/npc_talk_%s.json"

static var _cache: Dictionary = {}
static var _talk_cache: Dictionary = {}
## Dia del juego en que se hablo con cada personaje por ultima vez.
static var _last_day: Dictionary = {}
## Ultima novedad contada por cada personaje, para no repetirla seguido.
static var _last_news: Dictionary = {}
static var _rng := RandomNumberGenerator.new()


static func data(language: String = "es") -> Dictionary:
	if not _cache.has(language):
		var text := FileAccess.get_file_as_string(PATH % language)
		var parsed: Variant = JSON.parse_string(text)
		_cache[language] = parsed if parsed is Dictionary else {}
	return _cache[language]


static func talk_data(language: String = "es") -> Dictionary:
	if not _talk_cache.has(language):
		var text := FileAccess.get_file_as_string(TALK_PATH % language)
		var parsed: Variant = JSON.parse_string(text)
		_talk_cache[language] = parsed if parsed is Dictionary else {}
	return _talk_cache[language]


static func has_character(id: String) -> bool:
	return data().has(id) or talk_data().has(id)


static func has_talk(id: String) -> bool:
	return talk_data().has(id) and id != "hub" and id != "town"


## Conversacion que corresponde ahora a un personaje, o vacio si no tiene.
## speaker es el nombre que se muestra; day cuenta si ya hablaron hoy.
static func pick(id: String, is_night: bool, hour: float = -1.0, speaker: String = "", day: int = -1) -> Dictionary:
	for convo in data().get(id, []):
		if convo.get("id", "") == "default" and has_talk(id):
			continue
		if _matches(convo.get("if", {}), is_night, hour):
			return convo
	if has_talk(id) and hour >= 0.0:
		return hub(id, is_night, hour, speaker, day)
	for convo in data().get(id, []):
		if _matches(convo.get("if", {}), is_night, hour):
			return convo
	return {}


## Charla de todos los dias: saludo y menu de temas.
static func hub(id: String, is_night: bool, hour: float, speaker: String, day: int) -> Dictionary:
	var talk: Dictionary = talk_data()
	var me: Dictionary = talk.get(id, {})
	var menu: Dictionary = talk.get("hub", {})
	var name := _speaker_of(id, speaker)
	var again: bool = day >= 0 and int(_last_day.get(id, -99)) == day
	if day >= 0:
		_last_day[id] = day
	var greeting: String
	if again and not (me.get("again", []) as Array).is_empty():
		greeting = _any(me.again)
	else:
		greeting = _any(me.get("greet", {}).get(time_slot(hour), []))
	var convo := {"id": "hub", "lines": [[name, greeting]], "choices": []}
	var news := pick_news(id, is_night, hour)
	if news != "":
		convo.choices.append({"text": menu.get("news", "¿Qué hay de nuevo?"), "again": true, "lines": [[name, news]]})
	var about: Array = me.get("about", [])
	if not about.is_empty():
		var n := about_index(id, about.size())
		var lines: Array = []
		for text in about[n]:
			lines.append([name, text])
		convo.choices.append({"text": menu.get("about", "Cuénteme de usted."), "again": true, "set_flag": "about:%s:%d" % [id, n], "lines": lines})
	convo.choices.append({"text": menu.get("bye", "Nada, solo pasaba a saludar."), "lines": [[name, _any(me.get("bye", ["..."]))]]})
	return convo


## Nombre con el que habla el personaje en sus dialogos de historia (asi el
## color y el retrato coinciden), o el que se paso.
static func _speaker_of(id: String, fallback: String) -> String:
	for convo in data().get(id, []):
		if convo.get("id", "") == "default" and not (convo.lines as Array).is_empty():
			return str(convo.lines[0][0])
	return fallback if fallback != "" else id


## Manana, tarde, atardecer o noche.
static func time_slot(hour: float) -> String:
	if hour >= 5.0 and hour < 12.0:
		return "morning"
	if hour >= 12.0 and hour < 18.0:
		return "afternoon"
	if hour >= 18.0 and hour < 21.0:
		return "evening"
	return "night"


## Siguiente parte de la vida del personaje que aun no conto (al terminar,
## vuelve a empezar).
static func about_index(id: String, count: int) -> int:
	for n in count:
		if not Game.state().has_flag("about:%s:%d" % [id, n]):
			return n
	return _rng.randi() % count


## Una novedad: primero las propias del personaje, si no las del pueblo; solo
## las que aplican a como va la historia y sin repetir la ultima.
static func pick_news(id: String, is_night: bool, hour: float) -> String:
	var talk: Dictionary = talk_data()
	var own: Array = []
	for entry in talk.get(id, {}).get("news", []):
		if _matches(entry.get("if", {}), is_night, hour):
			own.append(entry.text)
	var town: Array = []
	for entry in talk.get("town", {}).get("news", []):
		if _matches(entry.get("if", {}), is_night, hour):
			town.append(entry.text)
	# Las propias salen mas seguido.
	var pool: Array = own + own + town
	if pool.size() > 1:
		pool = pool.filter(func(t: String) -> bool: return t != _last_news.get(id, ""))
	if pool.is_empty():
		return ""
	var chosen: String = _any(pool)
	_last_news[id] = chosen
	return chosen


## Frase corta para saludar a Lia al pasar.
static func bark(id: String) -> String:
	return _any(talk_data().get(id, {}).get("barks", []))


## Frase para conversar con otro vecino.
static func chatter(id: String) -> String:
	var own: Array = talk_data().get(id, {}).get("chatter", [])
	var town: Array = talk_data().get("town", {}).get("chatter", [])
	return _any(own + town)


static func _any(list: Array) -> String:
	if list.is_empty():
		return ""
	return str(list[_rng.randi() % list.size()])


static func _matches(cond: Dictionary, is_night: bool, hour: float = -1.0) -> bool:
	if cond.has("flag") and not Game.state().has_flag(cond.flag):
		return false
	if cond.has("not_flag") and Game.state().has_flag(cond.not_flag):
		return false
	if cond.has("night") and bool(cond.night) != is_night:
		return false
	if hour >= 0.0 and cond.has("hour_min") and hour < float(cond.hour_min):
		return false
	if hour >= 0.0 and cond.has("hour_max") and hour >= float(cond.hour_max):
		return false
	return true
