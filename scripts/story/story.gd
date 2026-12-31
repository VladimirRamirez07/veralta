class_name Story
extends Node3D
## La historia de punta a punta: la cinematica de llegada, la libreta de
## Elias, la cama de la posada, las cinematicas de Kiko y los miradores, el
## camino al Pico (cerrado por una bruma densa hasta encender los tres
## miradores), el encuentro con Elias en el Corazon y el final.
##
## Con cinematics_enabled en falso (las pruebas), las cinematicas no se ven,
## pero lo que cambian en el juego pasa igual.

signal ending_finished

## Parte del mapa que hay que tener dibujada para guiar al Corazon.
const MAP_NEEDED: float = 0.4
## Radio del muro de bruma densa alrededor del Corazon.
const BARRIER_RADIUS: float = 70.0
const BARRIER_HEIGHT: float = 40.0
## Distancia al Corazon a la que empieza el encuentro con Elias.
const HEART_TRIGGER: float = 22.0

var world: Node3D
var player: Player
var cutscenes: CutscenePlayer
var interiors: Interiors
var cinematics_enabled: bool = true
var elias: Npc
var barrier: Node3D
var heart_interactable: Interactable
var first_ship: Node3D
var inscriptions: Array[Interactable] = []

var _barrier_bodies: Array[CollisionShape3D] = []


func setup(island: Node3D, cutscene_player: CutscenePlayer, rooms: Interiors, enabled: bool) -> void:
	world = island
	player = island.player
	cutscenes = cutscene_player
	interiors = rooms
	cinematics_enabled = enabled
	interiors.notebook_read.connect(_on_notebook)
	interiors.sleep_requested.connect(sleep)
	_build_barrier()
	_build_heart_core()
	_build_elias()
	_build_inscriptions()
	_build_ship()
	Game.state().flag_changed.connect(_on_flag)
	_apply_state()


func gs() -> Node:
	return Game.state()


## Reproduce una cinematica, o solo sus efectos si estan desactivadas.
func play(id: String, steps: Array) -> void:
	if cinematics_enabled:
		await cutscenes.play(id, steps)
	else:
		for step in steps:
			if step.has("call"):
				(step.call as Callable).call()


func _process(_delta: float) -> void:
	if cutscenes.is_playing or interiors.current != "":
		return
	if gs().has_flag("act2_done") and not gs().has_flag("elias_found"):
		var heart: Vector2 = IslandData.LANDMARKS.heart
		var p := player.global_position
		if Vector2(p.x, p.z).distance_to(heart) < HEART_TRIGGER:
			meet_elias()
	if gs().has_flag("game_complete") and not gs().has_flag("map_complete") and world.map_data.explored_ratio() > 0.98:
		gs().set_flag("map_complete")


func _on_flag(flag: String, _value: Variant) -> void:
	if not gs().has_flag(flag):
		return
	match flag:
		"act2_done":
			_open_barrier()
		"kiko_awake":
			if cinematics_enabled and not cutscenes.seen.has("kiko"):
				play("kiko", _kiko_steps())
	_apply_state()


func _apply_state() -> void:
	if gs().has_flag("act2_done"):
		_open_barrier(true)
	var found: bool = gs().has_flag("elias_found")
	elias.visible = found
	elias.process_mode = Node.PROCESS_MODE_INHERIT if found else Node.PROCESS_MODE_DISABLED
	if gs().has_flag("game_complete"):
		world.mist.cleared_forever = true
		elias.schedule = ELIAS_HOME
		elias.refresh_schedule(true)
		first_ship.visible = true
	heart_interactable.enabled = found and not gs().has_flag("game_complete")


# --- acto 1 ----------------------------------------------------------------------------

## La cinematica de llegada, la primera vez que se abre el juego.
func intro() -> void:
	if gs().has_flag("intro_seen"):
		return
	gs().set_flag("intro_seen")
	var dock: Vector3 = world.villagers.anchors.dock_start
	var plaza: Vector3 = world.villagers.anchors.plaza
	var p := player.global_position
	await play("llegada", [
		{"fade": [1.0, 0.0]},
		{"cut": [Vector3(70.0, 40.0, 560.0), plaza + Vector3(0, 8, 0)]},
		{"fade": [0.0, 1.2]},
		{"title": ["Isla Veralta", "Un año después de la bruma"]},
		{"move": [Vector3(30.0, 18.0, 500.0), dock + Vector3(0, 4, 0), 5.0]},
		{"untitle": true},
		{"move": [p + Vector3(3.0, 2.5, 5.0), p + Vector3(0, 1.5, 0), 3.0]},
		{"lines": [
			["Lía", "Isla Veralta. El último ferry de la semana y yo la única pasajera."],
			["Lía", "La carta de Elías solo decía: \"Termina el mapa. La isla te va a enseñar el camino\"."],
			["Lía", "Bueno, isla. Enséñame."],
		]},
	])


func _on_notebook() -> void:
	var first: bool = not gs().has_flag("taller_visited")
	var lines: Array
	if first:
		lines = [
			["Lía", "Su libreta. Elías nunca salía sin ella... ¿por qué la dejó aquí?"],
			["Lía", "\"Tres miradores, levantados por los que vivieron aquí antes del pueblo. Si arden los tres, el Corazón escucha\"."],
			["Lía", "\"La bruma solo respeta lo que está en el mapa\". Y su mapa... está en blanco."],
			["Lía", "Entonces lo voy a dibujar yo."],
		]
	else:
		lines = [["Lía", "\"Si arden los tres, el Corazón escucha\". Sigo sin saber qué es el Corazón."]]
	if first:
		world.inventory.add("notebook")
	world.dialogue_box.start({"lines": lines, "set_flag": "taller_visited"})


## La cama de la posada: de tarde o de noche pasa a la manana siguiente.
func sleep() -> void:
	var hour: float = world.day_night.time_of_day
	if hour >= 6.0 and hour < 17.5:
		world.zone_banner.show_message("Todavía es temprano", "Puedes dormir desde las cinco y media de la tarde")
		return
	player.input_enabled = false
	cutscenes.overlay.fade_to(1.0, 0.6)
	await _wait(0.7)
	world.day_night.set_time(6.5)
	player.lantern.refill_full()
	player.refill_stamina()
	world.shadow_spawner.clear_all()
	cutscenes.overlay.fade_to(0.0, 0.8)
	player.input_enabled = true
	gs().set_flag("slept_once")
	world.autosave(0.0)
	world.zone_banner.show_message("Amanece", "Dormiste en la posada. La linterna está llena")


func _wait(time: float) -> void:
	var t := 0.0
	while t < time:
		await get_tree().process_frame
		t += get_process_delta_time()


# --- cinematicas de Kiko y los miradores ------------------------------------------------

func _kiko_steps() -> Array:
	var kiko: Kiko = world.villagers.kiko
	var k := kiko.global_position
	var p := player.global_position
	var side := (k - p).normalized().cross(Vector3.UP)
	return [
		{"cut": [k + side * 2.2 + Vector3(0, 0.9, 0), k + Vector3(0, 0.4, 0)]},
		{"wait": 0.8},
		{"lines": [["Kiko", "*bip... bip-bip*"], ["Lía", "¿Estás... vivo? Hola, pequeño. Yo soy Lía."], ["Kiko", "*bip!* (Kiko da un saltito y se pone a tu lado)"]]},
		{"move": [k + side * 4.0 + Vector3(0, 2.5, 0), (k + p) * 0.5 + Vector3(0, 0.6, 0), 1.5]},
	]


## Cinematica corta al encender un mirador: la camara sube por la torre.
func lookout_lit(id: String) -> void:
	if not cinematics_enabled:
		return
	var c := LookoutData.center(id)
	var top := LookoutData.top_height(id)
	var base := Vector3(c.x, top, c.y)
	var out := (Vector3(player.global_position.x, top, player.global_position.z) - base)
	out.y = 0.0
	out = out.normalized() if out.length() > 0.1 else Vector3.BACK
	await play("mirador_" + id, [
		{"cut": [base + out * 9.0 + Vector3(0, 2.0, 0), base + Vector3(0, 4.0, 0)]},
		{"move": [base + out * 16.0 + Vector3(0, 12.0, 0), base + Vector3(0, 16.5, 0), 2.5]},
		{"wait": 0.8},
		{"title": [LookoutData.LOOKOUTS[id].name, "La bruma se retira de la zona"]},
		{"move": [base + out * 60.0 + Vector3(0, 45.0, 0), base + Vector3(0, 8.0, 0), 3.0]},
		{"untitle": true},
	])


# --- acto 3 ----------------------------------------------------------------------------

func _build_barrier() -> void:
	barrier = Node3D.new()
	barrier.name = "PeakBarrier"
	add_child(barrier)
	var heart: Vector2 = IslandData.LANDMARKS.heart
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.86, 0.9, 0.98, 0.78)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var count := 40
	var width := TAU * BARRIER_RADIUS / count + 0.6
	for k in count:
		var a := TAU * k / count
		var p := heart + Vector2(cos(a), sin(a)) * BARRIER_RADIUS
		var ground := IslandData.height_at(p.x, p.y)
		var body := StaticBody3D.new()
		body.position = Vector3(p.x, ground + BARRIER_HEIGHT * 0.5 - 4.0, p.y)
		body.rotation.y = -a
		barrier.add_child(body)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.0, BARRIER_HEIGHT, width)
		shape.shape = box
		body.add_child(shape)
		_barrier_bodies.append(shape)
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.6, BARRIER_HEIGHT, width)
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)


func barrier_open() -> bool:
	return not barrier.visible


func _open_barrier(instant: bool = false) -> void:
	if barrier_open():
		return
	for shape in _barrier_bodies:
		shape.set_deferred("disabled", true)
	if instant or not cinematics_enabled:
		barrier.visible = false
		return
	barrier.visible = false
	world.zone_banner.show_message("El camino al Pico se abre", "Con los tres miradores encendidos, la bruma del Pico se aparta")


func _build_heart_core() -> void:
	var heart: Node3D = world.props.landmark_nodes.heart
	heart_interactable = Interactable.new()
	heart_interactable.prompt = "Mostrarle el mapa al Corazón"
	heart_interactable.radius = 4.0
	heart_interactable.priority = 1.0
	heart_interactable.position = Vector3(0, 1.5, 0)
	heart_interactable.enabled = false
	heart_interactable.interacted.connect(func(_by: Player) -> void: show_map())
	heart.add_child(heart_interactable)


const ELIAS_LOOK := {"shirt": Color(0.5, 0.42, 0.3), "pants": Color(0.3, 0.28, 0.24), "skin": Color(0.76, 0.6, 0.48), "hair": Color(0.88, 0.88, 0.86), "hat": Color(0.38, 0.3, 0.22)}
const ELIAS_HEART := [{"from": 0.0, "to": 24.0, "anchor": "heart_spot", "activity": "stand"}]
const ELIAS_HOME := [
	{"from": 6.0, "to": 21.0, "anchor": "taller_spot", "activity": "stand"},
	{"from": 21.0, "to": 6.0, "anchor": "casa_1_door", "activity": "home"},
]


func _build_elias() -> void:
	var heart: Vector2 = IslandData.LANDMARKS.heart
	var anchors: Dictionary = world.villagers.anchors
	anchors["heart_spot"] = IslandData.ground_point(heart.x + 4.0, heart.y + 3.0) + Vector3.UP * 0.1
	var door: Vector3 = anchors.casa_1_door
	var plaza: Vector3 = anchors.plaza
	anchors["taller_spot"] = door + (plaza - door).normalized() * 1.5
	elias = Npc.new()
	elias.id = "elias"
	elias.name = "Elias"
	elias.display_name = "Elías"
	elias.look = ELIAS_LOOK
	elias.schedule = ELIAS_HOME if gs().has_flag("game_complete") else ELIAS_HEART
	elias.anchors = anchors
	elias.day_night = world.day_night
	elias.use_navigation = false
	world.villagers.add_child(elias)
	elias.talk_requested.connect(world._on_talk_requested)


## Al llegar al Corazon: encuentra a Elias.
func meet_elias() -> void:
	if gs().has_flag("elias_found"):
		return
	var heart: Node3D = world.props.landmark_nodes.heart
	var h := heart.global_position
	var p := player.global_position
	var out := Vector3(p.x - h.x, 0, p.z - h.z).normalized()
	var e: Vector3 = world.villagers.anchors.heart_spot
	var side := (e - h).normalized().cross(Vector3.UP)
	await play("corazon", [
		{"call": func() -> void: gs().set_flag("elias_found")},
		{"cut": [h + out * 18.0 + Vector3(0, 6.0, 0), h + Vector3(0, 3.0, 0)]},
		{"move": [e + side * 4.5 + (e - h).normalized() * 3.0 + Vector3(0, 1.8, 0), e + Vector3(0, 1.3, 0), 3.0]},
		{"lines": [
			["Lía", "¡Elías!"],
			["Elías", "Lía... sabía que la carta te iba a traer. Perdóname por el susto."],
			["Elías", "Este es el Corazón. Los antiguos lo hicieron para proteger la isla de las tormentas. Levanta la bruma cuando siente peligro."],
			["Elías", "Pero se está apagando. Ya no reconoce la isla: los caminos cambiaron, el pueblo creció. Todo le parece una amenaza."],
			["Elías", "Intenté repararlo solo y me quedé atrapado en su luz. Solo puedo moverme dentro de este círculo."],
			["Lía", "¿Y cómo lo despierto?"],
			["Elías", "No hay que despertarlo. Hay que mostrarle la isla tal como es ahora. Tu mapa, Lía. Lo que dibujaste."],
		]},
	])


## Lia le muestra el mapa al Corazon: si esta lo bastante completo, el final.
func show_map() -> void:
	if gs().has_flag("game_complete"):
		return
	var ratio: float = world.map_data.explored_ratio()
	if ratio < MAP_NEEDED:
		world.dialogue_box.start({"lines": [
			["Elías", tr("Todavía tiene muchos huecos (%d%% dibujado). El Corazón necesita ver más de la isla.") % int(ratio * 100.0)],
			["Elías", tr("Recorre lo que falta y vuelve. Con un %d%% debería bastar.") % int(MAP_NEEDED * 100.0)],
		]})
		return
	await ending()


func ending() -> void:
	var dock: Vector3 = world.villagers.anchors.dock_start
	var plaza: Vector3 = world.villagers.anchors.plaza
	var heart: Node3D = world.props.landmark_nodes.heart
	var h := heart.global_position
	await play("final", [
		{"cut": [h + Vector3(6.0, 3.0, 8.0), h + Vector3(0, 3.0, 0)]},
		{"lines": [["Lía", "Mira. Esta es tu isla ahora. El pueblo, el muelle, los caminos nuevos. Nadie te quiere hacer daño."]]},
		{"move": [h + Vector3(10.0, 30.0, 14.0), h + Vector3(0, 3.0, 0), 3.0]},
		{"fade": [1.0, 1.2, Color(1.0, 0.97, 0.9)]},
		{"call": _finish_story},
		{"cut": [Vector3(60.0, 26.0, 560.0), dock + Vector3(0, 3, 0)]},
		{"fade": [0.0, 1.5, Color(1.0, 0.97, 0.9)]},
		{"move": [Vector3(30.0, 12.0, 500.0), plaza + Vector3(0, 3, 0), 5.0]},
		{"lines": [
			["Marisol", "¡Un barco! ¡Un barco de verdad, después de un año!"],
			["Elías", "La bruma se fue, Lía. Y esta vez el mapa es tuyo."],
			["Lía", "Todavía le faltan pedazos. Creo que me voy a quedar un tiempo a terminarlo."],
		]},
		{"title": ["Veralta", "Fin. La isla sigue esperando a que la recorras."]},
		{"wait": 4.0},
		{"untitle": true},
	])
	ending_finished.emit()


func _finish_story() -> void:
	gs().set_flag("map_shown")
	gs().set_flag("game_complete")
	world.day_night.set_time(6.5)
	world.shadow_spawner.clear_all()
	var dock: Vector3 = world.villagers.anchors.dock_start
	player.teleport(dock + Vector3(0, 0.2, -3.0), 0.0)
	_apply_state()


# --- la lente y las inscripciones -------------------------------------------------------

const INSCRIPTIONS := [
	{"lookout": "lookout_bosque", "lines": [["Inscripción", "\"Levantamos la primera torre donde los árboles cantan. Que su luz le recuerde al Corazón el bosque.\""]]},
	{"lookout": "lookout_cascadas", "lines": [["Inscripción", "\"La segunda, sobre el agua que cae. Que le recuerde al Corazón el río.\""]]},
	{"lookout": "lookout_costa", "lines": [["Inscripción", "\"La tercera, frente al mar. Que le recuerde al Corazón a los que llegan por agua: no son tormenta.\""]]},
	{"lookout": "heart", "lines": [["Inscripción", "\"Cuando la isla cambie, muéstrale cómo es. El Corazón no teme a lo que conoce.\""]]},
]


func _build_inscriptions() -> void:
	for k in INSCRIPTIONS.size():
		var def: Dictionary = INSCRIPTIONS[k]
		var c: Vector2 = IslandData.LANDMARKS[def.lookout]
		var p: Vector2
		if def.lookout == "heart":
			p = c + Vector2(-6.0, -5.0)
		else:
			p = c + Vector2(-LookoutData.HALF - 4.0, 4.0)
		var at := IslandData.ground_point(p.x, p.y)
		var stone := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.4, 1.8, 0.4)
		stone.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.5, 0.48, 0.45)
		stone.material_override = mat
		stone.position = at + Vector3(0, 0.8, 0)
		stone.rotation.y = 0.3 * k
		add_child(stone)
		var glyph := MeshInstance3D.new()
		var gbox := BoxMesh.new()
		gbox.size = Vector3(0.9, 1.0, 0.05)
		glyph.mesh = gbox
		var gmat := StandardMaterial3D.new()
		gmat.albedo_color = Color(0.45, 0.75, 1.0)
		gmat.emission_enabled = true
		gmat.emission = Color(0.45, 0.75, 1.0)
		gmat.emission_energy_multiplier = 0.3
		glyph.material_override = gmat
		glyph.position = Vector3(0, 0.1, 0.22)
		stone.add_child(glyph)
		var it := Interactable.new()
		it.radius = 2.4
		it.priority = 0.5
		it.position = Vector3(0, 0.2, 0.8)
		stone.add_child(it)
		it.interacted.connect(func(_by: Player) -> void: read_inscription(k))
		inscriptions.append(it)
	_update_inscriptions()


func _update_inscriptions() -> void:
	var lens: bool = world.inventory.has("lens")
	for it in inscriptions:
		it.prompt = "Leer la inscripción" if lens else "Una piedra con escritura antigua"


func read_inscription(index: int) -> void:
	_update_inscriptions()
	if not world.inventory.has("lens"):
		world.dialogue_box.start({"lines": [["Lía", "Son símbolos de los antiguos. No entiendo nada... tal vez con algo para verlos mejor."]]})
		return
	world.dialogue_box.start({"lines": INSCRIPTIONS[index].lines, "set_flag": "inscription_%d" % index})


# --- el primer barco --------------------------------------------------------------------

func _build_ship() -> void:
	first_ship = Node3D.new()
	first_ship.name = "FirstShip"
	add_child(first_ship)
	first_ship.position = Vector3(-30.0, 0.3, 515.0)
	first_ship.rotation.y = 0.3
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.25, 0.32, 0.45)
	var sail_mat := StandardMaterial3D.new()
	sail_mat.albedo_color = Color(0.95, 0.92, 0.85)
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var parts := [
		[Vector3(5.0, 2.0, 16.0), Vector3(0, 0.6, 0), hull_mat],
		[Vector3(4.0, 1.4, 6.0), Vector3(0, 2.2, 3.0), hull_mat],
		[Vector3(0.3, 12.0, 0.3), Vector3(0, 7.0, -2.0), hull_mat],
		[Vector3(0.1, 8.0, 6.0), Vector3(0, 8.0, -2.0), sail_mat],
	]
	for part in parts:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		mi.mesh = box
		mi.position = part[1]
		mi.material_override = part[2]
		first_ship.add_child(mi)
	first_ship.visible = gs().has_flag("game_complete")
