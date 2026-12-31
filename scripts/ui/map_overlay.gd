class_name MapOverlay
extends Control
## Capa de encima del mapa: nombres de zonas visitadas, puntos de referencia
## ya dibujados, marcadores del jugador, la flecha de Lia, la rosa de los
## vientos y el cursor del mando.

var screen: MapScreen

## Ids de puntos de referencia y zonas que se dibujaron en el ultimo cuadro
## (los usan las pruebas).
var drawn_landmarks: Array[String] = []
var drawn_zones: Array[String] = []
var drawn_targets: int = 0


func _draw() -> void:
	if screen == null or screen.map_data == null:
		return
	var s := size.x
	var font := get_theme_default_font()
	drawn_landmarks.clear()
	drawn_zones.clear()
	# Puntos de referencia ya dibujados en el mapa.
	for id in IslandData.LANDMARKS:
		var p: Vector2 = IslandData.LANDMARKS[id]
		if not screen.map_data.is_revealed(p.x, p.y):
			continue
		var kind: String = id.split("_")[0]
		MapGlyphs.landmark(self, kind, to_local_point(p), s * 0.011)
		drawn_landmarks.append(id)
	if screen.map_data.is_revealed(0.0, 480.0):
		MapGlyphs.landmark(self, "dock", to_local_point(Vector2(0.0, 480.0)), s * 0.011)
	# Nombres de las zonas que Lia ya visito.
	if screen.zone_tracker:
		for zone in IslandData.ZONES:
			if not screen.zone_tracker.visited.has(zone.id):
				continue
			var at := to_local_point(zone.center) + Vector2(0, -s * 0.03)
			_label(font, zone.name, at, int(clampf(s * 0.024, 11, 17)))
			drawn_zones.append(zone.id)
	# Objetivos de las misiones activas.
	drawn_targets = 0
	if screen.quest_targets.is_valid():
		for t in screen.quest_targets.call():
			var at := to_local_point(t)
			var pulse := 1.0 + 0.15 * sin(Time.get_ticks_msec() * 0.006)
			draw_arc(at, s * 0.02 * pulse, 0.0, TAU, 24, MapGlyphs.GOLD, 2.5, true)
			var d := s * 0.01
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0)]), MapGlyphs.GOLD)
			drawn_targets += 1
	# Marcadores del jugador.
	for m in screen.map_data.markers:
		MapGlyphs.marker(self, m.type, to_local_point(m.pos), s * 0.013)
	# Lia.
	if screen.player:
		var pp := screen.player.global_position
		var yaw := screen.player.model.rotation.y
		var dir := Vector2(-sin(yaw), -cos(yaw))
		MapGlyphs.player_arrow(self, to_local_point(Vector2(pp.x, pp.z)), dir, s * 0.016)
	MapGlyphs.compass(self, Vector2(s * 0.9, s * 0.1), s * 0.045, font)
	# Cursor del mando.
	if screen.gamepad_cursor_active:
		var c := screen.cursor_uv * s
		draw_arc(c, s * 0.018, 0.0, TAU, 18, MapGlyphs.INK, 2.0, true)
		draw_line(c + Vector2(-s * 0.03, 0), c + Vector2(s * 0.03, 0), MapGlyphs.INK, 1.5)
		draw_line(c + Vector2(0, -s * 0.03), c + Vector2(0, s * 0.03), MapGlyphs.INK, 1.5)


## Posicion del mundo (x, z) a pixeles dentro de esta capa.
func to_local_point(world: Vector2) -> Vector2:
	return MapData.world_to_uv(world.x, world.y) * size


func _label(font: Font, raw_text: String, at: Vector2, font_size: int) -> void:
	var text := tr(raw_text)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var pos := at - Vector2(width / 2.0, 0)
	# Contorno de papel para que el nombre se lea sobre las curvas de nivel.
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0.94, 0.89, 0.78, 0.9))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, MapGlyphs.INK)
