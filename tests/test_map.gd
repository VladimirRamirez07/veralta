extends SceneTree

## Pruebas del mapa que se dibuja (se ejecutan en CI).
## Uso: godot --headless --path . --script res://tests/test_map.gd
##
## 1. MapData: dibujar alrededor de un punto, porcentaje solo sobre tierra,
##    conversion de coordenadas, limite de marcadores y guardar/cargar.
## 2. En la isla: el mapa se dibuja al caminar, la pantalla se abre y se cierra
##    con sus controles pausando el juego, los marcadores se ponen y se quitan,
##    y solo aparece lo que Lia ya dibujo o visito.

const ISLAND: String = "res://scenes/world/island.tscn"

var _failures: Array[String] = []
var _world: Node3D


func _initialize() -> void:
	_test_map_data()
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_run()


func _run() -> void:
	await _frames(10)
	await _test_exploring()
	await _test_map_screen()
	await _test_markers()
	await _test_overlay_visibility()
	_test_art()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _press_action(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


# --- MapData -------------------------------------------------------------------

func _test_map_data() -> void:
	var md := MapData.new()
	_expect(md.land_cells > 5000, "El mapa conoce la tierra firme (%d celdas)" % md.land_cells)
	_expect(md.explored_ratio() == 0.0, "El mapa empieza en blanco")
	var village: Vector2 = IslandData.LANDMARKS.plaza
	var added := md.reveal(village.x, village.y)
	_expect(added > 0, "Dibujar alrededor del pueblo agrega celdas")
	_expect(md.is_revealed(village.x, village.y), "El pueblo queda dibujado")
	_expect(md.is_revealed(village.x + MapData.REVEAL_RADIUS * 0.8, village.y), "Lo que esta dentro del radio queda dibujado")
	_expect(not md.is_revealed(village.x + MapData.REVEAL_RADIUS * 1.5, village.y), "Lo que esta fuera del radio sigue en blanco")
	_expect(md.reveal(village.x, village.y) == 0, "Dibujar otra vez lo mismo no agrega celdas")
	var land_before := md.revealed_land
	md.reveal(0.0, 585.0)
	_expect(md.revealed_land == land_before, "El mar dibujado no cuenta para el porcentaje explorado")
	_expect(md.is_revealed(0.0, 585.0), "El mar tambien se dibuja")
	var w := Vector2(123.0, -321.0)
	var back := MapData.uv_to_world(MapData.world_to_uv(w.x, w.y))
	_expect(back.distance_to(w) < 0.01, "Las coordenadas del mapa van y vuelven sin error")
	for k in MapData.MAX_MARKERS:
		md.add_marker(k % 4, Vector2(k * 10.0, 0.0))
	_expect(md.markers.size() == MapData.MAX_MARKERS, "Se pueden poner %d marcadores" % MapData.MAX_MARKERS)
	_expect(not md.add_marker(0, Vector2.ZERO), "No se pueden poner mas de %d marcadores" % MapData.MAX_MARKERS)
	_expect(md.remove_marker_near(Vector2(31.0, 2.0), 5.0), "Se quita el marcador mas cercano")
	_expect(md.markers.size() == MapData.MAX_MARKERS - 1, "Quitar deja un marcador menos")
	_expect(not md.remove_marker_near(Vector2(500.0, 500.0), 5.0), "Lejos de todo marcador no se quita nada")
	var copy := MapData.new()
	copy.from_dict(md.to_dict())
	_expect(copy.revealed == md.revealed, "Guardar y cargar conserva lo dibujado")
	_expect(copy.revealed_land == md.revealed_land, "Guardar y cargar conserva el porcentaje")
	_expect(copy.markers.size() == md.markers.size() and copy.markers[0].pos == md.markers[0].pos and copy.markers[0].type == md.markers[0].type, "Guardar y cargar conserva los marcadores")


# --- en la isla ------------------------------------------------------------------

func _test_exploring() -> void:
	var md: MapData = _world.map_data
	var spawn := IslandData.SPAWN
	_expect(md.is_revealed(spawn.x, spawn.z), "Al empezar ya esta dibujado alrededor de Lia")
	var before := md.explored_ratio()
	var player: Player = _world.player
	player.teleport(IslandData.ground_point(-200.0, 200.0) + Vector3.UP * 0.2, 0.0)
	# El mapa se dibuja cada 0.2 s de juego: se espera tiempo real, no cuadros.
	await create_timer(0.5).timeout
	_expect(md.is_revealed(-200.0, 200.0), "Al llegar a un lugar nuevo se dibuja en el mapa")
	_expect(md.explored_ratio() > before, "El porcentaje explorado sube al caminar")


func _test_map_screen() -> void:
	var screen: MapScreen = _world.map_screen
	var player: Player = _world.player
	_expect(not screen.visible and not screen.is_open, "El mapa empieza cerrado")
	_press_action("open_map")
	await _frames(3)
	_expect(screen.is_open and screen.visible, "M abre el mapa")
	_expect(paused, "Con el mapa abierto el juego esta en pausa")
	var start := player.global_position
	Input.action_press("move_forward")
	await _frames(20)
	Input.action_release("move_forward")
	_expect(player.global_position.distance_to(start) < 0.01, "Con el mapa abierto Lia no se mueve")
	_press_action("pause")
	await _frames(3)
	_expect(not screen.is_open and not paused, "Esc cierra el mapa y quita la pausa")
	_press_action("open_map")
	await _frames(3)
	_press_action("open_map")
	await _frames(3)
	_expect(not screen.is_open and not paused, "M otra vez cierra el mapa")


func _test_markers() -> void:
	var screen: MapScreen = _world.map_screen
	var md: MapData = _world.map_data
	screen.open()
	await _frames(2)
	var count := md.markers.size()
	screen.set_selected_type(MapData.MarkerType.DANGER)
	var uv := MapData.world_to_uv(-120.0, 80.0)
	_expect(screen.place_marker_at_uv(uv), "Se pone un marcador desde la pantalla del mapa")
	_expect(md.markers.size() == count + 1, "El marcador queda guardado")
	var placed: Dictionary = md.markers.back()
	_expect(placed.type == MapData.MarkerType.DANGER, "El marcador es del tipo elegido")
	_expect(placed.pos.distance_to(Vector2(-120.0, 80.0)) < 0.5, "El marcador queda donde se hizo clic")
	# Tecla 4 elige Punto de interes.
	var key := InputEventKey.new()
	key.physical_keycode = KEY_4
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	_expect(screen.selected_type == MapData.MarkerType.INTEREST, "La tecla 4 elige el tipo Punto de interes")
	_expect(screen.remove_marker_at_uv(MapData.world_to_uv(-115.0, 84.0)), "Clic derecho cerca de un marcador lo quita")
	_expect(md.markers.size() == count, "Quitar el marcador lo borra de los datos")
	screen.close()


func _test_overlay_visibility() -> void:
	var screen: MapScreen = _world.map_screen
	var md: MapData = _world.map_data
	var tracker: ZoneTracker = _world.zone_tracker
	var cascadas: Vector2 = IslandData.LANDMARKS.lookout_cascadas
	_expect(not md.is_revealed(cascadas.x, cascadas.y), "El mirador de las cascadas empieza sin dibujar")
	screen.open()
	await _frames(3)
	var overlay := screen.overlay()
	_expect(overlay.drawn_landmarks.has("plaza"), "La plaza del pueblo aparece en el mapa")
	_expect(not overlay.drawn_landmarks.has("lookout_cascadas"), "Un mirador sin dibujar no aparece en el mapa")
	_expect(overlay.drawn_zones.has("puerto_niebla"), "El nombre de Puerto Niebla aparece porque ya se visito")
	_expect(not overlay.drawn_zones.has("cascadas"), "El nombre de las cascadas no aparece sin visitarlas")
	md.reveal(cascadas.x, cascadas.y)
	tracker.visited["cascadas"] = true
	await _frames(3)
	_expect(overlay.drawn_landmarks.has("lookout_cascadas"), "Al dibujar el mirador aparece en el mapa")
	_expect(overlay.drawn_zones.has("cascadas"), "Al visitar las cascadas aparece su nombre")
	var mask: Image = screen._mask_image
	var cell := MapData.world_to_cell(cascadas.x, cascadas.y)
	_expect(mask.get_pixel(cell.x, cell.y).r > 0.9, "La mascara del mapa muestra lo recien dibujado")
	screen.close()


func _test_art() -> void:
	var screen: MapScreen = _world.map_screen
	var tex: Texture2D = screen._map_rect.texture
	_expect(tex != null and tex.get_width() == MapScreen.MAP_IMAGE_SIZE, "La imagen del mapa mide %d px" % MapScreen.MAP_IMAGE_SIZE)
	if tex:
		var img := tex.get_image()
		var sea := img.get_pixelv(Vector2i(8, 8))
		var village_uv := MapData.world_to_uv(-60.0, 380.0) * MapScreen.MAP_IMAGE_SIZE
		var land := img.get_pixelv(Vector2i(village_uv))
		_expect(sea.b > sea.r, "El mar se dibuja azulado")
		_expect(land.r > land.b, "La tierra se dibuja color papel")


func _finish() -> void:
	paused = false
	if _failures.is_empty():
		print("OK test_map: datos del mapa, exploracion, pantalla, marcadores y visibilidad")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
