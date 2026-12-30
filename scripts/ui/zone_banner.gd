class_name ZoneBanner
extends Control
## Cartel que aparece arriba al centro con el nombre de una zona o un aviso
## corto, y se desvanece solo.

@export var hold_time: float = 2.6
@export var fade_time: float = 0.6

var _tween: Tween

@onready var _title: Label = $Box/Title
@onready var _subtitle: Label = $Box/Subtitle
@onready var _rule: ColorRect = $Box/Rule


func _ready() -> void:
	modulate.a = 0.0


func show_zone(zone: Dictionary, first_visit: bool) -> void:
	var subtitle: String = zone.get("subtitle", "")
	if first_visit:
		subtitle = "Nueva zona  ·  " + subtitle
	show_message(zone.get("name", ""), subtitle)


func show_message(title: String, subtitle: String = "") -> void:
	_title.text = title
	_subtitle.text = subtitle
	_subtitle.visible = subtitle != ""
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, fade_time * 0.6)
	_tween.tween_interval(hold_time)
	_tween.tween_property(self, "modulate:a", 0.0, fade_time)


## Verdadero mientras el cartel aparece, se mantiene o se desvanece.
func is_showing() -> bool:
	return modulate.a > 0.01 or (_tween != null and _tween.is_running())


func title_text() -> String:
	return _title.text
