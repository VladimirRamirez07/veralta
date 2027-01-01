extends SceneTree

## Pruebas de la plaza, la fuente y los planos de cine (en CI).
## Uso: godot --headless --path . --script res://tests/test_cinematics.gd
##
## 1. La fuente tiene agua, cortina y gotas, y su pila se puede rodear.
## 2. El empedrado de la plaza se pisa por encima: Lia y los vecinos no se
##    hunden en el.
## 3. Al conversar, la camara pasa a planos de cine y vuelve al terminar.
## 4. Descubrir una zona nueva muestra el lugar con la camara mientras Lia lo
##    mira, y se puede saltar.
## 5. Al usar algo, Lia se gira y lo toca o lo recoge.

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
	_world.day_night.frozen = true
	_world.day_night.set_time(10.0)
	_test_fountain()
	await _test_paving()
	await _test_dialogue_camera()
	await _test_discovery()
	await _test_interaction()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_fountain() -> void:
	var props: IslandProps = _world.props
	var fountain := props.fountain
	_expect(fountain != null, "La plaza tiene fuente")
	if fountain == null:
		return
	var water := fountain.get_node_or_null("Water") as MeshInstance3D
	_expect(water != null and water.material_override is ShaderMaterial, "La pila tiene agua")
	if water and water.material_override is ShaderMaterial:
		var mat: ShaderMaterial = water.material_override
		_expect(mat.shader.resource_path == "res://shaders/water.gdshader", "El agua de la fuente usa el shader de agua")
		_expect(float(mat.get_shader_parameter("shore_waves")) == 0.0, "En la fuente no hay olas de playa")
	_expect(fountain.get_node_or_null("Curtain") != null, "El agua cae del plato en cortina")
	_expect(fountain.get_node_or_null("Spray") is GPUParticles3D, "Del centro salen gotas")
	var walls := 0
	for child in fountain.get_children():
		if child is StaticBody3D:
			walls += 1
	_expect(walls >= 16, "La pila tiene paredes con colision (%d)" % walls)


func _test_paving() -> void:
	var props: IslandProps = _world.props
	var plaza: Node3D = props.landmark_nodes.plaza
	var floor_y := plaza.global_position.y + props.plaza_floor_height
	_expect(props.plaza_floor_height >= 0.06, "El empedrado queda por encima del suelo")
	var player: Player = _world.player
	var worst := 0.0
	for spot in [Vector3(5.5, 0, 0), Vector3(-3.0, 0, 6.0), Vector3(0, 0, -7.5), Vector3(7.0, 0, 3.5)]:
		var p: Vector3 = plaza.global_position + spot
		player.teleport(Vector3(p.x, floor_y + 0.6, p.z), 0.0)
		await _frames(25)
		worst = maxf(worst, floor_y - player.global_position.y)
	_expect(worst < 0.05, "Lia camina sobre el empedrado, sin hundirse (%.2f m)" % worst)
	var villagers: Villagers = _world.villagers
	_expect((villagers.anchors.plaza as Vector3).y >= floor_y - 0.01, "Los vecinos se paran sobre el empedrado")
	player.teleport(IslandData.ground_point(-14.0, 392.0) + Vector3.UP * 0.1, 0.0)
	await _frames(10)


func _test_dialogue_camera() -> void:
	var cam: DialogueCamera = _world.dialogue_camera
	var player: Player = _world.player
	var marisol: Npc = _world.villagers.npcs.marisol
	marisol.refresh_schedule(true)
	var to := marisol.global_position - player.global_position
	player.teleport(marisol.global_position - to.normalized() * 2.0 + Vector3.UP * 0.2, 0.0)
	await _frames(10)
	_world.cinematics_enabled = true
	_world._on_talk_requested(marisol)
	await _frames(5)
	var box: DialogueBox = _world.dialogue_box
	_expect(box.is_active, "La conversacion empieza")
	_expect(cam.active and cam.camera.current, "Al conversar la camara pasa a un plano de cine")
	_expect(cam.shot == "wide", "Empieza con un plano de los dos")
	var eye := cam.camera.global_position
	_expect(eye.distance_to(player.global_position) < 8.0, "El plano queda cerca de la conversacion")
	# La camara encuadra a los dos: los tiene delante.
	await create_timer(1.0).timeout
	var forward := -cam.camera.global_transform.basis.z
	var mid := (player.global_position + marisol.global_position) * 0.5 + Vector3.UP * 1.3
	_expect(forward.dot((mid - cam.camera.global_position).normalized()) > 0.85, "El plano mira a los dos")
	cam.focus_speaker("Marisol")
	cam.focus_speaker("Lía")
	_expect(cam.shot == "lia", "Cuando habla Lia, la camara la busca")
	cam.focus_speaker("Marisol")
	_expect(cam.shot == "partner", "Cuando habla el otro, la camara lo busca")
	var guard := 0
	while box.is_active and guard < 60:
		box.advance()
		box.advance()
		if box.choices_visible():
			box.choose(((box._convo.get("choices", []) as Array).size()) - 1)
		await _frames(2)
		guard += 1
	_expect(not box.is_active, "La conversacion termina")
	await create_timer(1.2).timeout
	_expect(not cam.active and player.camera_rig.camera.current, "Al terminar vuelve la camara de juego")
	_world.cinematics_enabled = false


func _test_discovery() -> void:
	var player: Player = _world.player
	var cuts: CutscenePlayer = _world.cutscenes
	var zone := IslandData.zone_by_id("llanos")
	var steps: Array = _world.discovery_steps(zone)
	var moves := steps.filter(func(s: Dictionary) -> bool: return s.has("move"))
	_expect(moves.size() >= 2, "Descubrir una zona tiene un viaje de camara")
	if moves.size() >= 2:
		var high: Vector3 = moves[moves.size() - 1].move[0]
		_expect(high.y > player.global_position.y + 4.0, "La camara se eleva para mostrar el lugar")
	# La primera vez que llega, se ve; la segunda no.
	_world.cinematics_enabled = true
	_world._on_zone_discovered(zone, false)
	_expect(not cuts.is_playing, "Volver a una zona ya vista no interrumpe")
	_world._on_zone_discovered(IslandData.zone_by_id("puerto_niebla"), true)
	_expect(not cuts.is_playing, "El pueblo del comienzo no tiene esta toma")
	_world._on_zone_discovered(zone, true)
	await _frames(3)
	_expect(cuts.is_playing and cuts.current == "zone_llanos", "Al descubrir una zona se muestra el lugar")
	_expect(player.model.get("look_override") != null, "Lia mira hacia el lugar nuevo")
	_expect(not player.input_enabled, "Durante la toma Lia no se mueve")
	cuts.skip()
	await _frames(20)
	_expect(not cuts.is_playing and player.input_enabled, "La toma se puede saltar y devuelve el control")
	_expect(player.model.get("look_override") == null, "Al terminar, Lia deja de mirar fijo")
	_expect(player.camera_rig.camera.current, "Vuelve la camara de juego")
	_world.cinematics_enabled = false


func _test_interaction() -> void:
	var player: Player = _world.player
	var lia: CharacterModel = player.model.character
	var interactor: Interactor = player.get_node("Interactor")
	await _frames(40)
	var low := Interactable.new()
	_world.add_child(low)
	low.global_position = player.global_position + Vector3(1.0, 0.3, 0.0)
	interactor.used.emit(low)
	await _frames(2)
	var node := (lia.animation_tree.tree_root as AnimationNodeBlendTree).get_node("action_anim") as AnimationNodeAnimation
	_expect(lia.is_playing_action() and node.animation == &"ual/PickUp_Table", "Lo que esta abajo, Lia lo recoge")
	var yaw: float = player.model.rotation.y
	_expect(absf(angle_difference(yaw, atan2(-1.0, 0.0))) < 0.1, "Lia se gira hacia lo que usa")
	await _frames(90)
	var high := Interactable.new()
	_world.add_child(high)
	high.global_position = player.global_position + Vector3(0.0, 1.3, -1.0)
	interactor.used.emit(high)
	await _frames(2)
	_expect(node.animation == &"ual/Interact", "Lo que esta a la altura de las manos, Lia lo toca")
	low.queue_free()
	high.queue_free()


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_cinematics: fuente, empedrado, camara de conversacion, descubrir zonas e interacciones")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
