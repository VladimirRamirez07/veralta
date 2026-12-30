class_name MapGlyphs
extends RefCounted
## Simbolos dibujados a mano para el mapa: marcadores del jugador, puntos de
## referencia, la flecha de Lia y la rosa de los vientos. Todos se dibujan con
## las funciones de dibujo de un CanvasItem, sin imagenes.

const INK := Color(0.3, 0.22, 0.15)
const RED := Color(0.7, 0.2, 0.16)
const GOLD := Color(0.78, 0.55, 0.12)
const BLUE := Color(0.2, 0.42, 0.6)

const MARKER_COLORS := {
	MapData.MarkerType.TREASURE: RED,
	MapData.MarkerType.QUEST: GOLD,
	MapData.MarkerType.DANGER: RED,
	MapData.MarkerType.INTEREST: BLUE,
}


static func marker(ci: CanvasItem, type: int, at: Vector2, s: float) -> void:
	var color: Color = MARKER_COLORS.get(type, INK)
	match type:
		MapData.MarkerType.TREASURE:
			ci.draw_line(at + Vector2(-s, -s), at + Vector2(s, s), color, s * 0.45, true)
			ci.draw_line(at + Vector2(-s, s), at + Vector2(s, -s), color, s * 0.45, true)
		MapData.MarkerType.QUEST:
			ci.draw_circle(at, s * 1.05, Color(color, 0.25))
			ci.draw_line(at + Vector2(0, -s * 0.75), at + Vector2(0, s * 0.2), color, s * 0.38, true)
			ci.draw_circle(at + Vector2(0, s * 0.62), s * 0.2, color)
		MapData.MarkerType.DANGER:
			var tri := PackedVector2Array([at + Vector2(0, -s * 1.05), at + Vector2(s, s * 0.8), at + Vector2(-s, s * 0.8)])
			ci.draw_colored_polygon(tri, Color(color, 0.3))
			tri.append(tri[0])
			ci.draw_polyline(tri, color, s * 0.25, true)
		MapData.MarkerType.INTEREST:
			ci.draw_arc(at, s * 0.9, 0.0, TAU, 20, color, s * 0.28, true)
			ci.draw_circle(at, s * 0.3, color)


## Punto de referencia por tipo (la parte del id antes del guion bajo).
static func landmark(ci: CanvasItem, kind: String, at: Vector2, s: float) -> void:
	match kind:
		"lookout":
			ci.draw_rect(Rect2(at + Vector2(-s * 0.35, -s), Vector2(s * 0.7, s * 1.6)), INK, false, s * 0.22)
			ci.draw_line(at + Vector2(-s * 0.6, -s), at + Vector2(s * 0.6, -s), INK, s * 0.3)
		"lighthouse":
			ci.draw_colored_polygon(PackedVector2Array([at + Vector2(-s * 0.4, s * 0.7), at + Vector2(s * 0.4, s * 0.7), at + Vector2(s * 0.22, -s * 0.7), at + Vector2(-s * 0.22, -s * 0.7)]), INK)
			ci.draw_circle(at + Vector2(0, -s * 0.95), s * 0.25, GOLD)
		"windmill":
			ci.draw_line(at + Vector2(-s, -s), at + Vector2(s, s), INK, s * 0.2, true)
			ci.draw_line(at + Vector2(-s, s), at + Vector2(s, -s), INK, s * 0.2, true)
			ci.draw_circle(at, s * 0.25, INK)
		"heart":
			ci.draw_arc(at, s, 0.0, TAU, 16, INK, s * 0.2, true)
			ci.draw_circle(at, s * 0.35, GOLD)
		"wreck":
			ci.draw_arc(at + Vector2(0, -s * 0.2), s, 0.2, PI - 0.2, 10, INK, s * 0.25, true)
			ci.draw_line(at + Vector2(0, -s * 0.2), at + Vector2(s * 0.2, -s * 1.1), INK, s * 0.18)
		"dock":
			ci.draw_line(at + Vector2(0, -s), at + Vector2(0, s), INK, s * 0.4)
		"plaza":
			ci.draw_arc(at, s * 0.8, 0.0, TAU, 14, INK, s * 0.2, true)


## Flecha de Lia apuntando hacia dir (vector en el plano del mapa).
static func player_arrow(ci: CanvasItem, at: Vector2, dir: Vector2, s: float) -> void:
	var f := dir.normalized() if dir.length() > 0.001 else Vector2.UP
	var side := Vector2(-f.y, f.x)
	var pts := PackedVector2Array([at + f * s * 1.3, at - f * s * 0.8 + side * s * 0.85, at - f * s * 0.35, at - f * s * 0.8 - side * s * 0.85])
	ci.draw_colored_polygon(pts, RED)
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(0.18, 0.08, 0.06), s * 0.18, true)


static func compass(ci: CanvasItem, at: Vector2, s: float, font: Font) -> void:
	ci.draw_arc(at, s, 0.0, TAU, 24, Color(INK, 0.6), 1.5, true)
	var north := PackedVector2Array([at + Vector2(0, -s * 0.95), at + Vector2(s * 0.22, 0), at + Vector2(-s * 0.22, 0)])
	ci.draw_colored_polygon(north, INK)
	var south := PackedVector2Array([at + Vector2(0, s * 0.95), at + Vector2(s * 0.22, 0), at + Vector2(-s * 0.22, 0)])
	ci.draw_colored_polygon(south, Color(INK, 0.35))
	ci.draw_string(font, at + Vector2(-5, -s - 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
