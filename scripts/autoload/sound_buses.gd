class_name SoundBuses
extends RefCounted
## Los buses de audio del juego: Music, Effects, Ambience y UI, todos hacia
## Master. Se crean al arrancar si no existen.

const NAMES: Array[String] = ["Music", "Effects", "Ambience", "UI"]


static func ensure() -> void:
	for bus_name in NAMES:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")
