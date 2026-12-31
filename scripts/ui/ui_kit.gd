class_name UiKit
extends RefCounted
## Estilo comun de los menus: la libreta de una cartografa. Cuero oscuro,
## papel, tinta y un dorado para lo que esta elegido. Los titulos usan una
## fuente con serifa del sistema (Georgia en Windows).

const LEATHER := Color(0.17, 0.13, 0.1)
const LEATHER_LIGHT := Color(0.24, 0.18, 0.13)
const LEATHER_EDGE := Color(0.36, 0.27, 0.19)
const PAPER := Color(0.94, 0.89, 0.78)
const PAPER_DARK := Color(0.86, 0.79, 0.65)
const INK := Color(0.28, 0.2, 0.14)
const INK_SOFT := Color(0.45, 0.36, 0.27)
const GOLD := Color(0.86, 0.64, 0.28)
const MUTED := Color(0.94, 0.89, 0.78, 0.45)

static var _serif: SystemFont


static func serif() -> Font:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Book Antiqua", "DejaVu Serif", "Liberation Serif", "serif"])
		_serif.font_weight = 600
	return _serif


static func label(text: String, size: int, color: Color, use_serif: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if use_serif:
		l.add_theme_font_override("font", serif())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func leather_style(radius: int = 6, margin: int = 24) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = LEATHER
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	s.border_color = LEATHER_EDGE
	s.set_border_width_all(2)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 18
	return s


static func paper_style(margin: int = 18) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = PAPER
	s.set_corner_radius_all(4)
	s.set_content_margin_all(margin)
	return s


## Una linea fina de separacion.
static func rule(color: Color = Color(PAPER, 0.18)) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func spacer(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Da foco al primer boton habilitado de un contenedor.
static func focus_first(container: Node) -> void:
	for child in container.get_children():
		if child is BaseButton and not (child as BaseButton).disabled and (child as Control).visible:
			(child as Control).grab_focus()
			return
