extends Node3D
## Escena principal de la isla: une el terreno, los objetos, a Lia, las zonas,
## el mapa que se dibuja al explorar, el dia y la noche, la bruma con sus
## Sombras, la linterna y el aviso de la corriente.

## Radio de dibujo de noche con la linterna encendida, en metros.
const NIGHT_LANTERN_REVEAL: float = 18.0

var map_data: MapData

@onready var player: Player = $Player
@onready var terrain: IslandTerrain = $Terrain
@onready var props: IslandProps = $Props
@onready var zone_tracker: ZoneTracker = $ZoneTracker
@onready var ocean_guard: OceanGuard = $OceanGuard
@onready var zone_banner: ZoneBanner = %ZoneBanner
@onready var map_explorer: MapExplorer = $MapExplorer
@onready var map_screen: MapScreen = %MapScreen
@onready var day_night: DayNight = $DayNight
@onready var mist: Mist = $Mist
@onready var shadow_spawner: ShadowSpawner = $ShadowSpawner
@onready var status_hud: StatusHud = %StatusHud
@onready var _environment: Environment = $WorldEnvironment.environment
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Veralta  v%s  -  Fase 4" % version
	zone_tracker.zone_entered.connect(zone_banner.show_zone)
	ocean_guard.returned_to_shore.connect(_on_returned_to_shore)
	var spawn := IslandData.SPAWN
	player.teleport(IslandData.ground_point(spawn.x, spawn.z) + Vector3.UP * 0.1, 0.0)
	ocean_guard.last_safe_position = player.global_position
	map_data = MapData.new()
	map_explorer.map_data = map_data
	map_explorer.explore_now()
	map_screen.setup(map_data, terrain, props, player, zone_tracker)
	player.lantern.refill_points = props.lamp_positions
	mist.setup(day_night, map_data, player.lantern, terrain, props.lamp_positions)
	shadow_spawner.setup(player, mist)
	status_hud.day_night = day_night
	status_hud.lantern = player.lantern
	status_hud.spawner = shadow_spawner
	day_night.night_started.connect(_on_night_started)
	day_night.day_started.connect(_on_day_started)
	player.lantern.ran_out.connect(func() -> void: zone_banner.show_message("La linterna se quedó sin aceite", "Recárgala en un farol"))
	props.set_lamps_lit(day_night.is_night())
	_update_night_rules()


func _process(_delta: float) -> void:
	_update_night_rules()


## De dia Lia dibuja el mapa normal; de noche solo con la linterna encendida y
## en un radio menor. La niebla volumetrica solo se calcula de noche.
func _update_night_rules() -> void:
	var night := day_night.night_factor()
	if night < 0.5:
		map_explorer.radius = MapData.REVEAL_RADIUS
	elif player.lantern.is_on:
		map_explorer.radius = NIGHT_LANTERN_REVEAL
	else:
		map_explorer.radius = 0.0
	_environment.volumetric_fog_enabled = night > 0.01


func _unhandled_input(event: InputEvent) -> void:
	# Atajo de prueba: T adelanta una hora (solo en compilaciones de desarrollo).
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_T:
		day_night.set_time(day_night.time_of_day + 1.0)
		zone_banner.show_message("Hora: " + day_night.clock_text(), "Atajo de prueba")


func _on_night_started() -> void:
	props.set_lamps_lit(true)
	zone_banner.show_message("Cae la noche", "La bruma cubre lo que no está en tu mapa")


func _on_day_started() -> void:
	props.set_lamps_lit(false)
	shadow_spawner.clear_all()
	zone_banner.show_message("Amanece", "La bruma se retira")


func _on_returned_to_shore() -> void:
	zone_banner.show_message("La corriente te devuelve a la orilla")
