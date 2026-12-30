class_name CutscenePlayer
extends Node
## Reproduce cinematicas cortas: una lista de pasos que mueven una camara
## propia, muestran lineas de dialogo, esperan, funden a negro o ejecutan algo.
## Lia no se mueve mientras dura. Esc la salta: los pasos que cambian el juego
## ("call") igual se ejecutan, el resto se pasa de largo.
##
## Pasos (diccionarios con una sola clave):
##   {"cut": [pos, mirar_a]}              camara en un punto, sin transicion
##   {"move": [pos, mirar_a, segundos]}   la camara viaja suave hasta ahi
##   {"lines": [[quien, texto], ...]}     dialogo; espera a que termine
##   {"wait": segundos}
##   {"fade": [alpha, segundos]} o {"fade": [alpha, segundos, color]}
##   {"title": [titulo, subtitulo]} / {"untitle": true}
##   {"call": Callable}

signal started(id: String)
signal finished(id: String)

var player: Player
var dialogue_box: DialogueBox
var overlay: CinemaOverlay
var camera: Camera3D
var is_playing: bool = false
var current: String = ""
## Ids de las cinematicas ya vistas (para no repetirlas).
var seen: Dictionary = {}

var _skipping: bool = false


func setup(who: Player, box: DialogueBox, cinema: CinemaOverlay) -> void:
	player = who
	dialogue_box = box
	overlay = cinema
	camera = Camera3D.new()
	camera.name = "CutsceneCamera"
	camera.fov = 60.0
	camera.far = 2000.0
	add_child(camera)


func play(id: String, steps: Array) -> void:
	if is_playing:
		return
	is_playing = true
	current = id
	_skipping = false
	seen[id] = true
	player.input_enabled = false
	player.lantern.input_enabled = false
	Game.state().ui_busy = true
	camera.global_transform = player.camera_rig.camera.global_transform
	camera.make_current()
	overlay.show_bars(true)
	# El dialogo sube para que la franja de abajo no lo tape.
	dialogue_box.position.y = -CinemaOverlay.BAR_HEIGHT
	started.emit(id)
	for step in steps:
		await _run(step)
	overlay.show_bars(false)
	if overlay.fade_alpha() > 0.0:
		overlay.fade_to(0.0, 0.0 if _skipping else 0.6)
	overlay.hide_title(0.0 if _skipping else 0.6)
	dialogue_box.force_end()
	dialogue_box.position.y = 0.0
	player.camera_rig.snap_behind(player.model.rotation.y)
	player.camera_rig.camera.make_current()
	player.input_enabled = true
	player.lantern.input_enabled = true
	Game.state().ui_busy = false
	is_playing = false
	current = ""
	finished.emit(id)


## Salta lo que queda de la cinematica.
func skip() -> void:
	if not is_playing:
		return
	_skipping = true
	dialogue_box.force_end()


func _unhandled_input(event: InputEvent) -> void:
	if is_playing and event.is_action_pressed("pause"):
		skip()
		get_viewport().set_input_as_handled()


func _run(step: Dictionary) -> void:
	if step.has("call"):
		(step.call as Callable).call()
		return
	if _skipping:
		if step.has("cut"):
			_place(step.cut[0], step.cut[1])
		elif step.has("move"):
			_place(step.move[0], step.move[1])
		return
	if step.has("cut"):
		_place(step.cut[0], step.cut[1])
	elif step.has("move"):
		await _move(step.move[0], step.move[1], float(step.move[2]))
	elif step.has("lines"):
		dialogue_box.start({"lines": step.lines})
		while dialogue_box.is_active and not _skipping:
			await get_tree().process_frame
		Game.state().ui_busy = true
	elif step.has("wait"):
		await _wait(float(step.wait))
	elif step.has("fade"):
		var f: Array = step.fade
		var color: Color = f[2] if f.size() > 2 else Color.BLACK
		overlay.fade_to(float(f[0]), float(f[1]), color)
		await _wait(float(f[1]))
	elif step.has("title"):
		overlay.show_title(step.title[0], step.title[1])
	elif step.has("untitle"):
		overlay.hide_title()


func _place(pos: Vector3, look: Vector3) -> void:
	camera.global_position = pos
	if not pos.is_equal_approx(look):
		camera.look_at(look, Vector3.UP)


func _move(pos: Vector3, look: Vector3, time: float) -> void:
	var from := camera.global_transform
	var to := Transform3D(Basis(), pos).looking_at(look, Vector3.UP)
	var t := 0.0
	while t < time and not _skipping:
		await get_tree().process_frame
		t += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, clampf(t / time, 0.0, 1.0))
		camera.global_transform = from.interpolate_with(to, k)
	camera.global_transform = to


func _wait(time: float) -> void:
	var t := 0.0
	while t < time and not _skipping:
		await get_tree().process_frame
		t += get_process_delta_time()
