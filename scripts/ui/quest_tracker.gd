class_name QuestTracker
extends Control
## Arriba a la derecha: la mision que se esta siguiendo y su objetivo actual.

const PAPER := Color(1.0, 0.97, 0.9)
const GOLD := Color(1.0, 0.8, 0.42)

var quests: QuestLog

var _title: Label
var _objective: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -380.0
	offset_top = 20.0
	offset_right = -24.0
	offset_bottom = 110.0
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 3)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_title = _label(16, GOLD)
	column.add_child(_title)
	_objective = _label(15, PAPER)
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_objective)


func setup(log_ref: QuestLog) -> void:
	quests = log_ref
	quests.changed.connect(refresh)
	refresh()


func refresh() -> void:
	if quests == null or quests.tracked == "" or not quests.is_active(quests.tracked):
		visible = false
		return
	visible = true
	var def: Dictionary = QuestLog.definitions()[quests.tracked]
	var obj := quests.current_objective(quests.tracked)
	_title.text = def.title
	var text: String = obj.get("text", "")
	var prog := quests.objective_progress(obj)
	if not prog.is_empty():
		text += "  (%d/%d)" % [prog[0], prog[1]]
	_objective.text = text


func objective_text() -> String:
	return _objective.text


func _label(font_size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", font_size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
