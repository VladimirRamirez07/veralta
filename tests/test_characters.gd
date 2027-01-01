extends SceneTree

## Pruebas de los personajes animados de la Fase 10B (en CI).
## Uso: godot --headless --path . --script res://tests/test_characters.gd
##
## 1. Los cuerpos y la libreria de animaciones se importan con el esqueleto
##    humanoide y las animaciones que usa el juego.
## 2. La ropa sale de las regiones de los huesos y cada personaje tiene sus
##    colores y accesorios pegados a los huesos.
## 3. El arbol de animacion cambia de estado, mezcla por velocidad, dispara
##    acciones y mueve los huesos de verdad.
## 4. Los clips propios de trepar y planear existen y se mueven.
## 5. Lia sigue al jugador: suelo, aire, nado, salto y conversacion; la
##    linterna va colgada de la cadera.
## 6. Cada habitante tiene su personaje y habla con la animacion de hablar.
## 7. La vida del pueblo: miran a Lia, la saludan con burbujas, conversan
##    entre ellos, Dona Carmen se sienta en su banca y el pescador remienda.
## 8. La charla de todos los dias: saludo segun la hora, menu de temas,
##    novedades segun la historia y una parte nueva de su vida cada vez.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _failures: Array[String] = []


func _initialize() -> void:
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_run()


func _run() -> void:
	await _frames(10)
	_test_assets()
	await _test_model()
	_test_clips()
	await _test_player()
	await _test_villagers()
	await _test_village_life()
	_test_daily_talk()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_assets() -> void:
	var lib: AnimationLibrary = load(CharacterModel.LIBRARY_PATH)
	_expect(lib != null, "La libreria de animaciones se importa como AnimationLibrary")
	if lib == null:
		return
	for anim in ["Idle", "Walk", "Jog_Fwd", "Sprint", "Jump", "Jump_Start", "Jump_Land", "Swim_Idle", "Swim_Fwd", "Idle_Talking", "Sitting_Idle", "Interact", "PickUp_Table"]:
		_expect(lib.has_animation(anim), "La libreria trae %s" % anim)
	if lib.has_animation("Walk"):
		var walk := lib.get_animation("Walk")
		_expect(walk.loop_mode == Animation.LOOP_LINEAR, "Caminar se repite en bucle")
		_expect(String(walk.track_get_path(0)).begins_with("%GeneralSkeleton:"), "Las animaciones apuntan al esqueleto humanoide")
	for body in CharacterModel.BODIES:
		var scene: PackedScene = load(CharacterModel.BODIES[body])
		var instance := scene.instantiate()
		var skeleton := instance.get_node_or_null("Armature/GeneralSkeleton") as Skeleton3D
		_expect(skeleton != null, "El cuerpo %s tiene el esqueleto humanoide" % body)
		if skeleton:
			for bone in ["Hips", "Head", "LeftHand", "RightFoot", "UpperChest"]:
				_expect(skeleton.find_bone(bone) >= 0, "El cuerpo %s tiene el hueso %s" % [body, bone])
		instance.free()


func _make(look: Dictionary) -> CharacterModel:
	var model := CharacterModel.new()
	_world.add_child(model)
	model.setup(look)
	return model


func _test_model() -> void:
	var model := _make({"body": "male", "shirt": Color.RED, "pants": Color.BLUE, "hat": Color.BLACK, "long_sleeves": false, "height": 0.7})
	_expect(model.body_type == "male", "Se puede elegir el cuerpo")
	_expect(is_equal_approx(model.get_node("Figure").scale.x, 0.7), "La altura escala al personaje")
	_expect(model.skeleton.get_bone_count() == 65, "El esqueleto tiene 65 huesos (%d)" % model.skeleton.get_bone_count())
	_expect(model.skeleton.find_children("Hat", "Node3D", true, false).size() == 1, "El sombrero va pegado a un hueso")
	var body_mesh: MeshInstance3D = model._body_mesh
	_expect(body_mesh != null and body_mesh.material_override is ShaderMaterial, "El cuerpo usa el shader de ropa")
	if body_mesh and body_mesh.material_override is ShaderMaterial:
		var mat: ShaderMaterial = body_mesh.material_override
		_expect(mat.get_shader_parameter("shirt_color") == Color.RED, "La camisa tiene su color")
		_expect(float(mat.get_shader_parameter("long_sleeves")) == 0.0, "Se eligen mangas cortas")
		var regions: PackedInt32Array = mat.get_shader_parameter("bone_region")
		var counts := [0, 0, 0, 0, 0]
		for r in regions:
			counts[r] += 1
		_expect(counts[1] >= 5 and counts[2] >= 5 and counts[3] >= 2 and counts[4] == 2, "Hay huesos de torso, piernas, pies y antebrazos (%s)" % str(counts))
	_expect(CharacterModel.region_of("LeftUpperLeg") == 2 and CharacterModel.region_of("Head") == 0 and CharacterModel.region_of("RightToes") == 3, "Cada hueso cae en su region de ropa")
	_expect(model.animation_tree.active, "El arbol de animacion esta activo")
	# Caminar mueve las piernas.
	model.speed = 1.6
	await _frames(5)
	var knee := model.skeleton.find_bone("LeftLowerLeg")
	var a := model.skeleton.get_bone_pose_rotation(knee)
	var most := 0.0
	for i in 30:
		await process_frame
		most = maxf(most, a.angle_to(model.skeleton.get_bone_pose_rotation(knee)))
	_expect(most > 0.05, "Al caminar las piernas se mueven (%.3f)" % most)
	await _frames(30)
	_expect(absf(float(model.animation_tree.get("parameters/locomotion/blend_position")) - CharacterModel.gait_position(1.6)) < 0.05, "La mezcla del suelo sigue la velocidad")
	_expect(CharacterModel.gait_position(1.3) == 1.0, "A paso de paseo solo camina")
	_expect(CharacterModel.gait_position(7.5) == 3.0 and CharacterModel.gait_position(0.0) == 0.0, "Quieto y corriendo usan sus andares")
	for sp in [1.3, 4.5, 7.5]:
		var ratio: float = sp / CharacterModel.gait_speed(CharacterModel.gait_position(sp))
		_expect(ratio > 0.8 and ratio < 1.45, "A %.1f m/s los pies van casi a la velocidad del cuerpo (%.2f)" % [sp, ratio])
	for s in [CharacterModel.State.SWIM, CharacterModel.State.CLIMB, CharacterModel.State.GLIDE, CharacterModel.State.TALK, CharacterModel.State.GROUND]:
		model.set_state(s)
		await _frames(3)
		_expect(model.animation_tree.get("parameters/state/current_state") == CharacterModel.STATE_NAMES[s], "Pasa al estado %s" % CharacterModel.STATE_NAMES[s])
	model.play_action("Jump_Start")
	await _frames(2)
	_expect(model.is_playing_action(), "Las acciones se disparan encima del estado")
	model.queue_free()


func _test_clips() -> void:
	var lib: AnimationLibrary = CharacterModel._clips
	_expect(lib != null and lib.has_animation("Climb") and lib.has_animation("Glide"), "Existen los clips de trepar y planear")
	for clip in ["Rise", "Fall", "Land_Soft", "Land_Hard"]:
		_expect(lib != null and lib.has_animation(clip), "Existe el clip %s" % clip)
	if lib and lib.has_animation("Land_Soft"):
		var land := lib.get_animation("Land_Soft")
		_expect(land.loop_mode == Animation.LOOP_NONE and land.length < 0.6, "El aterrizaje suave es corto y de un tiro (%.2f s)" % land.length)
		var hips := land.find_track(NodePath("%GeneralSkeleton:Hips"), Animation.TYPE_POSITION_3D)
		_expect(hips >= 0 and land.position_track_interpolate(hips, land.length * 0.25).y < land.position_track_interpolate(hips, land.length).y - 0.03, "Al aterrizar la cadera baja y vuelve a subir")
	if lib == null or not lib.has_animation("Climb"):
		return
	var climb := lib.get_animation("Climb")
	_expect(climb.loop_mode == Animation.LOOP_LINEAR, "Trepar se repite en bucle")
	var arm := climb.find_track(NodePath("%GeneralSkeleton:LeftUpperArm"), Animation.TYPE_ROTATION_3D)
	_expect(arm >= 0, "Trepar mueve el brazo izquierdo")
	if arm >= 0:
		var q0 := climb.rotation_track_interpolate(arm, climb.length * 0.25)
		var q1 := climb.rotation_track_interpolate(arm, climb.length * 0.75)
		_expect(q0.angle_to(q1) > 0.1, "Los brazos se alternan al trepar")


func _test_player() -> void:
	var player: Player = _world.player
	var model: Node = player.model
	var lia: CharacterModel = model.character
	_expect(lia != null and lia.body_type == "female", "Lia es un personaje animado")
	if lia == null:
		return
	for part in ["Scarf", "Backpack", "LanternMount", "BeltMount"]:
		_expect(lia.skeleton.find_children(part, "Node3D", true, false).size() == 1, "Lia lleva %s" % part)
	var spot := IslandData.ground_point(-14.0, 392.0)
	player.teleport(spot + Vector3.UP * 0.1, 0.0)
	await _frames(20)
	_expect(lia.state == CharacterModel.State.GROUND, "En el suelo Lia usa la animacion del suelo")
	var lantern: Node3D = model.get_node("Body/Lantern")
	var mount := lia.skeleton.find_children("LanternMount", "Node3D", true, false)[0] as Node3D
	_expect(lantern.global_position.distance_to(mount.global_position + Vector3.DOWN * 0.16) < 0.05, "La linterna cuelga de la mano derecha")
	var hand := lia.bone_global_transform("RightHand").origin
	_expect(lantern.global_position.distance_to(hand) < 0.3, "La linterna queda pegada a la mano (%.2f m)" % lantern.global_position.distance_to(hand))
	# En el aire.
	player.teleport(spot + Vector3.UP * 12.0, 0.0)
	await _frames(6)
	_expect(lia.state == CharacterModel.State.AIR, "Cayendo Lia usa la animacion de aire")
	await _frames(90)
	# Nadando.
	var edge := IslandData.coast_radius(0.9)
	var sea := Vector3(cos(0.9) * (edge + 40.0), -0.5, sin(0.9) * (edge + 40.0))
	player.teleport(sea, 0.0)
	await _frames(30)
	_expect(player.is_swimming() and lia.state == CharacterModel.State.SWIM, "En el agua Lia nada")
	var belt := lia.skeleton.find_children("BeltMount", "Node3D", true, false)[0] as Node3D
	_expect(lantern.global_position.distance_to(belt.global_position + Vector3.DOWN * 0.16) < 0.05, "Al nadar la linterna va en el cinturon")
	# Conversando.
	player.teleport(spot + Vector3.UP * 0.1, 0.0)
	await _frames(30)
	model.set("talking", true)
	await _frames(3)
	_expect(lia.state == CharacterModel.State.TALK, "Al conversar Lia usa la animacion de hablar")
	model.set("talking", false)
	await _frames(3)
	model._on_landed(8.0)
	await _frames(2)
	_expect(lia.is_playing_action(), "Al caer de un salto se ve el aterrizaje")


func _test_villagers() -> void:
	var villagers: Villagers = _world.villagers
	var with_model := 0
	for npc in villagers.npcs.values():
		var character := FigureBuilder.character_of((npc as Npc)._body)
		if character and character.skeleton:
			with_model += 1
	_expect(with_model == villagers.npcs.size(), "Cada habitante tiene su personaje (%d de %d)" % [with_model, villagers.npcs.size()])
	var marisol: Npc = villagers.npcs.get("marisol")
	if marisol == null:
		_failures.append("Falta Marisol")
		return
	var character := FigureBuilder.character_of(marisol._body)
	var mat: ShaderMaterial = character._body_mesh.material_override
	_expect(float(mat.get_shader_parameter("apron")) == 1.0, "Marisol lleva delantal")
	_world.day_night.set_time(10.0)
	marisol.refresh_schedule(true)
	marisol.start_talk(_world.player)
	await _frames(10)
	_expect(character.state == CharacterModel.State.TALK, "Marisol habla con la animacion de hablar")
	marisol.end_talk()
	await _frames(10)
	_expect(character.state == CharacterModel.State.GROUND, "Al terminar vuelve a su animacion normal")


func _test_village_life() -> void:
	var villagers: Villagers = _world.villagers
	var player: Player = _world.player
	_world.day_night.set_time(10.0)
	for n in villagers.npcs.values():
		(n as Npc).refresh_schedule(true)
	await _frames(20)
	# Dona Carmen, sentada en su banca.
	var carmen: Npc = villagers.npcs.villager_grandma
	var carmen_model := FigureBuilder.character_of(carmen._body)
	await _frames(10)
	_expect(villagers.has_node("PlazaBench"), "La plaza tiene una banca")
	_expect(carmen_model.state == CharacterModel.State.SIT, "Dona Carmen se sienta en su banca")
	var fisher: Npc = villagers.npcs.villager_fisher
	_expect(FigureBuilder.character_of(fisher._body).state == CharacterModel.State.WORK, "El pescador remienda sus redes")
	# Lia pasa cerca: la miran y la saludan.
	carmen.greet_cooldown = 0.0
	player.teleport(carmen.global_position + Vector3(2.5, 0.2, 0.0), 0.0)
	await _frames(45)
	_expect(carmen.bubble.visible, "Al pasar Lia cerca, la saludan con una burbuja")
	_expect(carmen_model.poser.look_weight > 0.5, "Miran a Lia cuando la tienen cerca")
	_expect(carmen.greet_cooldown > 30.0, "No vuelven a saludar enseguida")
	# Al hablarle sentada, conversa sentada.
	carmen.start_talk(player)
	await _frames(6)
	_expect(carmen_model.state == CharacterModel.State.SIT_TALK, "Sentada, habla sin levantarse")
	carmen.end_talk()
	player.teleport(IslandData.ground_point(-14.0, 392.0) + Vector3.UP * 0.1, 0.0)
	# Dos vecinos que se cruzan conversan.
	var a: Npc = villagers.npcs.villager_teacher
	var b: Npc = villagers.npcs.villager_kid
	for n in [a, b]:
		n.chat_cooldown = 0.0
		n._has_target = false
		n._wander_wait = 30.0
	b.global_position = a.global_position + Vector3(2.0, 0.0, 0.0)
	await _frames(150)
	_expect(a.is_chatting() and a.chat_partner == b and b.chat_partner == a, "Dos vecinos cerca se ponen a conversar")
	_expect(FigureBuilder.character_of(a._body).state == CharacterModel.State.TALK, "Conversando usan la animacion de hablar")
	_expect(a.bubble.visible or b.bubble.visible, "Se ve lo que se dicen")
	# Si Lia le habla a uno, la charla entre ellos termina.
	a.start_talk(player)
	await _frames(3)
	_expect(not a.is_chatting() and not b.is_chatting(), "Si Lia les habla, dejan su charla")
	a.end_talk()


func _test_daily_talk() -> void:
	_expect(DialogueLibrary.time_slot(8.0) == "morning" and DialogueLibrary.time_slot(14.0) == "afternoon" and DialogueLibrary.time_slot(19.5) == "evening" and DialogueLibrary.time_slot(23.0) == "night", "La hora del dia elige el saludo")
	var talk := DialogueLibrary.talk_data()
	for id in ["marisol", "beto", "rosa", "ulises", "villager_fisher", "villager_teacher", "villager_vendor", "villager_grandma", "villager_kid", "villager_farmer"]:
		_expect(DialogueLibrary.has_talk(id), "%s tiene charla de todos los dias" % id)
		var person: Dictionary = talk.get(id, {})
		_expect((person.get("about", []) as Array).size() >= 3, "%s cuenta al menos tres cosas de su vida" % id)
		_expect((person.get("barks", []) as Array).size() >= 2, "%s tiene saludos para las burbujas" % id)
	# Con la historia ya empezada, Marisol usa la charla de todos los dias.
	var gs := Game.state()
	gs.set_flag("met_marisol")
	gs.set_flag("marisol_saw_kiko")
	gs.set_flag("quest_recetas_start")
	var convo := DialogueLibrary.pick("villager_teacher", false, 8.5, "Maestra Inés", 3)
	_expect(convo.get("id") == "hub", "Sin nada de historia pendiente, se arma la charla de todos los dias")
	var greeting: String = convo.lines[0][1]
	_expect((talk.villager_teacher.greet.morning as Array).has(greeting), "De manana saluda con un saludo de manana")
	var texts: Array = (convo.choices as Array).map(func(c: Dictionary) -> String: return c.text)
	_expect(texts.size() == 3 and texts.has(talk.hub.news) and texts.has(talk.hub.about) and texts.has(talk.hub.bye), "El menu trae novedades, su vida y despedirse")
	var again := DialogueLibrary.pick("villager_teacher", false, 9.0, "Maestra Inés", 3)
	_expect((talk.villager_teacher.again as Array).has(again.lines[0][1]), "Si ya hablaron hoy, lo nota")
	var about_choice: Dictionary = (convo.choices as Array).filter(func(c: Dictionary) -> bool: return c.text == talk.hub.about)[0]
	gs.set_flag(about_choice.set_flag)
	var next := DialogueLibrary.pick("villager_teacher", false, 15.0, "Maestra Inés", 4)
	var next_about: Dictionary = (next.choices as Array).filter(func(c: Dictionary) -> bool: return c.text == talk.hub.about)[0]
	_expect(next_about.set_flag != about_choice.set_flag, "Cada vez cuenta una parte nueva de su vida")
	# En la caja de dialogo, despues de un tema se vuelve al menu.
	var box: DialogueBox = _world.dialogue_box
	var hub := DialogueLibrary.pick("villager_vendor", false, 10.0, "Don Toño", 7)
	box.start(hub)
	box.advance()
	box.advance()
	_expect(box.choices_visible(), "Despues del saludo aparece el menu de temas")
	box.choose(0)
	box.advance()
	box.advance()
	_expect(box.choices_visible() and (hub.choices as Array).size() == 2, "Despues de un tema vuelve el menu, sin ese tema")
	box.choose((hub.choices as Array).size() - 1)
	box.advance()
	box.advance()
	_expect(not box.is_active, "Despedirse termina la charla")
	box.force_end()
	# Las novedades siguen la historia.
	gs.set_flag("faro_lit")
	var seen_lit := false
	var seen_dark := false
	for i in 60:
		var n := DialogueLibrary.pick_news("villager_vendor", false, 10.0)
		if n.contains("alumbrar"):
			seen_lit = true
		if n.contains("lleva un año apagado"):
			seen_dark = true
	_expect(seen_lit and not seen_dark, "Las novedades cambian segun como va la historia")
	# Los de la historia siguen teniendo sus conversaciones de mision primero.
	gs.flags.erase("met_rosa")
	_expect(DialogueLibrary.pick("rosa", false, 10.0, "", 5).get("id") == "intro", "Las conversaciones de historia van antes que la charla")


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_characters: importacion, ropa, accesorios, arbol de animacion, clips, Lia y habitantes")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
