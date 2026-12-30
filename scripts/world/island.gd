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
@onready var villagers: Villagers = $Villagers
@onready var interactor: Interactor = $Player/Interactor
@onready var dialogue_box: DialogueBox = %DialogueBox
@onready var interact_prompt: Label = %InteractPrompt

@onready var collectibles: Collectibles = $Collectibles
@onready var journal: JournalScreen = %JournalScreen
@onready var quest_tracker: QuestTracker = %QuestTracker
@onready var toasts: ToastStack = %ToastStack

## Con quien esta hablando Lia (una persona o Kiko).
var talking_to: Node3D
var inventory: Inventory
var quests: QuestLog
var _quest_timer: float = 0.0

## Ecos de piedra necesarios para cada mejora de la linterna.
const ECHO_UPGRADES := {10: "capacity", 20: "radius", 30: "capacity"}
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = "Veralta  v%s  -  Fase 6" % version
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
	villagers.setup(props, terrain, day_night, player, map_data)
	for npc in villagers.npcs.values():
		(npc as Npc).talk_requested.connect(_on_talk_requested)
	villagers.kiko.talk_requested.connect(_on_talk_requested)
	interactor.focus_changed.connect(_on_focus_changed)
	dialogue_box.started.connect(_on_dialogue_started)
	dialogue_box.finished.connect(_on_dialogue_finished)
	Game.state().flag_changed.connect(_on_flag_changed)
	_setup_progression()
	_update_night_rules()


func _process(delta: float) -> void:
	_update_night_rules()
	# Los objetivos de "llegar a un lugar" se revisan con la posicion de Lia.
	_quest_timer -= delta
	if _quest_timer <= 0.0:
		_quest_timer = 0.5
		quests.evaluate(player.global_position)


func _setup_progression() -> void:
	inventory = Inventory.new()
	quests = QuestLog.new()
	quests.quest_started.connect(func(id: String) -> void: toasts.push("Misión nueva", QuestLog.definitions()[id].title))
	quests.objective_completed.connect(func(_id: String, obj: Dictionary) -> void: toasts.push("Objetivo cumplido", obj.text, Color(0.6, 0.9, 0.6)))
	quests.quest_completed.connect(func(id: String) -> void: zone_banner.show_message("Misión completada", QuestLog.definitions()[id].title))
	inventory.item_added.connect(_on_item_added)
	inventory.item_added.connect(func(_i: String, _c: int, _t: int) -> void: quest_tracker.refresh())
	inventory.item_removed.connect(func(_i: String, _c: int, _t: int) -> void: quest_tracker.refresh())
	quests.setup(inventory, Game.state(), _apply_reward)
	quest_tracker.setup(quests)
	journal.setup(quests, inventory, map_data)
	journal.opened.connect(func() -> void: Game.state().ui_busy = true)
	journal.closed.connect(func() -> void: Game.state().ui_busy = false)
	map_screen.opened.connect(func() -> void: Game.state().ui_busy = true)
	map_screen.closed.connect(func() -> void: Game.state().ui_busy = false)
	map_screen.quest_targets = quest_targets
	collectibles.collected.connect(_on_collected)


## Puntos del mapa de los objetivos activos que tienen lugar.
func quest_targets() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for id in quests.active_ids():
		var where: String = quests.current_objective(id).get("where", "")
		var p: Variant = where_point(where)
		if p != null:
			out.append(p)
	return out


## Traduce el "where" de un objetivo a un punto (x, z) del mundo.
func where_point(where: String) -> Variant:
	if where == "":
		return null
	if IslandData.LANDMARKS.has(where):
		return IslandData.LANDMARKS[where]
	if villagers.anchors.has(where):
		var a: Vector3 = villagers.anchors[where]
		return Vector2(a.x, a.z)
	var zone := IslandData.zone_by_id(where)
	if not zone.is_empty():
		return zone.center
	if collectibles.pickups.has(where):
		var p: Vector3 = collectibles.spot_of(where)
		return Vector2(p.x, p.z)
	return null


func _on_collected(p: Pickup) -> void:
	inventory.add(p.item_id)
	if p.kind == "vista":
		# El boceto tambien dibuja en el mapa todo lo que se ve desde ahi.
		map_data.reveal(p.global_position.x, p.global_position.z, 110.0)


func _on_item_added(id: String, count: int, total: int) -> void:
	var def := Inventory.definition(id)
	var label: String = def.name
	if def.has("total"):
		label += "  %d/%d" % [total, int(def.total)]
	elif count > 1:
		label += "  x%d" % count
	toasts.push("Obtuviste", label, Color(def.get("color", "#ffcc66")))
	if id == "echo" and ECHO_UPGRADES.has(total):
		if ECHO_UPGRADES[total] == "capacity":
			player.lantern.upgrade_capacity(25.0)
			zone_banner.show_message("La linterna mejoró", "Ahora guarda más aceite")
		else:
			player.lantern.upgrade_radius(3.0)
			zone_banner.show_message("La linterna mejoró", "Su luz llega más lejos")


func _apply_reward(_id: String, reward: Dictionary) -> void:
	if reward.has("oil_capacity"):
		player.lantern.upgrade_capacity(float(reward.oil_capacity))
	if reward.get("reveal_coast", false):
		for k in 180:
			var a := TAU * k / 180.0
			var r := IslandData.coast_radius(a) - 15.0
			map_data.reveal(cos(a) * r, sin(a) * r, 45.0)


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
	# El silbato de Beto llama a Kiko.
	if event.is_action_pressed("whistle") and inventory.has("whistle") and villagers.kiko.is_awake and not Game.state().ui_busy:
		villagers.kiko.catch_up()
		toasts.push("Silbato", "Kiko viene corriendo", Color(0.5, 0.95, 0.95))
		return
	# Atajo de prueba: T adelanta una hora (solo en compilaciones de desarrollo).
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_T:
		day_night.set_time(day_night.time_of_day + 1.0)
		zone_banner.show_message("Hora: " + day_night.clock_text(), "Atajo de prueba")


func _on_focus_changed(target: Interactable) -> void:
	interact_prompt.visible = target != null
	if target:
		interact_prompt.text = "E   " + target.prompt


func _on_talk_requested(who: Node3D) -> void:
	var id: String = who.id if who is Npc else "kiko"
	var convo := DialogueLibrary.pick(id, day_night.is_night())
	if convo.is_empty():
		return
	talking_to = who
	if who is Npc:
		(who as Npc).start_talk(player)
	# Lia mira a quien le habla.
	var to := who.global_position - player.global_position
	player.model.rotation.y = atan2(-to.x, -to.z)
	dialogue_box.start(convo)


func _on_dialogue_started() -> void:
	player.input_enabled = false
	player.lantern.input_enabled = false
	interact_prompt.visible = false


func _on_dialogue_finished() -> void:
	player.input_enabled = true
	player.lantern.input_enabled = true
	if talking_to is Npc:
		(talking_to as Npc).end_talk()
	talking_to = null


func _on_flag_changed(flag: String, _value: Variant) -> void:
	if flag == "kiko_awake" and Game.state().has_flag("kiko_awake"):
		villagers.kiko.wake()


func _on_night_started() -> void:
	props.set_lamps_lit(true)
	zone_banner.show_message("Cae la noche", "La bruma cubre lo que no está en tu mapa")


func _on_day_started() -> void:
	props.set_lamps_lit(false)
	shadow_spawner.clear_all()
	zone_banner.show_message("Amanece", "La bruma se retira")


func _on_returned_to_shore() -> void:
	zone_banner.show_message("La corriente te devuelve a la orilla")
