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
@onready var waterfalls: Waterfalls = $Waterfalls
@onready var grass: GrassField = $Grass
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
@onready var climb_rocks: ClimbRocks = $ClimbRocks
@onready var lookouts: Lookouts = $Lookouts
@onready var interiors: Interiors = $Interiors
@onready var story: Story = $Story
@onready var cutscenes: CutscenePlayer = $Cutscenes
@onready var cinema: CinemaOverlay = %CinemaOverlay
@onready var pause_menu: PauseMenu = %PauseMenu
@onready var dialogue_camera: DialogueCamera = $DialogueCamera

## Las pruebas lo apagan antes de agregar la escena: sin cinematicas.
@export var cinematics_enabled: bool = true
## Las pruebas tambien apagan el guardado automatico.
@export var autosave_enabled: bool = true

signal autosaved

## Segundos jugados en esta partida.
var playtime: float = 0.0
var _last_autosave_ms: int = -10000000
@onready var journal: JournalScreen = %JournalScreen
@onready var quest_tracker: QuestTracker = %QuestTracker
@onready var toasts: ToastStack = %ToastStack

## Con quien esta hablando Lia (una persona o Kiko).
var talking_to: Node3D
var inventory: Inventory
var quests: QuestLog
## Musica, ambiente y efectos del mundo.
var world_audio: WorldAudio
var _quest_timer: float = 0.0

## Ecos de piedra necesarios para cada mejora de la linterna.
const ECHO_UPGRADES := {10: "capacity", 20: "radius", 30: "capacity"}
@onready var _version_label: Label = %VersionLabel


func _ready() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	_version_label.text = tr("Veralta  v%s  -  Fase 10") % version
	zone_tracker.zone_entered.connect(zone_banner.show_zone)
	ocean_guard.returned_to_shore.connect(_on_returned_to_shore)
	var spawn := IslandData.SPAWN
	player.teleport(IslandData.ground_point(spawn.x, spawn.z) + Vector3.UP * 0.1, 0.0)
	ocean_guard.last_safe_position = player.global_position
	grass.setup(player, terrain, props)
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
	status_hud.player = player
	day_night.night_started.connect(_on_night_started)
	day_night.day_started.connect(_on_day_started)
	player.lantern.ran_out.connect(func() -> void: zone_banner.show_message("La linterna se quedó sin aceite", "Recárgala en un farol"))
	props.set_lamps_lit(day_night.is_night())
	props.village.attach(day_night)
	villagers.setup(props, terrain, day_night, player, map_data)
	for npc in villagers.npcs.values():
		(npc as Npc).talk_requested.connect(_on_talk_requested)
	villagers.kiko.talk_requested.connect(_on_talk_requested)
	interactor.focus_changed.connect(_on_focus_changed)
	dialogue_box.started.connect(_on_dialogue_started)
	dialogue_box.finished.connect(_on_dialogue_finished)
	dialogue_box.line_shown.connect(dialogue_camera.focus_speaker)
	Game.state().flag_changed.connect(_on_flag_changed)
	_setup_progression()
	var loaded: Dictionary = Game.saves().take_pending()
	if not loaded.is_empty():
		restore(loaded)
	if Game.state().has_flag("kiko_awake"):
		villagers.kiko.wake()
	lookouts.setup(villagers.kiko)
	lookouts.lit.connect(_on_lookout_lit)
	for id in lookouts.puzzles:
		if lookouts.puzzle(id).is_solved:
			_clear_lookout_zone(id)
	_sync_tools()
	props.set_lighthouse_lit(Game.state().has_flag("faro_lit"), day_night.is_night())
	cutscenes.setup(player, dialogue_box, cinema)
	# Durante las cinematicas solo se ven el dialogo y las franjas.
	cutscenes.started.connect(func(_id: String) -> void: _set_hud_for_cutscene(true))
	cutscenes.finished.connect(func(_id: String) -> void: _set_hud_for_cutscene(false))
	interiors.day_night = day_night
	interiors.setup(player, cinema, villagers.kiko, villagers.anchors, props.landmark_nodes.lighthouse)
	interiors.entered.connect(func(id: String) -> void: zone_banner.show_message(Interiors.ROOMS[id].name))
	story.setup(self, cutscenes, interiors, cinematics_enabled)
	lookouts.lit.connect(story.lookout_lit)
	if loaded.has("cutscenes_seen"):
		cutscenes.seen = (loaded.cutscenes_seen as Dictionary).duplicate()
	zone_tracker.zone_entered.connect(func(_zone: Dictionary, _first: bool) -> void: autosave(45.0))
	zone_tracker.zone_entered.connect(_on_zone_discovered)
	lookouts.lit.connect(func(_id: String) -> void: autosave.call_deferred(0.0))
	apply_quality()
	Game.settings().changed.connect(apply_quality)
	pause_menu.setup(self)
	world_audio = WorldAudio.new()
	world_audio.name = "WorldAudio"
	add_child(world_audio)
	world_audio.setup(self)
	_update_night_rules()
	if cinematics_enabled:
		story.intro.call_deferred()
	else:
		Game.state().set_flag("intro_seen")


func _process(delta: float) -> void:
	if not get_tree().paused:
		playtime += delta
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
		var obj := quests.current_objective(id)
		# Varios lugares a la vez: los miradores que faltan encender.
		var flags: Array = obj.get("flags", [])
		var each: Array = obj.get("where_each", [])
		for k in each.size():
			if k < flags.size() and Game.state().has_flag(flags[k]):
				continue
			var q: Variant = where_point(each[k])
			if q != null:
				out.append(q)
		# Objetos de mision que quedan por recoger.
		if obj.get("show_pickups", false):
			for pid in collectibles.pickups:
				var pk: Pickup = collectibles.pickups[pid]
				if pk.item_id == obj.get("item", ""):
					out.append(Vector2(pk.global_position.x, pk.global_position.z))
		var p: Variant = where_point(obj.get("where", ""))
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
	if id in ["gloves", "glider"]:
		_sync_tools()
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


# --- guardado ---------------------------------------------------------------------------

## En que parte de la historia va la partida.
func chapter() -> String:
	var gs := Game.state()
	if gs.has_flag("game_complete"):
		return "Después del final"
	if gs.has_flag("act2_done"):
		return "Acto 3: El Corazón"
	if gs.has_flag("act1_done"):
		return "Acto 2: Los tres miradores"
	return "Acto 1: La llegada"


## Todo lo necesario para retomar la partida.
func capture() -> Dictionary:
	var pos := player.global_position
	var yaw := player.model.rotation.y
	if interiors.current != "":
		# Adentro se guarda la puerta de afuera: al cargar, Lia aparece ahi.
		pos = interiors.outside[interiors.current] + Vector3.UP * 0.1
		yaw = interiors.outside_facing[interiors.current]
	elif not player.is_on_floor() or player.is_swimming():
		pos = ocean_guard.last_safe_position
	var zone := IslandData.zone_by_id(zone_tracker.current_zone_id)
	return {
		"state": Game.state().to_dict(),
		"player": {"x": pos.x, "y": pos.y, "z": pos.z, "yaw": yaw},
		"lantern": {"oil": player.lantern.oil, "max_oil": player.lantern.max_oil, "radius": player.lantern.light_radius},
		"time_of_day": day_night.time_of_day,
		"playtime": playtime,
		"inventory": inventory.to_dict(),
		"quests": quests.to_dict(),
		"map": map_data.to_dict(),
		"zones_visited": zone_tracker.visited.keys(),
		"zone_id": zone_tracker.current_zone_id,
		"zone_name": zone.get("name", "Isla Veralta"),
		"map_ratio": map_data.explored_ratio(),
		"chapter": chapter(),
		"cutscenes_seen": cutscenes.seen.duplicate(),
	}


## Aplica una partida guardada (las banderas ya estan en GameState).
func restore(data: Dictionary) -> void:
	inventory.from_dict(data.get("inventory", {}))
	for id in inventory.items.keys():
		inventory.items[id] = int(inventory.items[id])
	var q: Dictionary = data.get("quests", {})
	quests.from_dict(q)
	for id in quests.progress:
		quests.progress[id].step = int(quests.progress[id].get("step", 0))
	map_data.from_dict(data.get("map", {}))
	zone_tracker.visited.clear()
	for z in data.get("zones_visited", []):
		zone_tracker.visited[str(z)] = true
	zone_tracker.current_zone_id = str(data.get("zone_id", ""))
	playtime = float(data.get("playtime", 0.0))
	day_night.set_time(float(data.get("time_of_day", 8.0)))
	var lamp: Dictionary = data.get("lantern", {})
	player.lantern.max_oil = float(lamp.get("max_oil", player.lantern.max_oil))
	player.lantern.light_radius = float(lamp.get("radius", player.lantern.light_radius))
	player.lantern.oil = clampf(float(lamp.get("oil", player.lantern.max_oil)), 0.0, player.lantern.max_oil)
	var p: Dictionary = data.get("player", {})
	if p.has("x"):
		var at := Vector3(float(p.x), float(p.y), float(p.z))
		player.teleport(at + Vector3.UP * 0.1, float(p.get("yaw", 0.0)))
		ocean_guard.last_safe_position = at
	quest_tracker.refresh()


## Guarda en una ranura.
func save_to(slot: int) -> bool:
	return Game.saves().write(slot, capture())


## Guardado automatico, como mucho una vez cada min_gap segundos.
func autosave(min_gap: float = 0.0) -> void:
	if not autosave_enabled or cutscenes.is_playing or interiors.busy:
		return
	var now := Time.get_ticks_msec()
	if now - _last_autosave_ms < int(min_gap * 1000.0):
		return
	_last_autosave_ms = now
	if save_to(Game.saves().AUTO_SLOT):
		toasts.push(tr("Partida guardada"), "", Color(0.75, 0.85, 0.95))
		autosaved.emit()


## Calidad grafica segun las opciones.
func apply_quality() -> void:
	var q: int = Game.settings().quality
	var env: Environment = $WorldEnvironment.environment
	$Sun.shadow_enabled = q >= 1
	$Moon.shadow_enabled = q >= 2
	# Sombras mas suaves con la calidad alta.
	$Sun.light_angular_distance = 0.6 if q >= 2 else 0.0
	get_viewport().msaa_3d = Viewport.MSAA_2X if q >= 2 else Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
	get_viewport().scaling_3d_scale = 1.0 if q >= 1 else 0.75
	env.volumetric_fog_detail_spread = 2.0 if q >= 1 else 3.0
	# Oclusion ambiental: las esquinas, los pies de los arboles y las casas.
	env.ssao_enabled = q >= 1
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.ssao_power = 1.4
	env.ssao_detail = 0.6
	env.ssil_enabled = q >= 2
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.6
	# Resplandor de faroles, linterna, ventanas y el sol en el agua.
	env.glow_enabled = q >= 1
	env.glow_intensity = 0.4
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	# Un poco mas de color y contraste, sin pasarse.
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	grass.set_quality(q)
	waterfalls.set_mist_enabled(q >= 1)


## Las herramientas de los miradores cambian lo que Lia puede hacer.
func _sync_tools() -> void:
	player.can_climb = inventory.has("gloves")
	player.can_glide = inventory.has("glider")


const TOOL_MESSAGES := {
	"gloves": ["Guantes de escalada", "Ya puedes subir las rocas con marcas ocres"],
	"glider": ["Velero plegable", "En el aire, presiona Espacio para planear"],
	"lens": ["Lente de Elías", "Muestra lo que la isla esconde"],
}


func _on_lookout_lit(id: String) -> void:
	_clear_lookout_zone(id)
	var tool: String = LookoutData.LOOKOUTS[id].tool
	if not inventory.has(tool):
		inventory.add(tool)
	var msg: Array = TOOL_MESSAGES[tool]
	zone_banner.show_message(tr("%s encendido") % tr(LookoutData.LOOKOUTS[id].name), tr("Obtuviste: %s. %s") % [tr(msg[0]), tr(msg[1])])
	quests.evaluate(player.global_position)


## La bruma de la zona se retira para siempre y la zona queda en el mapa.
func _clear_lookout_zone(id: String) -> void:
	var zone := IslandData.zone_by_id(LookoutData.LOOKOUTS[id].zone)
	var radius: float = zone.get("radius", 120.0)
	mist.clear_area(zone.center, radius)
	map_data.reveal(zone.center.x, zone.center.y, radius * 0.8)
	var c := LookoutData.center(id)
	map_data.reveal(c.x, c.y, 60.0)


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
	# Esc (Start) abre la pausa cuando no hay otra ventana abierta.
	if event.is_action_pressed("pause") and not Game.state().ui_busy and not cutscenes.is_playing and not interiors.busy:
		pause_menu.open()
		get_viewport().set_input_as_handled()
		return
	# El silbato de Beto llama a Kiko.
	if event.is_action_pressed("whistle") and inventory.has("whistle") and villagers.kiko.is_awake and not Game.state().ui_busy:
		villagers.kiko.catch_up()
		Game.sound().play_sfx("whistle", null, -2.0, 0.02)
		toasts.push(tr("Silbato"), tr("Kiko viene corriendo"), Color(0.5, 0.95, 0.95))
		return
	# Atajo de prueba: T adelanta una hora (solo en compilaciones de desarrollo).
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_T:
		day_night.set_time(day_night.time_of_day + 1.0)
		zone_banner.show_message(tr("Hora: %s") % day_night.clock_text(), tr("Atajo de prueba"))


## La primera vez que Lia llega a una zona, la camara se eleva y muestra el
## lugar mientras ella lo mira. Esc la salta.
func _on_zone_discovered(zone: Dictionary, first: bool) -> void:
	if first and zone.get("id", "") != "puerto_niebla" and world_audio:
		world_audio.discovered()
	if not first or not cinematics_enabled or zone.get("id", "") == "puerto_niebla":
		return
	if cutscenes.is_playing or dialogue_box.is_active or Game.state().ui_busy or interiors.busy:
		return
	if player.mode != Player.Mode.GROUND or not player.is_on_floor():
		return
	cutscenes.play("zone_" + String(zone.id), discovery_steps(zone))


## Pasos de la cinematica de descubrir una zona.
func discovery_steps(zone: Dictionary) -> Array:
	var c: Vector2 = zone.center
	var lia := player.global_position
	var target := Vector3(c.x, IslandData.height_at(c.x, c.y), c.y)
	var dir := target - lia
	dir.y = 0.0
	if dir.length() < 4.0:
		# Ya esta en el centro: mira hacia donde iba.
		var yaw := player.model.rotation.y
		dir = Vector3(-sin(yaw), 0.0, -cos(yaw))
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var look_far := lia + dir * 30.0 + Vector3.UP * 3.0
	var model: Node = player.model
	return [
		{"call": func() -> void: model.set("look_override", look_far)},
		{"move": [lia - dir * 4.5 + side * 1.6 + Vector3.UP * 2.2, lia + dir * 8.0 + Vector3.UP * 1.6, 1.4]},
		{"move": [lia - dir * 2.5 + side * 5.0 + Vector3.UP * 6.5, look_far, 2.6]},
		{"wait": 0.6},
		{"call": func() -> void: model.set("look_override", null)},
	]


func _on_focus_changed(target: Interactable) -> void:
	interact_prompt.visible = target != null
	if target:
		interact_prompt.text = "E   " + target.display_prompt()


func _on_talk_requested(who: Node3D) -> void:
	var id: String = who.id if who is Npc else "kiko"
	var speaker: String = (who as Npc).display_name if who is Npc else ""
	var convo := DialogueLibrary.pick(id, day_night.is_night(), day_night.time_of_day, speaker, day_night.days_passed)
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
	if cutscenes.is_playing:
		return
	player.input_enabled = false
	player.lantern.input_enabled = false
	interact_prompt.visible = false
	player.model.set("talking", true)
	# Conversando con alguien: plano de cine con franjas.
	if talking_to and cinematics_enabled:
		dialogue_camera.begin(player, talking_to)
		cinema.show_bars(true, 0.5, false)
		dialogue_box.position.y = -CinemaOverlay.BAR_HEIGHT


var _hud_visibility: Dictionary = {}


func _set_hud_for_cutscene(on: bool) -> void:
	for child in $HUD.get_children():
		if child == dialogue_box:
			continue
		var item := child as CanvasItem
		if on:
			_hud_visibility[item] = item.visible
			item.visible = false
		else:
			item.visible = _hud_visibility.get(item, true)
	if not on:
		interact_prompt.visible = interactor.focused != null
		quest_tracker.refresh()


func _on_dialogue_finished() -> void:
	if cutscenes.is_playing:
		return
	player.input_enabled = true
	player.lantern.input_enabled = true
	player.model.set("talking", false)
	if dialogue_camera.active:
		dialogue_camera.end()
		cinema.show_bars(false)
		dialogue_box.position.y = 0.0
	if talking_to is Npc:
		(talking_to as Npc).end_talk()
	talking_to = null


func _on_flag_changed(flag: String, _value: Variant) -> void:
	if flag == "kiko_awake" and Game.state().has_flag("kiko_awake"):
		villagers.kiko.wake()
	if flag == "faro_lit":
		props.set_lighthouse_lit(Game.state().has_flag("faro_lit"), day_night.is_night())


func _on_night_started() -> void:
	props.set_lamps_lit(true)
	props.set_lighthouse_lit(props.lighthouse_lit, true)
	zone_banner.show_message("Cae la noche", "La bruma cubre lo que no está en tu mapa")


func _on_day_started() -> void:
	props.set_lamps_lit(false)
	props.set_lighthouse_lit(props.lighthouse_lit, false)
	shadow_spawner.clear_all()
	zone_banner.show_message("Amanece", "La bruma se retira")


func _on_returned_to_shore() -> void:
	zone_banner.show_message("La corriente te devuelve a la orilla")
