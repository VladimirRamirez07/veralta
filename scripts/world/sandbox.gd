extends Node3D
## Escena de prueba de la Fase 0: confirma que el proyecto 3D arranca,
## que la luz y el cielo se ven bien y muestra la version en pantalla.
## Se reemplaza por la isla en la Fase 2.

@export var orbit_speed: float = 0.12
@export var orbit_radius: float = 14.0
@export var orbit_height: float = 6.0

@onready var _pivot: Node3D = $CameraPivot
@onready var _camera: Camera3D = $CameraPivot/Camera3D
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Veralta  v%s  -  Fase 0" % version
	_camera.position = Vector3(0.0, orbit_height, orbit_radius)
	_camera.look_at(Vector3(0.0, 1.0, 0.0))


func _process(delta: float) -> void:
	_pivot.rotate_y(orbit_speed * delta)
