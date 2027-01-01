extends SceneTree

## Pruebas del detalle del pueblo, los interiores y los puntos de referencia (en CI).
## Uso: godot --headless --path . --script res://tests/test_village.gd
##
## 1. Cada casa tiene su mesh detallado, vidrios, farol, humo y la misma caja
##    de colision de siempre; las puertas siguen libres.
## 2. Las ventanas se encienden al atardecer, se apagan de madrugada y
##    algunas vuelven al amanecer; cada casa a su hora.
## 3. Los faroles de las puertas y del muelle se encienden de noche; el humo
##    sale cuando hay fuego adentro.
## 4. Los interiores tienen muebles, ventanas con la luz del dia, fuego que
##    titila y lamparas mas fuertes de noche.
## 5. El muelle, el ferry, el faro, los miradores y los molinos tienen su
##    detalle; el muelle se pisa.

const ISLAND: String = "res://scenes/world/island.tscn"

var _world: Node3D
var _failures: Array[String] = []


func _initialize() -> void:
	_world = load(ISLAND).instantiate()
	_world.cinematics_enabled = false
	_world.autosave_enabled = false
	root.add_child(_world)
	current_scene = _world
	_run()


func _run() -> void:
	await _frames(10)
	_world.day_night.frozen = true
	_world.day_night.set_time(10.0)
	await _frames(2)
	_test_mesh_kit()
	_test_houses()
	await _test_doors_clear()
	await _test_window_schedule()
	await _test_lanterns_and_smoke()
	await _test_interiors()
	await _test_landmarks()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _seconds(t: float) -> void:
	var steps := int(t * Engine.physics_ticks_per_second)
	for i in steps:
		await physics_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _houses() -> Array[Node3D]:
	var list: Array[Node3D] = []
	var plaza: Node3D = _world.props.landmark_nodes.plaza
	for child in plaza.get_children():
		if child is Node3D and (child.name == "Posada" or child.name.begins_with("Casa")):
			list.append(child)
	return list


func _house_records() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for h in _world.props.village.houses:
		if h.has("inn"):
			list.append(h)
	return list


func _set_hour(hour: float) -> void:
	_world.day_night.set_time(hour)
	_world.props.village.refresh(true)
	await _frames(2)


# --- 0. MeshKit: todas las caras miran hacia afuera ---------------------------------

func _test_mesh_kit() -> void:
	var kit := MeshKit.new(1)
	kit.box(Transform3D(Basis(Vector3.UP, 0.4), Vector3(1, 2, 3)), Vector3(1, 2, 0.5), Color.RED)
	kit.cylinder(Transform3D(), 0.5, 0.4, 1.0, 10, Color.RED, MeshKit.WOOD, true)
	kit.cylinder(Transform3D(Basis(Vector3.BACK, 0.7), Vector3(3, 0, 0)), 0.5, 0.0, 1.0, 7, Color.RED)
	kit.gable(Transform3D(Basis(), Vector3(0, 0, 5)), Vector3(2, 1, 3), Color.RED)
	kit.ball(Vector3(0, 4, 0), 0.3, Color.RED)
	kit.ring(Transform3D(), 1.0, 0.1, 12, Color.RED)
	kit.quad(Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0), Color.RED)
	kit.panel(Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Color.RED)
	var mesh := kit.commit(StandardMaterial3D.new())
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var wrong := 0
	var i := 0
	while i + 2 < verts.size():
		var geo := (verts[i + 1] - verts[i]).cross(verts[i + 2] - verts[i])
		# En Godot la cara frontal va en sentido horario: la normal guardada
		# apunta al lado contrario del producto cruz en el orden emitido.
		if geo.length() > 1e-6 and geo.dot(normals[i]) > 0.0:
			wrong += 1
		i += 3
	_expect(wrong == 0, "Todas las caras de MeshKit miran hacia afuera (%d al reves)" % wrong)


# --- 1. las casas --------------------------------------------------------------------

func _test_houses() -> void:
	var houses := _houses()
	_expect(houses.size() == 11, "Siguen siendo 11 edificios (%d)" % houses.size())
	for house in houses:
		var body := house.get_node_or_null("Body") as MeshInstance3D
		_expect(body != null and body.mesh != null, "%s tiene su mesh" % house.name)
		if body and body.mesh:
			var verts: int = body.mesh.surface_get_array_len(0)
			_expect(verts > 6000, "%s tiene detalle (%d vertices)" % [house.name, verts])
			var mat := body.mesh.surface_get_material(0) as ShaderMaterial
			_expect(mat != null and mat.shader.resource_path == "res://shaders/props.gdshader", "%s usa el material de construcciones" % house.name)
		var windows := house.get_node_or_null("Windows") as MeshInstance3D
		_expect(windows != null and windows.mesh.get_surface_count() == 1, "%s tiene vidrios" % house.name)
		if windows:
			var wmat := windows.mesh.surface_get_material(0) as ShaderMaterial
			_expect(wmat != null and wmat.shader.resource_path == "res://shaders/window.gdshader", "Los vidrios de %s usan el shader de ventanas" % house.name)
		_expect(house.get_node_or_null("LanternGlass") != null and house.get_node_or_null("DoorLight") is OmniLight3D, "%s tiene farol en la puerta" % house.name)
		_expect(house.get_node_or_null("Smoke") is GPUParticles3D, "%s tiene humo de chimenea" % house.name)
		# La caja de colision de la casa es la de siempre.
		var col := house.get_node_or_null("Collision") as StaticBody3D
		_expect(col != null and col.get_child_count() >= 1, "%s tiene colision" % house.name)
		if col:
			var main := (col.get_child(0) as CollisionShape3D).shape as BoxShape3D
			var expected := Vector3(10, 6, 8) if house.name == "Posada" else Vector3(6, 4.2, 6.5)
			_expect(main != null and main.size.is_equal_approx(expected), "La caja de %s no cambia de tamaño" % house.name)
	var posada: Node = _world.props.landmark_nodes.plaza.get_node_or_null("Posada")
	var detail := _world.props.landmark_nodes.plaza.get_node_or_null("VillageDetails") as MeshInstance3D
	_expect(detail != null and detail.mesh.surface_get_array_len(0) > 3000, "El pueblo tiene puesto de mercado, carreta, tendederos y huertas")
	_expect(posada != null, "La posada existe")


## Las puertas (donde esperan los vecinos y se entra a los interiores) siguen libres.
func _test_doors_clear() -> void:
	await _frames(1)
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var blocked: Array[String] = []
	var anchors: Dictionary = _world.villagers.anchors
	for key in anchors:
		if not (key as String).ends_with("_door") or key == "lighthouse_door" or key == "windmill_door":
			continue
		var p: Vector3 = anchors[key]
		query.transform = Transform3D(Basis(), p + Vector3(0, 1.05, 0))
		var hits := space.intersect_shape(query, 8)
		for hit in hits:
			var c: Object = hit.collider
			if c is StaticBody3D and (c as Node).get_parent() and ((c as Node).get_parent().name.begins_with("Casa") or (c as Node).get_parent().name == "Posada" or (c as Node).name == "DetailCollision"):
				blocked.append(key)
	_expect(blocked.is_empty(), "Nada tapa las puertas de las casas (%s)" % ", ".join(blocked))


# --- 2. horario de las ventanas ---------------------------------------------------------

func _lit_houses() -> int:
	var n := 0
	for h in _house_records():
		if h.lit > 0.5:
			n += 1
	return n


func _test_window_schedule() -> void:
	await _set_hour(12.0)
	_expect(_lit_houses() == 0, "A mediodia no hay ventanas encendidas (%d)" % _lit_houses())
	await _set_hour(20.5)
	var evening := _lit_houses()
	_expect(evening >= 9, "A las 20:30 casi todas las casas tienen luz (%d)" % evening)
	var posada_windows := _world.props.landmark_nodes.plaza.get_node("Posada/Windows") as GeometryInstance3D
	_expect(is_equal_approx(float(posada_windows.get_instance_shader_parameter("lit")), 1.0), "El vidrio de la posada brilla de noche")
	await _set_hour(3.0)
	_expect(_lit_houses() == 0, "De madrugada todos duermen (%d)" % _lit_houses())
	await _set_hour(5.9)
	var dawn := _lit_houses()
	_expect(dawn >= 2 and dawn <= 9, "Al amanecer se levantan algunos (%d)" % dawn)
	# Cada casa tiene su hora: no se encienden todas juntas.
	var ons := {}
	for h in _house_records():
		ons[snappedf(h.on, 0.1)] = true
	_expect(ons.size() >= 6, "Las casas encienden a horas distintas (%d horarios)" % ons.size())
	# El fundido es gradual.
	await _set_hour(12.0)
	_world.day_night.set_time(20.5)
	await _frames(3)
	var mid: float = _house_records()[0].lit
	_expect(mid > 0.0 and mid < 1.0, "Las ventanas se encienden con un fundido (%.2f)" % mid)


# --- 3. faroles y humo ------------------------------------------------------------------

func _test_lanterns_and_smoke() -> void:
	var village: VillageLife = _world.props.village
	await _set_hour(12.0)
	var any_lit := false
	for h in _house_records():
		if (h.light as OmniLight3D).visible:
			any_lit = true
	_expect(not any_lit, "De dia los faroles de las puertas estan apagados")
	for light in village.night_lights:
		_expect(not light.visible, "De dia los faroles del muelle estan apagados")
	var inn: Dictionary = {}
	var other: Dictionary = {}
	for h in _house_records():
		if h.inn:
			inn = h
		elif other.is_empty():
			other = h
	_expect((inn.smoke as GPUParticles3D).emitting, "La chimenea de la posada humea de dia (cocina)")
	_expect(not (other.smoke as GPUParticles3D).emitting, "Las otras chimeneas no humean a mediodia")
	await _set_hour(21.0)
	var all_lit := true
	for h in _house_records():
		if not (h.light as OmniLight3D).visible:
			all_lit = false
	_expect(all_lit, "De noche todos los faroles de las puertas alumbran")
	_expect(village.night_lights.size() >= 2, "El muelle tiene faroles (%d)" % village.night_lights.size())
	for light in village.night_lights:
		_expect(light.visible, "De noche los faroles del muelle alumbran")
	_expect(WorldMaterials.lantern_glass().emission_energy_multiplier > 2.0, "El vidrio de los faroles brilla de noche")
	if other.lit > 0.5:
		_expect((other.smoke as GPUParticles3D).emitting, "Con la luz prendida la chimenea humea")


# --- 4. interiores --------------------------------------------------------------------

func _test_interiors() -> void:
	var interiors: Interiors = _world.interiors
	for id in Interiors.ROOMS:
		var room := interiors.get_node_or_null(id.to_pascal_case() + "Room") as Node3D
		_expect(room != null, "Existe el cuarto %s" % id)
		if room == null:
			continue
		var furniture := room.get_node_or_null("Furniture") as MeshInstance3D
		_expect(furniture != null and furniture.mesh.surface_get_array_len(0) > 15000, "El cuarto %s esta amueblado" % id)
		_expect(room.get_node_or_null("WindowGlass") != null, "El cuarto %s tiene ventanas" % id)
		_expect(room.get_node_or_null("CandleFlames") != null, "El cuarto %s tiene velas o faroles" % id)
		var prompts: Array[String] = []
		for child in room.get_children():
			if child is Interactable:
				prompts.append((child as Interactable).prompt)
		var needed := {"posada": "Dormir hasta la mañana", "taller": "Leer la libreta de Elías", "faro": "Subir a la linterna"}
		_expect(prompts.has("Salir") and prompts.has(needed[id]), "El cuarto %s conserva sus usos (%s)" % [id, ", ".join(prompts)])
		var lights: Dictionary = interiors.room_lights[id]
		_expect(lights.sun.size() >= 2, "Por las ventanas de %s entra luz" % id)
		_expect(lights.lamps.size() + lights.flicker.size() >= 2, "El cuarto %s tiene lamparas" % id)
	var posada := interiors.get_node("PosadaRoom")
	_expect(posada.get_node_or_null("Fire") != null and posada.get_node_or_null("FireLight") is OmniLight3D, "La posada tiene fuego en la chimenea")
	# Adentro, la luz cambia con la hora.
	_world.day_night.set_time(12.0)
	await interiors.enter("posada")
	await create_timer(0.8).timeout
	_expect(interiors.current == "posada", "Se entra a la posada")
	var sun: SpotLight3D = interiors.room_lights.posada.sun[0]
	var day_sun := sun.light_energy
	var win_mat := (posada.get_node("WindowGlass") as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
	var day_glow := win_mat.emission_energy_multiplier
	var lamp_entry: Array = interiors.room_lights.posada.lamps[0]
	var day_lamp: float = (lamp_entry[0] as Light3D).light_energy
	var fire: OmniLight3D = posada.get_node("FireLight")
	var seen := {}
	for i in 12:
		await process_frame
		seen[snappedf(fire.light_energy, 0.01)] = true
	_expect(seen.size() >= 3, "El fuego titila (%d valores)" % seen.size())
	_world.day_night.set_time(22.0)
	await _frames(3)
	_expect(sun.light_energy < day_sun * 0.3, "De noche no entra sol por la ventana (%.2f vs %.2f)" % [sun.light_energy, day_sun])
	_expect(win_mat.emission_energy_multiplier < day_glow, "De noche la ventana se ve oscura")
	_expect((lamp_entry[0] as Light3D).light_energy > day_lamp * 1.3, "De noche el farol alumbra mas")
	# Caminar un poco adentro: los muebles tienen colision y el piso aguanta.
	var player: Player = _world.player
	var room_c := interiors.room_center("posada")
	player.teleport(room_c + Vector3(0.0, 0.1, 2.6), PI)
	await _seconds(0.6)
	_expect(player.is_on_floor(), "Adentro de la posada se pisa firme")
	await interiors.exit()
	await create_timer(0.8).timeout
	_world.day_night.set_time(10.0)


# --- 5. puntos de referencia ---------------------------------------------------------

func _test_landmarks() -> void:
	var props: IslandProps = _world.props
	var dock: Node3D = props.landmark_nodes.dock
	var dock_mesh := dock.get_node_or_null("DockMesh") as MeshInstance3D
	_expect(dock_mesh != null and dock_mesh.mesh.surface_get_array_len(0) > 8000, "El muelle tiene tablas, pilotes y carga")
	var ferry := dock.get_node_or_null("Ferry") as Node3D
	_expect(ferry != null and ferry.get_node_or_null("FerryMesh") != null, "El ferry tiene casco y cabina")
	_expect(ferry != null and ferry.get_node_or_null("Smoke") is GPUParticles3D, "El ferry tiene chimenea con humo")
	var lh: Node3D = props.landmark_nodes.lighthouse
	_expect(lh.get_node_or_null("Detail") != null and lh.get_node_or_null("Windows") != null, "El faro tiene puerta, franjas y ventanitas")
	for id in ["lookout_bosque", "lookout_cascadas", "lookout_costa"]:
		_expect((props.landmark_nodes[id] as Node3D).get_node_or_null("Detail") != null, "El mirador %s tiene almenas y brasero" % id)
	for id in ["windmill_1", "windmill_2", "windmill_3"]:
		var wm: Node3D = props.landmark_nodes[id]
		_expect(wm.get_node_or_null("Blades/BladesMesh") != null, "Las aspas de %s tienen velas" % id)
	for id in ["wreck_1", "wreck_2"]:
		_expect((props.landmark_nodes[id] as Node3D).get_node_or_null("Detail") != null, "El barco %s tiene costillas y tablas" % id)
	# Las aspas siguen girando.
	var blades: Node3D = (props.landmark_nodes.windmill_1 as Node3D).get_node("Blades")
	var r0 := blades.rotation.z
	await _frames(5)
	_expect(absf(blades.rotation.z - r0) > 0.0001, "Las aspas giran")
	# El muelle se pisa.
	var player: Player = _world.player
	player.teleport(Vector3(0.0, 3.0, 480.0), 0.0)
	await _seconds(1.0)
	_expect(player.is_on_floor() and absf(player.global_position.y - 2.15) < 0.25, "Lia camina sobre las tablas del muelle (%.2f)" % player.global_position.y)


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_village: casas, ventanas, faroles, humo, interiores y puntos de referencia")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
