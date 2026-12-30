extends Node
## Estado global de la partida: banderas de historia (a quien conocio Lia, si
## Kiko ya desperto, decisiones en dialogos) y si una ventana de interfaz tiene
## el control. El guardado de la Fase 9 lee y escribe estas banderas.

signal flag_changed(flag: String, value: Variant)

var flags: Dictionary = {}
## Verdadero mientras un dialogo u otra ventana tiene el control.
var ui_busy: bool = false


func set_flag(flag: String, value: Variant = true) -> void:
	if flags.get(flag) == value:
		return
	flags[flag] = value
	flag_changed.emit(flag, value)


func has_flag(flag: String) -> bool:
	return bool(flags.get(flag, false))


func get_flag(flag: String, default: Variant = null) -> Variant:
	return flags.get(flag, default)


func clear_flag(flag: String) -> void:
	if flags.erase(flag):
		flag_changed.emit(flag, null)


func reset() -> void:
	flags.clear()
	ui_busy = false


func to_dict() -> Dictionary:
	return {"flags": flags.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	flags = (data.get("flags", {}) as Dictionary).duplicate(true)
