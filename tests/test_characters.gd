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
	await _frames(12)
	var b := model.skeleton.get_bone_pose_rotation(knee)
	_expect(a.angle_to(b) > 0.02, "Al caminar las piernas se mueven")
	_expect(is_equal_approx(float(model.animation_tree.get("parameters/locomotion/blend_position")), 1.6), "La mezcla del suelo sigue la velocidad")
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
	for part in ["Scarf", "Backpack", "LanternMount"]:
		_expect(lia.skeleton.find_children(part, "Node3D", true, false).size() == 1, "Lia lleva %s" % part)
	var spot := IslandData.ground_point(-14.0, 392.0)
	player.teleport(spot + Vector3.UP * 0.1, 0.0)
	await _frames(20)
	_expect(lia.state == CharacterModel.State.GROUND, "En el suelo Lia usa la animacion del suelo")
	var lantern: Node3D = model.get_node("Body/Lantern")
	var mount := lia.skeleton.find_children("LanternMount", "Node3D", true, false)[0] as Node3D
	_expect(lantern.global_position.distance_to(mount.global_position) < 0.05, "La linterna cuelga de la cadera")
	_expect(lantern.global_position.y < player.global_position.y + 1.2 and lantern.global_position.y > player.global_position.y + 0.5, "La linterna queda a la altura de la cadera")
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
	# Conversando.
	player.teleport(spot + Vector3.UP * 0.1, 0.0)
	await _frames(30)
	model.set("talking", true)
	await _frames(3)
	_expect(lia.state == CharacterModel.State.TALK, "Al conversar Lia usa la animacion de hablar")
	model.set("talking", false)
	await _frames(3)
	player.jumped.emit()
	await _frames(2)
	_expect(lia.is_playing_action(), "Al saltar se ve el impulso")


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


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_characters: importacion, ropa, accesorios, arbol de animacion, clips, Lia y habitantes")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
