extends SceneTree

## Pruebas de Lia y la camara en tercera persona (se ejecutan en CI).
## Uso: godot --headless --path . --script res://tests/test_player.gd
##
## Simulan la entrada con Input.action_press sobre la zona de pruebas y miden
## lo que pasa con la fisica real: velocidades, altura del salto, coyote time,
## buffer de salto, bloques alcanzables, huecos, rampas y la camara.

const GROUNDS: String = "res://scenes/world/test_grounds.tscn"
const ACTIONS: Array[String] = ["move_forward", "move_back", "move_left", "move_right", "jump", "sprint", "camera_left", "camera_right", "camera_up", "camera_down"]

var _world: Node3D
var _player: Player
var _failures: Array[String] = []
var _jumps: int = 0


func _initialize() -> void:
	_world = load(GROUNDS).instantiate()
	root.add_child(_world)
	current_scene = _world
	_player = _world.get_node("Player")
	_player.jumped.connect(func() -> void: _jumps += 1)
	_run()


func _run() -> void:
	await _frames(20)
	await _test_spawn()
	await _test_walk_and_sprint()
	await _test_stop()
	await _test_jump_heights()
	await _test_coyote_time()
	await _test_jump_buffer()
	await _test_reachable_blocks()
	await _test_gaps()
	await _test_ramps()
	await _test_camera()
	await _test_input_disabled()
	_finish()


# --- utilidades ---------------------------------------------------------------

func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _release_all() -> void:
	for a in ACTIONS:
		Input.action_release(a)


func _place(point: Vector3, facing_yaw: float) -> void:
	_release_all()
	_player.teleport(point, facing_yaw)
	await _frames(12)


func _block(block_name: String) -> StaticBody3D:
	return _world.get_node("Blocks/" + block_name)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


# --- pruebas ------------------------------------------------------------------

func _test_spawn() -> void:
	_expect(_player.is_on_floor(), "Lia empieza sobre el suelo")
	_expect(_player.global_position.distance_to(_world.SPAWN_POINT) < 0.3, "Lia aparece en el punto de inicio")


func _test_walk_and_sprint() -> void:
	await _place(Vector3(0, 0, 6), 0.0)
	var start := _player.global_position
	Input.action_press("move_forward")
	await _frames(60)
	var walk_speed := _player.horizontal_speed()
	var moved := _player.global_position - start
	_expect(absf(walk_speed - _player.walk_speed) < 0.2, "Caminar llega a %.1f m/s (fue %.2f)" % [_player.walk_speed, walk_speed])
	_expect(moved.z < -3.5 and absf(moved.x) < 0.2, "Adelante mueve hacia donde mira la camara (%s)" % str(moved))
	Input.action_press("sprint")
	await _frames(30)
	var sprint_speed := _player.horizontal_speed()
	_expect(absf(sprint_speed - _player.sprint_speed) < 0.2, "Correr llega a %.1f m/s (fue %.2f)" % [_player.sprint_speed, sprint_speed])
	_expect(_player.is_sprinting, "Lia marca que esta corriendo")
	_release_all()


func _test_stop() -> void:
	await _frames(20)
	_expect(_player.horizontal_speed() < 0.05, "Al soltar los controles Lia se detiene en menos de 0.35 s")


func _test_jump_heights() -> void:
	await _place(Vector3(0, 0, 4), 0.0)
	var base_y := _player.global_position.y
	Input.action_press("jump")
	var peak := await _peak_height(70)
	_expect(absf(peak - base_y - _player.jump_height) < 0.12, "El salto completo sube %.1f m (fue %.2f)" % [_player.jump_height, peak - base_y])
	await _place(Vector3(0, 0, 4), 0.0)
	Input.action_press("jump")
	await _frames(3)
	Input.action_release("jump")
	peak = await _peak_height(60)
	_expect(peak - base_y < 0.8, "Soltar el salto temprano da un salto corto (fue %.2f m)" % (peak - base_y))


func _peak_height(frames: int) -> float:
	var peak := _player.global_position.y
	for i in frames:
		await physics_frame
		peak = maxf(peak, _player.global_position.y)
	_release_all()
	await _frames(10)
	return peak


func _test_coyote_time() -> void:
	# Camina por el borde del bloque de 1 m y salta 4 cuadros despues de salir.
	var step := _block(_world.step_name(1))
	await _place(step.global_position + Vector3(0, 0.6, 0.6), PI)
	Input.action_press("move_forward")
	var left_floor := false
	for i in 90:
		await physics_frame
		if not _player.is_on_floor():
			left_floor = true
			break
	_expect(left_floor, "Lia sale caminando del borde del bloque")
	await _frames(4)
	var jumps_before := _jumps
	Input.action_press("jump")
	await _frames(2)
	_expect(_jumps == jumps_before + 1 and _player.velocity.y > 0.0, "Coyote time: se puede saltar justo despues de salir del borde")
	_release_all()
	await _frames(60)
	# Mucho despues de salir del borde ya no se puede saltar en el aire.
	await _place(step.global_position + Vector3(0, 0.6, 0.6), PI)
	Input.action_press("move_forward")
	for i in 90:
		await physics_frame
		if not _player.is_on_floor():
			break
	await _frames(9)
	jumps_before = _jumps
	Input.action_press("jump")
	await _frames(1)
	_expect(_jumps == jumps_before and not _player.is_on_floor(), "Pasado el coyote time no hay salto en el aire")
	_release_all()
	await _frames(60)


func _test_jump_buffer() -> void:
	await _place(Vector3(4, 2.5, 2), 0.0)
	var pressed := false
	var jumps_before := _jumps
	for i in 90:
		await physics_frame
		if not pressed and _player.global_position.y < 0.35 and _player.velocity.y < 0.0:
			Input.action_press("jump")
			pressed = true
		if _jumps > jumps_before:
			break
	_expect(pressed, "La prueba del buffer llego a presionar saltar en el aire")
	_expect(_jumps == jumps_before + 1, "Buffer de salto: presionar justo antes de aterrizar salta al tocar el suelo")
	_release_all()
	await _frames(70)


func _test_reachable_blocks() -> void:
	for i in _world.REACHABLE_HEIGHTS.size():
		var h: float = _world.REACHABLE_HEIGHTS[i]
		var top := await _jump_onto(_block(_world.step_name(i)))
		_expect(top >= h - 0.06 and _player.is_on_floor(), "Se sube saltando al bloque de %.1f m (quedo a %.2f)" % [h, top])
	var top_high := await _jump_onto(_block("StepTooHigh"))
	_expect(top_high < 0.2, "El bloque de %.1f m no se alcanza (quedo a %.2f)" % [_world.UNREACHABLE_HEIGHT, top_high])


## Camina hacia el bloque, salta a 1.3 m de su cara y devuelve la altura final.
func _jump_onto(block: StaticBody3D) -> float:
	var center := block.global_position
	var face_z := center.z + 1.5
	await _place(Vector3(center.x, 0, face_z + 3.5), 0.0)
	Input.action_press("move_forward")
	for i in 90:
		await physics_frame
		if _player.global_position.z <= face_z + 1.3:
			break
	Input.action_press("jump")
	var airborne := false
	for i in 90:
		await physics_frame
		if not _player.is_on_floor():
			airborne = true
		elif airborne:
			break
	_release_all()
	await _frames(10)
	return _player.global_position.y


func _test_gaps() -> void:
	var names: Array[String] = ["GapStart"]
	for i in _world.GAPS.size():
		names.append("Gap_%d" % (i + 1))
	for i in _world.GAPS.size():
		var from := _block(names[i]).global_position
		var to := _block(names[i + 1]).global_position
		var sprint: bool = i > 0
		await _place(Vector3(from.x, 1.0, from.z + 1.2), 0.0)
		Input.action_press("move_forward")
		if sprint:
			Input.action_press("sprint")
		var jumped := false
		var airborne := false
		for f in 150:
			await physics_frame
			if not jumped and _player.global_position.z <= from.z - 1.25:
				Input.action_press("jump")
				jumped = true
			if jumped and not _player.is_on_floor():
				airborne = true
			if airborne and _player.is_on_floor():
				break
		_release_all()
		await _frames(10)
		var p := _player.global_position
		var landed := p.y > 0.9 and absf(p.z - to.z) < 1.9
		_expect(landed, "Se cruza el hueco de %.1f m %s (quedo en z=%.2f, y=%.2f)" % [_world.GAPS[i], "corriendo" if sprint else "caminando", p.z, p.y])


func _test_ramps() -> void:
	var gentle := _block("RampGentle")
	await _place(Vector3(gentle.global_position.x, 0, -0.5), 0.0)
	Input.action_press("move_forward")
	await _frames(240)
	_release_all()
	await _frames(10)
	_expect(_player.global_position.y > 3.8, "La rampa de 25 grados se sube caminando (llego a %.2f m)" % _player.global_position.y)
	var steep := _block("RampSteep")
	await _place(Vector3(steep.global_position.x, 0, -0.5), 0.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(180)
	_release_all()
	await _frames(30)
	_expect(_player.global_position.y < 1.2, "La rampa de 55 grados no se puede subir (llego a %.2f m)" % _player.global_position.y)


func _test_camera() -> void:
	var rig := _player.camera_rig
	# De espaldas al muro (mirando a -X), la camara queda contra el y debe acercarse.
	await _place(Vector3(_world.CAMERA_WALL_X - 3.0, 0, 0), PI / 2.0)
	await _frames(20)
	var hit := rig.spring_arm.get_hit_length()
	_expect(hit < rig.target_distance() - 0.5, "La camara se acerca cuando hay un muro detras (largo %.2f)" % hit)
	# Lejos del muro el brazo queda completo.
	await _place(Vector3(0, 0, -20), 0.0)
	await _frames(30)
	hit = rig.spring_arm.get_hit_length()
	_expect(hit > rig.target_distance() - 0.3, "Sin obstaculos la camara queda a su distancia (largo %.2f)" % hit)
	# Girar la camara 90 grados cambia hacia donde camina Lia.
	rig.rotate_view(PI / 2.0, 0.0)
	var start := _player.global_position
	Input.action_press("move_forward")
	await _frames(40)
	_release_all()
	var moved := _player.global_position - start
	_expect(moved.x < -2.0 and absf(moved.z) < 0.3, "Adelante sigue a la camara girada (%s)" % str(moved))
	# Inclinacion limitada.
	rig.rotate_view(0.0, 10.0)
	_expect(rig.pitch() <= deg_to_rad(rig.max_pitch_deg) + 0.001, "La camara no pasa su limite hacia arriba")
	rig.rotate_view(0.0, -20.0)
	_expect(rig.pitch() >= deg_to_rad(rig.min_pitch_deg) - 0.001, "La camara no pasa su limite hacia abajo")
	# Zoom limitado.
	rig.zoom(100.0)
	_expect(is_equal_approx(rig.target_distance(), rig.max_distance), "El zoom no pasa la distancia maxima")
	rig.zoom(-100.0)
	_expect(is_equal_approx(rig.target_distance(), rig.min_distance), "El zoom no pasa la distancia minima")
	rig.zoom((rig.distance - rig.min_distance) / rig.zoom_step)
	# El stick derecho gira la camara.
	var yaw_before := rig.yaw()
	Input.action_press("camera_right", 1.0)
	await _frames(20)
	_release_all()
	_expect(rig.yaw() < yaw_before - 0.3, "El stick derecho gira la camara")


func _test_input_disabled() -> void:
	await _place(Vector3(0, 0, -20), 0.0)
	_player.input_enabled = false
	var start := _player.global_position
	Input.action_press("move_forward")
	Input.action_press("jump")
	await _frames(30)
	_release_all()
	_expect(_player.global_position.distance_to(start) < 0.05, "Con la entrada desactivada Lia no se mueve ni salta")
	_player.input_enabled = true


func _finish() -> void:
	_release_all()
	if _failures.is_empty():
		print("OK test_player: movimiento, salto, alcance, rampas y camara")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
