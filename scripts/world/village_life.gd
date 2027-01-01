class_name VillageLife
extends Node
## La vida del pueblo segun la hora: cada casa enciende las ventanas cuando
## su gente vuelve al atardecer y las apaga al irse a dormir (algunas vuelven
## a encenderse al amanecer), prende la chimenea mientras hay fuego adentro,
## y los faroles de las puertas se encienden de noche.
##
## Cada casa tiene su propio horario (fijo, segun su numero), asi las luces
## no se prenden todas a la vez.

## Rapidez del fundido de las ventanas (por segundo real).
const FADE_SPEED: float = 1.6

var day_night: DayNight
## Registros de cada casa: windows, lantern, light, smoke, inn, y su horario.
var houses: Array[Dictionary] = []
## Faroles sueltos (muelle, ferry, faro) que se encienden de noche.
var night_lights: Array[OmniLight3D] = []
var _lanterns_on: bool = false


## Agrega un farol que se enciende de noche.
func add_night_light(light: OmniLight3D) -> void:
	night_lights.append(light)
	light.visible = _lanterns_on


## Ventanas con un horario propio (ferry, faro): on y off en horas.
func add_windows(windows: GeometryInstance3D, on: float, off: float, smoke: GPUParticles3D = null) -> void:
	var record := {"windows": windows, "on": on, "off": off, "early": [], "fire": [], "lit": 0.0}
	if smoke:
		record.smoke = smoke
	houses.append(record)


## Agrega una casa. index fija su horario.
func add_house(record: Dictionary, index: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4099 * (index + 1)
	record.lit = 0.0
	if record.get("inn", false):
		record.on = 17.2
		record.off = 24.6
		record.early = [5.6, 9.0]
		record.fire = [6.0, 24.0]
	else:
		record.on = 17.6 + r.randf() * 1.5
		record.off = 21.8 + r.randf() * 2.4
		record.early = [5.0 + r.randf() * 0.6, 6.5 + r.randf() * 0.8] if r.randf() < 0.55 else []
		record.fire = []
	houses.append(record)


func attach(clock: DayNight) -> void:
	day_night = clock
	refresh(true)


## Cuantas casas tienen las ventanas encendidas ahora.
func lit_count() -> int:
	var n := 0
	for h in houses:
		if h.lit > 0.5:
			n += 1
	return n


## true si a esta hora la casa tiene la luz prendida.
static func is_lit_at(record: Dictionary, hour: float) -> bool:
	var on: float = record.on
	var off: float = record.off
	var lit := false
	if off > 24.0:
		lit = hour >= on or hour < off - 24.0
	else:
		lit = hour >= on and hour < off
	var early: Array = record.early
	if not early.is_empty() and hour >= early[0] and hour < early[1]:
		lit = true
	return lit


## Aplica la hora actual; instant salta el fundido.
func refresh(instant: bool = false) -> void:
	if day_night == null:
		return
	var hour := day_night.time_of_day
	var night := day_night.is_night()
	for h in houses:
		var target := 1.0 if is_lit_at(h, hour) else 0.0
		if instant:
			h.lit = target
		_apply(h, hour)
	if night != _lanterns_on or instant:
		_lanterns_on = night
		var mat := WorldMaterials.lantern_glass()
		mat.emission_energy_multiplier = 3.2 if night else 0.2
		for h in houses:
			if h.has("light"):
				(h.light as OmniLight3D).visible = night
		for light in night_lights:
			light.visible = night


func _process(delta: float) -> void:
	if day_night == null:
		return
	var hour := day_night.time_of_day
	for h in houses:
		var target := 1.0 if is_lit_at(h, hour) else 0.0
		h.lit = move_toward(h.lit, target, FADE_SPEED * delta)
		_apply(h, hour)
	var night := day_night.is_night()
	if night != _lanterns_on:
		refresh()


func _apply(h: Dictionary, hour: float) -> void:
	(h.windows as GeometryInstance3D).set_instance_shader_parameter("lit", h.lit)
	if not h.has("smoke"):
		return
	var fire: Array = h.fire
	var burning: bool = h.lit > 0.5 or (not fire.is_empty() and hour >= fire[0] and hour < fire[1])
	var smoke := h.smoke as GPUParticles3D
	if smoke.emitting != burning:
		smoke.emitting = burning
