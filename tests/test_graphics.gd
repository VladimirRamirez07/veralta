extends SceneTree

## Pruebas del mundo visual de la Fase 10A (en CI).
## Uso: godot --headless --path . --script res://tests/test_graphics.gd
##
## 1. El cielo es el shader propio y sigue al reloj: sol, luna, noche y fase.
## 2. El mar y la poza usan el shader de agua con sus ajustes.
## 3. Terreno, arboles y arbustos usan sus shaders, con variantes y tonos;
##    las rocas no se mecen.
## 4. La altura exacta de la malla coincide con la colision del suelo.
## 5. Las cascadas nacen en la meseta, siguen el relieve y caen en la poza.
## 6. La hierba crece cerca de Lia, sobre el suelo y fuera del agua, sigue a
##    Lia al moverse y responde a la calidad grafica.
## 7. La calidad grafica prende y apaga oclusion, rebote de luz y resplandor.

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
	Game.settings().quality = 2
	_world.apply_quality()
	_test_sky()
	_test_water()
	_test_materials()
	await _test_surface_height()
	_test_waterfalls()
	await _test_grass()
	_test_quality()
	_finish()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _shader_path(mat: Material) -> String:
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
		return (mat as ShaderMaterial).shader.resource_path
	return ""


func _test_sky() -> void:
	var env: Environment = _world.get_node("WorldEnvironment").environment
	var sky: ShaderMaterial = env.sky.sky_material as ShaderMaterial
	_expect(_shader_path(sky) == "res://shaders/sky.gdshader", "El cielo usa shaders/sky.gdshader")
	if sky == null:
		return
	var cycle: DayNight = _world.day_night
	cycle.frozen = true
	cycle.set_time(12.0)
	var sun: Vector3 = sky.get_shader_parameter("sun_direction")
	_expect(sun.y > 0.8, "A mediodia el sol esta alto en el cielo (y = %.2f)" % sun.y)
	_expect(float(sky.get_shader_parameter("night")) < 0.01, "A mediodia no hay estrellas")
	var day_top: Color = sky.get_shader_parameter("top_color")
	cycle.set_time(18.6)
	_expect(float(sky.get_shader_parameter("dusk")) > 0.3, "Al atardecer el cielo toma tonos dorados")
	cycle.set_time(23.5)
	var night_top: Color = sky.get_shader_parameter("top_color")
	var moon: Vector3 = sky.get_shader_parameter("moon_direction")
	_expect(float(sky.get_shader_parameter("night")) > 0.99, "A medianoche es de noche cerrada")
	_expect((sky.get_shader_parameter("sun_direction") as Vector3).y < 0.0, "De noche el sol esta bajo el horizonte")
	_expect(moon.y > 0.4, "A medianoche la luna esta alta (y = %.2f)" % moon.y)
	_expect(night_top.get_luminance() < day_top.get_luminance() * 0.2, "El cielo de noche es mucho mas oscuro que el de dia")
	var moon_light: DirectionalLight3D = _world.get_node("Moon")
	var light_dir := moon_light.global_transform.basis.z
	_expect(light_dir.dot(moon) > 0.95, "La luz de la luna viene de donde se ve la luna")
	cycle.set_time(5.5)
	_expect(cycle.moon_elevation_deg() > 0.0 and cycle.moon_elevation_deg() < 20.0, "Antes del amanecer la luna esta baja")
	cycle.set_time(12.0)
	var phase_before := cycle.moon_phase()
	cycle.set_time(23.9)
	cycle.advance_real_seconds(60.0)
	_expect(cycle.days_passed == 1, "Pasar la medianoche cuenta un dia (%d)" % cycle.days_passed)
	_expect(not is_equal_approx(cycle.moon_phase(), phase_before), "La fase de la luna cambia con los dias")
	cycle.set_time(10.0)


func _test_water() -> void:
	var sea: MeshInstance3D = _world.get_node("Sea")
	var pond: MeshInstance3D = _world.get_node("Pond")
	_expect(_shader_path(sea.material_override) == "res://shaders/water.gdshader", "El mar usa shaders/water.gdshader")
	_expect(_shader_path(pond.material_override) == "res://shaders/water.gdshader", "La poza usa shaders/water.gdshader")
	if not (sea.material_override is ShaderMaterial and pond.material_override is ShaderMaterial):
		return
	var sea_mat: ShaderMaterial = sea.material_override
	var pond_mat: ShaderMaterial = pond.material_override
	_expect(float(sea_mat.get_shader_parameter("shore_waves")) > 0.5, "En el mar llegan olas a la playa")
	_expect(float(pond_mat.get_shader_parameter("shore_waves")) == 0.0, "En la poza no hay olas de playa")
	_expect(sea_mat.get_shader_parameter("normal_a") == pond_mat.get_shader_parameter("normal_a"), "Mar y poza comparten las texturas de oleaje")
	_expect(sea.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "El agua no proyecta sombra")
	_expect(absf(pond.global_position.y - IslandData.POND_LEVEL) < 0.05, "La poza esta a la altura del agua donde se nada")
	_expect(absf(sea.global_position.y - IslandData.SEA_LEVEL) < 0.01, "El mar esta al nivel del mar")


func _test_materials() -> void:
	var terrain: IslandTerrain = _world.terrain
	var chunk := terrain.get_child(0)
	var mesh_instance: MeshInstance3D = chunk.get_child(0)
	_expect(_shader_path(mesh_instance.mesh.surface_get_material(0)) == "res://shaders/terrain.gdshader", "El terreno usa shaders/terrain.gdshader")
	var props: IslandProps = _world.props
	var plants := 0
	var kinds := 0
	for prefix in ["Pines", "Broadleaf", "Bushes"]:
		var variants := 0
		for node in props.get_children():
			if node is MultiMeshInstance3D and String(node.name).begins_with(prefix):
				var plant := node as MultiMeshInstance3D
				variants += 1
				plants += plant.multimesh.instance_count
				_expect(_shader_path(plant.material_override) == "res://shaders/foliage.gdshader", "%s se mece con el viento" % plant.name)
				_expect(plant.multimesh.use_colors, "%s tiene un tono propio por planta" % plant.name)
				_expect(plant.multimesh.mesh.get_faces().size() > 60, "%s tiene una forma con detalle" % plant.name)
		_expect(variants >= 2, "Hay al menos dos variantes de %s (%d)" % [prefix, variants])
		if variants > 0:
			kinds += 1
	_expect(kinds == 3, "Hay pinos, arboles de copa redonda y arbustos")
	_expect(props.bush_positions.size() > 150, "Hay arbustos repartidos por la isla (%d)" % props.bush_positions.size())
	for b in props.bush_positions:
		if b.y < 2.4:
			_failures.append("Un arbusto quedo en la arena o el agua en %s" % b)
			break
	_expect(plants >= props.tree_positions.size(), "Cada arbol se dibuja")
	var rocks: MultiMeshInstance3D = props.get_node("Rocks")
	_expect(_shader_path(rocks.multimesh.mesh.surface_get_material(0)) == "", "Las rocas no se mecen")
	var rock_mat := rocks.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
	_expect(rock_mat != null and rock_mat.vertex_color_is_srgb, "Los colores por vertice se leen en sRGB")


## La altura de la malla (sin ruido) coincide con la colision del terreno.
func _test_surface_height() -> void:
	await physics_frame
	await physics_frame
	var terrain: IslandTerrain = _world.terrain
	var space := (_world as Node3D).get_world_3d().direct_space_state
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var worst := 0.0
	var tested := 0
	for k in 60:
		var x := rng.randf_range(-420.0, 420.0)
		var z := rng.randf_range(-420.0, 420.0)
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 300.0, z), Vector3(x, -50.0, z), 1)
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not (hit.collider is StaticBody3D and (hit.collider as Node).get_parent() == terrain):
			continue
		tested += 1
		worst = maxf(worst, absf(terrain.surface_height(x, z) - (hit.position as Vector3).y))
	_expect(tested > 30, "Se probo la altura en suficientes puntos (%d)" % tested)
	_expect(worst < 0.03, "La altura exacta coincide con la colision (peor error %.3f m)" % worst)
	_expect(absf(terrain.surface_height(0.0, 400.0) - IslandData.height_at(0.0, 400.0)) < 0.5, "La altura exacta se parece a la del relieve")


func _test_waterfalls() -> void:
	var falls: Waterfalls = _world.waterfalls
	_expect(falls.angles.size() == Waterfalls.COUNT, "Hay %d cascadas (%d)" % [Waterfalls.COUNT, falls.angles.size()])
	_expect(falls.bases.size() == falls.angles.size(), "Cada cascada tiene su pie sobre la poza")
	var lookout: Vector2 = IslandData.LANDMARKS.lookout_cascadas - IslandData.POND_CENTER
	var avoid := atan2(lookout.y, lookout.x)
	for i in falls.angles.size():
		_expect(absf(angle_difference(falls.angles[i], avoid)) >= deg_to_rad(39.0), "La cascada %d no cae sobre el mirador" % i)
		for j in range(i + 1, falls.angles.size()):
			_expect(absf(angle_difference(falls.angles[i], falls.angles[j])) >= deg_to_rad(Waterfalls.MIN_SEPARATION_DEG - 0.5), "Las cascadas %d y %d estan separadas" % [i, j])
	for base in falls.bases:
		_expect(absf(base.y - IslandData.POND_LEVEL) < 0.2, "El pie de la cascada esta sobre el agua de la poza")
		_expect(Vector2(base.x, base.z).distance_to(IslandData.POND_CENTER) < IslandData.POND_RADIUS + 6.0, "El pie de la cascada esta dentro de la poza")
	var ribbon := falls.get_node_or_null("Fall0") as MeshInstance3D
	_expect(ribbon != null, "La cascada principal tiene su cinta de agua")
	if ribbon == null:
		return
	_expect(_shader_path(ribbon.material_override) == "res://shaders/waterfall.gdshader", "La cinta usa shaders/waterfall.gdshader")
	var verts: PackedVector3Array = ribbon.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var top := -INF
	var bottom := INF
	var buried := 0
	for v in verts:
		top = maxf(top, v.y)
		bottom = minf(bottom, v.y)
		if v.y < IslandData.height_at(v.x, v.z) - 0.6:
			buried += 1
	_expect(top - bottom > 12.0, "La cascada cae desde lo alto de la meseta (%.1f m)" % (top - bottom))
	_expect(bottom < IslandData.POND_LEVEL + 0.5, "La cascada llega hasta la poza")
	_expect(buried == 0, "La cinta sigue el relieve sin enterrarse (%d vertices bajo el suelo)" % buried)


func _test_grass() -> void:
	var grass: GrassField = _world.grass
	var player: Player = _world.player
	# Un campo abierto de los llanos, con hierba segura.
	var meadow := IslandData.ground_point(-180.0, -230.0)
	player.teleport(meadow + Vector3.UP * 0.2, 0.0)
	grass.refresh(true)
	await _frames(60)
	_expect(grass.enabled and grass.radius > 80.0, "Con calidad alta la hierba llega lejos")
	_expect(grass.tuft_count() > 2000, "Crece hierba alrededor de Lia (%d matas)" % grass.tuft_count())
	var terrain: IslandTerrain = _world.terrain
	var floating := 0
	var wet := 0
	var far := 0
	var checked := 0
	for key in grass.chunks:
		var origins := grass.origins_of(key)
		for i in range(0, origins.size(), 7):
			var p := origins[i]
			checked += 1
			if absf(p.y - terrain.surface_height(p.x, p.z)) > 0.06:
				floating += 1
			if p.y < GrassField.MIN_HEIGHT - 0.1 or Vector2(p.x, p.z).distance_to(IslandData.POND_CENTER) < IslandData.POND_RADIUS:
				wet += 1
			if Vector2(p.x, p.z).distance_to(Vector2(meadow.x, meadow.z)) > grass.radius + GrassField.CHUNK * 2.0:
				far += 1
	_expect(checked > 200, "Se revisaron suficientes matas (%d)" % checked)
	_expect(floating == 0, "Las matas nacen en el suelo, sin flotar ni hundirse (%d mal)" % floating)
	_expect(wet == 0, "No crece hierba en la arena ni en el agua (%d mal)" % wet)
	_expect(far == 0, "Solo hay hierba cerca de Lia (%d lejos)" % far)
	# Al irse lejos, la hierba la sigue y los bloques viejos se borran.
	var old_keys := grass.chunks.keys()
	var other := IslandData.ground_point(250.0, 330.0)
	player.teleport(other + Vector3.UP * 0.2, 0.0)
	await _frames(90)
	var kept := 0
	for key in old_keys:
		if grass.chunks.has(key):
			kept += 1
	_expect(kept == 0, "Los bloques de hierba lejanos se borran (%d quedan)" % kept)
	_expect(grass.tuft_count() > 0, "La hierba crece en el nuevo lugar")
	# Bajo techo (los interiores estan muy abajo) no se construye hierba.
	var count_before := grass.chunks.size()
	player.teleport(Vector3(other.x + 500.0, -400.0, other.z), 0.0)
	grass.refresh(false)
	await _frames(5)
	_expect(grass.chunks.size() == count_before, "En los interiores no se construye hierba")
	player.teleport(meadow + Vector3.UP * 0.2, 0.0)


func _test_quality() -> void:
	var env: Environment = _world.get_node("WorldEnvironment").environment
	var grass: GrassField = _world.grass
	Game.settings().quality = 0
	_world.apply_quality()
	_expect(not env.ssao_enabled and not env.glow_enabled and not env.ssil_enabled, "Con calidad baja no hay oclusion, rebote ni resplandor")
	_expect(not grass.enabled and grass.chunks.is_empty(), "Con calidad baja no hay hierba")
	Game.settings().quality = 1
	_world.apply_quality()
	_expect(env.ssao_enabled and env.glow_enabled and not env.ssil_enabled, "Con calidad media hay oclusion y resplandor")
	_expect(grass.enabled and grass.radius < 70.0, "Con calidad media la hierba llega menos lejos")
	Game.settings().quality = 2
	_world.apply_quality()
	_expect(env.ssao_enabled and env.ssil_enabled and env.glow_enabled, "Con calidad alta hay oclusion, rebote de luz y resplandor")
	_expect(grass.enabled and grass.radius > 80.0, "Con calidad alta vuelve toda la hierba")


func _finish() -> void:
	if _failures.is_empty():
		print("OK test_graphics: cielo, agua, materiales, altura exacta, cascadas, hierba y calidad")
		quit(0)
	else:
		for f in _failures:
			printerr("FAIL: " + f)
		quit(1)
