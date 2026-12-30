class_name Interactable
extends Node3D
## Algo con lo que Lia puede interactuar con E (X en el mando): una persona,
## Kiko, un objeto. El Interactor de Lia elige el mas cercano que tenga delante.

signal interacted(by: Player)

## Texto de la accion, por ejemplo "Hablar con Marisol".
@export var prompt: String = "Interactuar"
## Distancia maxima en metros, medida en el plano.
@export var radius: float = 2.6
@export var enabled: bool = true


func _ready() -> void:
	add_to_group("interactables")


func interact(by: Player) -> void:
	if enabled:
		interacted.emit(by)
