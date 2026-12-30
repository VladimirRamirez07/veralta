extends Node3D
## Escena principal de la isla: une el terreno, los objetos, a Lia, las zonas
## y el aviso de la corriente.

@onready var player: Player = $Player
@onready var terrain: IslandTerrain = $Terrain
@onready var props: IslandProps = $Props
@onready var zone_tracker: ZoneTracker = $ZoneTracker
@onready var ocean_guard: OceanGuard = $OceanGuard
@onready var zone_banner: ZoneBanner = %ZoneBanner
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Veralta  v%s  -  Fase 2" % version
	zone_tracker.zone_entered.connect(zone_banner.show_zone)
	ocean_guard.returned_to_shore.connect(_on_returned_to_shore)
	var spawn := IslandData.SPAWN
	player.teleport(IslandData.ground_point(spawn.x, spawn.z) + Vector3.UP * 0.1, 0.0)
	ocean_guard.last_safe_position = player.global_position


func _on_returned_to_shore() -> void:
	zone_banner.show_message("La corriente te devuelve a la orilla")
