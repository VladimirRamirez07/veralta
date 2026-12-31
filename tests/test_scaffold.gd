extends SceneTree

## Pruebas de la base del proyecto (se ejecutan en CI).
## Uso: godot --headless --path . --script res://tests/test_scaffold.gd
##
## 1. La configuracion del proyecto es la esperada (nombre, version, 3D, Jolt).
## 2. Todas las acciones de control existen, con teclado y mando.
## 3. La escena principal carga, corre 120 cuadros y muestra la version.

const REQUIRED_ACTIONS: Dictionary = {
	# accion: [necesita teclado, necesita mando]
	"move_forward": [true, true],
	"move_back": [true, true],
	"move_left": [true, true],
	"move_right": [true, true],
	"camera_left": [false, true],
	"camera_right": [false, true],
	"camera_up": [false, true],
	"camera_down": [false, true],
	"jump": [true, true],
	"sprint": [true, true],
	"interact": [true, true],
	"open_map": [true, true],
	"lantern": [true, true],
	"pause": [true, true],
	"journal": [true, true],
	"whistle": [true, true],
}

var _scene: Node
var _frames: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	_check_project()
	_check_input()
	var path := str(ProjectSettings.get_setting("application/run/main_scene"))
	var packed: PackedScene = load(path)
	if packed == null:
		_fail("No se pudo cargar la escena principal: %s" % path)
		_finish()
		return
	_scene = packed.instantiate()
	root.add_child(_scene)
	current_scene = _scene


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 60:
		_check_menu()
		# Despues del menu, la isla (sin cinematicas ni guardado automatico).
		_scene.queue_free()
		_scene = load("res://scenes/world/island.tscn").instantiate()
		_scene.cinematics_enabled = false
		_scene.autosave_enabled = false
		root.add_child(_scene)
		current_scene = _scene
	if _frames == 180:
		_check_running_scene()
		_finish()
	return false


## La escena inicial es el menu principal, con sus botones.
func _check_menu() -> void:
	var path := str(ProjectSettings.get_setting("application/run/main_scene"))
	_expect(path.ends_with("main_menu.tscn"), "La escena inicial es el menu principal")
	_expect(is_instance_valid(_scene) and _scene.is_inside_tree(), "El menu sigue activo despues de 60 cuadros")
	_expect(_scene.get("new_button") != null, "El menu tiene el boton de nueva partida")


func _check_project() -> void:
	_expect(ProjectSettings.get_setting("application/config/name") == "Veralta", "El proyecto se llama Veralta")
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	_expect(RegEx.create_from_string("^\\d+\\.\\d+\\.\\d+$").search(version) != null, "La version tiene formato X.Y.Z (%s)" % version)
	var features: PackedStringArray = ProjectSettings.get_setting("application/config/features")
	_expect(features.has("Forward Plus"), "El renderizador es Forward+")
	_expect(ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics", "La fisica 3D usa Jolt")
	_expect(FileAccess.file_exists("res://icon.png"), "El icono existe")


func _check_input() -> void:
	for action in REQUIRED_ACTIONS:
		if not InputMap.has_action(action):
			_fail("Falta la accion de control: %s" % action)
			continue
		var has_key := false
		var has_joy := false
		for ev in InputMap.action_get_events(action):
			if ev.device != -1:
				_fail("%s tiene un evento atado a un solo dispositivo (%d)" % [action, ev.device])
			if ev is InputEventKey:
				has_key = true
			elif ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				has_joy = true
		if REQUIRED_ACTIONS[action][0]:
			_expect(has_key, "%s tiene tecla" % action)
		if REQUIRED_ACTIONS[action][1]:
			_expect(has_joy, "%s tiene control de mando" % action)


func _check_running_scene() -> void:
	_expect(is_instance_valid(_scene) and _scene.is_inside_tree(), "La isla sigue activa")
	var label: Label = _scene.get_node_or_null("%VersionLabel")
	_expect(label != null, "La escena tiene la etiqueta de version")
	if label:
		var version := str(ProjectSettings.get_setting("application/config/version"))
		_expect(label.text.contains(version), "La etiqueta muestra la version %s" % version)
	_expect(_scene.get_node_or_null("Player") is Player, "La isla tiene a Lia")
	var camera := _scene.get_viewport().get_camera_3d()
	_expect(camera != null, "Hay una camara activa")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_fail(message)


func _fail(message: String) -> void:
	_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_scaffold: proyecto, controles y escena principal")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
