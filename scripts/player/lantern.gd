class_name Lantern
extends Node3D
## La linterna de Elias. Se enciende con F (Y en el mando), gasta aceite
## mientras esta encendida y se apaga sola al vaciarse. Cerca de un farol se
## recarga. Su luz aparta la bruma y disuelve las Sombras en light_radius.

signal toggled(on: bool)
signal oil_changed(oil: float)
signal ran_out

const BASE_MAX_OIL: float = 100.0
## Aceite por segundo encendida: el tanque lleno dura unos 2.5 minutos.
const BURN_RATE: float = 0.66
## Aceite por segundo junto a un farol.
const REFILL_RATE: float = 25.0
const REFILL_DISTANCE: float = 4.0
## Radio en metros donde la luz aparta la bruma y disuelve Sombras.
const BASE_LIGHT_RADIUS: float = 11.0

## Capacidad y alcance actuales (los Ecos de piedra y las misiones los suben).
var max_oil: float = BASE_MAX_OIL
var light_radius: float = BASE_LIGHT_RADIUS
var oil: float = BASE_MAX_OIL
var is_on: bool = false
## Puntos de recarga (faroles) en coordenadas del mundo.
var refill_points: PackedVector3Array = []
var input_enabled: bool = true

@onready var _light: OmniLight3D = $Light
@onready var _glass: MeshInstance3D = $Glass


func _ready() -> void:
	_apply_visual()


func _unhandled_input(event: InputEvent) -> void:
	if input_enabled and event.is_action_pressed("lantern"):
		toggle()


func toggle() -> void:
	set_on(not is_on)


func set_on(value: bool) -> void:
	if value and oil <= 0.0:
		value = false
	if value == is_on:
		return
	is_on = value
	_apply_visual()
	toggled.emit(is_on)


## Sube la capacidad del tanque y lo llena.
func upgrade_capacity(extra: float) -> void:
	max_oil += extra
	oil = max_oil
	oil_changed.emit(oil)


func upgrade_radius(extra: float) -> void:
	light_radius += extra
	_light.omni_range = light_radius + 4.0


## Llena el tanque (al dormir en la posada).
func refill_full() -> void:
	oil = max_oil
	oil_changed.emit(oil)


func near_refill() -> bool:
	for p in refill_points:
		if global_position.distance_to(p) < REFILL_DISTANCE:
			return true
	return false


func _process(delta: float) -> void:
	var before := oil
	if near_refill():
		oil = minf(oil + REFILL_RATE * delta, max_oil)
	elif is_on:
		oil = maxf(oil - BURN_RATE * delta, 0.0)
		if oil <= 0.0:
			set_on(false)
			ran_out.emit()
	if oil != before:
		oil_changed.emit(oil)
	if is_on:
		# Parpadeo suave de la llama.
		_light.light_energy = 1.7 + sin(Time.get_ticks_msec() * 0.011) * 0.08 + sin(Time.get_ticks_msec() * 0.027) * 0.05


func _apply_visual() -> void:
	if _light == null:
		return
	_light.visible = is_on
	var mat := _glass.get_active_material(0) as StandardMaterial3D
	if mat:
		mat.emission_energy_multiplier = 2.4 if is_on else 0.0
