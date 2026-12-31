extends SceneTree

## Pruebas de la isla (se ejecutan en CI).
## Uso: godot --headless --path . --script res://tests/test_island.gd
##
## 1. El terreno se arma completo, es determinista y su colision coincide con
##    la altura calculada.
## 2. Cada zona y cada punto de referencia esta en tierra firme.
## 3. Desde el pueblo se llega caminando a todas las zonas y puntos de
##    referencia, sin pendientes de mas de 40 grados (busqueda sobre la grilla).
## 4. Los arboles respetan sus reglas y las piezas del mundo existen.
## 5. Lia camina sobre el terreno y el muelle, las zonas se anuncian al entrar
##    y la corriente la devuelve a la orilla si se mete al mar.

const ISLAND: String = "res://scenes/world/island.tscn"
const MAX_WALK_SLOPE_DEG: float = 40.0

var _world: Node3D
var _player: Player
var _terrain: IslandTerrain
var _props: IslandProps
var _failures: Array[String] = []
var _zone_events: Array = []
var _returns: int = 0


func _initialize() -> void:
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_player = _world.get_node("Player")
	_terrain = _world.get_node("Terrain")
	_props = _world.get_node("Props")
	_world.get_node("ZoneTracker").zone_entered.connect(func(zone: Dictionary, first: bool) -> void: _zone_events.append([zone.id, first]))
	_world.get_node("OceanGuard").returned_to_shore.connect(func() -> void: _returns += 1)
	_run()


func _run() -> void:
	await _frames(10)
	_test_terrain()
	await _test_collision_matches_height()
	_test_zones_and_landmarks()
	_test_walkable_paths()
	_test_props()
	await _test_player_on_terrain()
	await _test_zone_announcements()
	await _test_ocean_guard()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_terrain() -> void:
	var expected := int(ceil(float(_terrain.cells) / IslandTerrain.CHUNK_CELLS))
	_expect(_terrain.get_child_count() == expected * expected, "El terreno tiene %d bloques (tiene %d)" % [expected * expected, _terrain.get_child_count()])
	for chunk in _terrain.get_children():
		var shape: CollisionShape3D = chunk.get_child(1)
		if shape == null or (shape.shape as ConcavePolygonShape3D).get_faces().is_empty():
			_failures.append("El bloque %s no tiene colision" % chunk.name)
			break
	_expect(IslandData.height_at(123.4, -56.7) == IslandData.height_at(123.4, -56.7), "La altura es determinista")
	var peak := IslandData.height_at(IslandData.PEAK_CENTER.x, IslandData.PEAK_CENTER.y)
	_expect(peak > 100.0 and peak < 125.0, "El pico mide entre 100 y 125 m (mide %.1f)" % peak)
	_expect(IslandData.height_at(0.0, 590.0) < IslandData.SEA_LEVEL - 5.0, "Fuera de la costa hay mar profundo")


func _test_collision_matches_height() -> void:
	await _frames(2)
	var space := _world.get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worst := 0.0
	for i in 60:
		var x := rng.randf_range(-450.0, 450.0)
		var z := rng.randf_range(-450.0, 450.0)
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 300, z), Vector3(x, -50, z), 1)
		query.exclude = [_props.get_node("TreeColliders").get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			_failures.append("Un rayo hacia abajo en (%.0f, %.0f) no toco el terreno" % [x, z])
			return
		# La malla interpola entre vertices de la grilla, asi que se compara con tolerancia.
		var diff := absf(hit.position.y - IslandData.height_at(x, z))
		if hit.collider.get_parent() == _terrain:
			worst = maxf(worst, diff)
	_expect(worst < 1.5, "La colision del terreno sigue la altura calculada (diferencia maxima %.2f m)" % worst)


func _test_zones_and_landmarks() -> void:
	for zone in IslandData.ZONES:
		var c: Vector2 = zone.center
		var h := IslandData.height_at(c.x, c.y)
		_expect(h > IslandData.SEA_LEVEL + 1.5, "El centro de %s esta en tierra (%.1f m)" % [zone.name, h])
		_expect(IslandData.zone_at(c.x, c.y).get("id", "") == zone.id, "El centro de %s pertenece a su zona" % zone.name)
	for id in IslandData.LANDMARKS:
		var p: Vector2 = IslandData.LANDMARKS[id]
		var h := IslandData.height_at(p.x, p.y)
		var on_land := h > IslandData.SEA_LEVEL - 1.0 if id.begins_with("wreck") else h > IslandData.SEA_LEVEL + 1.0
		_expect(on_land, "El punto %s esta en tierra (%.1f m)" % [id, h])
		if not id.begins_with("wreck"):
			_expect(IslandData.slope_deg(p.x, p.y) < 20.0, "El punto %s esta en terreno plano" % id)


## Busqueda en anchura sobre la grilla del terreno: dos vertices vecinos se
## conectan si ambos estan en tierra seca y la pendiente entre ellos es caminable.
func _test_walkable_paths() -> void:
	var n := _terrain.cells + 1
	var max_rise := tan(deg_to_rad(MAX_WALK_SLOPE_DEG))
	var start := _cell_of(IslandData.SPAWN.x, IslandData.SPAWN.z)
	var seen := PackedByteArray()
	seen.resize(n * n)
	var queue: Array[Vector2i] = [start]
	seen[start.y * n + start.x] = 1
	var head := 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var h0 := _terrain.grid_height(cur.x, cur.y)
		for d in dirs:
			var nx := cur.x + d.x
			var ny := cur.y + d.y
			if nx < 0 or ny < 0 or nx >= n or ny >= n or seen[ny * n + nx] == 1:
				continue
			if not _is_dry(nx, ny):
				continue
			var dist := IslandData.CELL * (1.41421 if d.x != 0 and d.y != 0 else 1.0)
			if absf(_terrain.grid_height(nx, ny) - h0) / dist > max_rise:
				continue
			seen[ny * n + nx] = 1
			queue.append(Vector2i(nx, ny))
	var targets := {}
	for zone in IslandData.ZONES:
		targets[zone.name] = zone.center
	for id in IslandData.LANDMARKS:
		if not id.begins_with("wreck"):
			targets[id] = IslandData.LANDMARKS[id]
	for target_name in targets:
		var p: Vector2 = targets[target_name]
		_expect(_reached_near(seen, n, _cell_of(p.x, p.y), 3), "Se llega caminando desde el pueblo a %s" % target_name)


func _cell_of(x: float, z: float) -> Vector2i:
	var half := IslandData.SIZE / 2.0
	return Vector2i(roundi((x + half) / IslandData.CELL), roundi((z + half) / IslandData.CELL))


func _is_dry(i: int, j: int) -> bool:
	var p := _terrain.grid_to_world(i, j)
	if p.y < IslandData.SEA_LEVEL + 0.3:
		return false
	if Vector2(p.x, p.z).distance_to(IslandData.POND_CENTER) < IslandData.POND_RADIUS + 6.0 and p.y < IslandData.POND_LEVEL:
		return false
	return true


func _reached_near(seen: PackedByteArray, n: int, cell: Vector2i, radius: int) -> bool:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var x := cell.x + dx
			var y := cell.y + dy
			if x >= 0 and y >= 0 and x < n and y < n and seen[y * n + x] == 1:
				return true
	return false


func _test_props() -> void:
	_expect(_props.tree_positions.size() > 800, "La isla tiene mas de 800 arboles (tiene %d)" % _props.tree_positions.size())
	var bad := 0
	for t in _props.tree_positions:
		if t.y < 2.6 or IslandData.slope_deg(t.x, t.z) > IslandProps.TREE_MAX_SLOPE + 0.5:
			bad += 1
	_expect(bad == 0, "Ningun arbol esta en la arena o en una pendiente fuerte (%d mal puestos)" % bad)
	_expect(_props.get_node("TreeColliders").get_child_count() == _props.tree_positions.size(), "Cada arbol tiene colision en el tronco")
	var plaza: Node3D = _props.landmark_nodes.get("plaza")
	_expect(plaza != null and plaza.get_node_or_null("Posada") != null, "El pueblo tiene la posada")
	var houses := 0
	if plaza:
		for child in plaza.get_children():
			if child.name.begins_with("Casa") or child.name == "Posada":
				houses += 1
	_expect(houses == 11, "El pueblo tiene 11 edificios (tiene %d)" % houses)
	for id in ["dock", "lighthouse", "lookout_bosque", "lookout_cascadas", "lookout_costa", "windmill_1", "windmill_2", "windmill_3", "heart", "wreck_1", "wreck_2"]:
		_expect(_props.landmark_nodes.has(id), "Existe la pieza %s" % id)


func _test_player_on_terrain() -> void:
	await _frames(30)
	_expect(_player.is_on_floor(), "Lia aparece de pie en el pueblo")
	var start := _player.global_position
	Input.action_press("move_forward")
	await _frames(120)
	Input.action_release("move_forward")
	await _frames(10)
	_expect(_player.is_on_floor(), "Lia sigue sobre el terreno despues de caminar")
	_expect(start.distance_to(_player.global_position) > 6.0, "Lia avanza sobre el terreno")
	_player.teleport(Vector3(0, 3.0, 490), 0.0)
	await _frames(40)
	_expect(_player.is_on_floor() and absf(_player.global_position.y - 2.15) < 0.2, "Se puede caminar sobre el muelle (y=%.2f)" % _player.global_position.y)


func _test_zone_announcements() -> void:
	var tracker: ZoneTracker = _world.get_node("ZoneTracker")
	var banner: ZoneBanner = _world.get_node("%ZoneBanner")
	for zone in IslandData.ZONES:
		var c: Vector2 = zone.center
		var events_before := _zone_events.size()
		_player.teleport(IslandData.ground_point(c.x, c.y) + Vector3.UP * 0.5, 0.0)
		await _frames(3)
		tracker.check_now()
		_expect(tracker.current_zone_id == zone.id, "Al llegar al centro de %s la zona actual cambia" % zone.name)
		# Lia empieza en el pueblo: ahi no hay cambio de zona que anunciar.
		if _zone_events.size() > events_before:
			_expect(banner.title_text() == zone.name and banner.is_showing(), "El cartel muestra %s" % zone.name)
	_expect(tracker.visited.size() == IslandData.ZONES.size(), "Todas las zonas quedan visitadas")
	var firsts := 0
	for e in _zone_events:
		if e[1]:
			firsts += 1
	_expect(firsts == IslandData.ZONES.size(), "Cada zona se anuncia como nueva una sola vez (%d)" % firsts)
	# Volver a una zona ya visitada no la anuncia como nueva.
	var village: Vector2 = IslandData.ZONES[0].center
	_player.teleport(IslandData.ground_point(village.x, village.y) + Vector3.UP * 0.5, 0.0)
	await _frames(3)
	tracker.check_now()
	_expect(_zone_events.back()[0] == "puerto_niebla" and not _zone_events.back()[1], "Volver al pueblo no lo anuncia como nuevo")


func _test_ocean_guard() -> void:
	var safe := IslandData.ground_point(0.0, 430.0) + Vector3.UP * 0.2
	_player.teleport(safe, 0.0)
	await _frames(20)
	var returns_before := _returns
	_player.teleport(Vector3(0.0, -1.0, 596.0), 0.0)
	await _frames(10)
	_expect(_returns == returns_before + 1, "La corriente devuelve a Lia cuando nada demasiado lejos")
	await _frames(30)
	var p := _player.global_position
	_expect(p.y > IslandData.SEA_LEVEL + 0.5 and _player.is_on_floor(), "Despues de la corriente Lia queda de pie en tierra (%s)" % str(p))


func _finish() -> void:
	Input.action_release("move_forward")
	if _failures.is_empty():
		print("OK test_island: terreno, zonas, caminos, objetos y limites")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
