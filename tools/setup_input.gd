extends SceneTree
## Escribe el mapa de controles en project.godot.
## Uso: godot --headless --path . --script res://tools/setup_input.gd
## Es idempotente: reemplaza las acciones definidas aqui y deja las demas.
## device = -1 hace que cada evento responda a cualquier teclado o mando.

const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"interact": [KEY_E],
	"open_map": [KEY_M, KEY_TAB],
	"lantern": [KEY_F],
	"pause": [KEY_ESCAPE],
	"journal": [KEY_J],
	"whistle": [KEY_V],
}

const JOY_BUTTONS := {
	"jump": [JOY_BUTTON_A],
	"sprint": [JOY_BUTTON_LEFT_STICK],
	"interact": [JOY_BUTTON_X],
	"open_map": [JOY_BUTTON_BACK],
	"lantern": [JOY_BUTTON_Y],
	"pause": [JOY_BUTTON_START],
	"journal": [JOY_BUTTON_RIGHT_SHOULDER],
	"whistle": [JOY_BUTTON_DPAD_UP],
}

# accion: [eje, direccion]
const JOY_AXES := {
	"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
	"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	"move_left": [JOY_AXIS_LEFT_X, -1.0],
	"move_right": [JOY_AXIS_LEFT_X, 1.0],
	"camera_left": [JOY_AXIS_RIGHT_X, -1.0],
	"camera_right": [JOY_AXIS_RIGHT_X, 1.0],
	"camera_up": [JOY_AXIS_RIGHT_Y, -1.0],
	"camera_down": [JOY_AXIS_RIGHT_Y, 1.0],
}


func _initialize() -> void:
	var actions: Array = []
	for a in KEYS.keys() + JOY_AXES.keys():
		if not actions.has(a):
			actions.append(a)
	for action in actions:
		var events: Array = []
		for key in KEYS.get(action, []):
			var ev := InputEventKey.new()
			ev.device = -1
			ev.physical_keycode = key
			events.append(ev)
		for button in JOY_BUTTONS.get(action, []):
			var jb := InputEventJoypadButton.new()
			jb.device = -1
			jb.button_index = button
			events.append(jb)
		if JOY_AXES.has(action):
			var ja := InputEventJoypadMotion.new()
			ja.device = -1
			ja.axis = JOY_AXES[action][0]
			ja.axis_value = JOY_AXES[action][1]
			events.append(ja)
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": events})
	var err := ProjectSettings.save()
	print("Controles escritos: %d acciones (error %d)" % [actions.size(), err])
	quit(err)
