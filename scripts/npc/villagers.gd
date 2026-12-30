class_name Villagers
extends Node3D
## Pone a los habitantes en la isla: arma los puntos de referencia de sus
## horarios (puertas, plaza, muelle, faro...), hornea la navegacion del pueblo
## para que caminen esquivando casas y arboles, y crea a cada persona y a Kiko.

signal navigation_ready

const NAV_GROUP := "nav_village"
## Zona del pueblo y el muelle donde se calcula la navegacion (sobre el mar).
const NAV_AABB := AABB(Vector3(-110.0, 0.6, 320.0), Vector3(220.0, 60.0, 200.0))

## Habitantes: apariencia y horario. Ver Npc para el formato del horario.
const ROSTER := {
	"marisol": {
		"name": "Marisol",
		"look": {"shirt": Color(0.78, 0.36, 0.42), "pants": Color(0.3, 0.26, 0.34), "skin": Color(0.78, 0.58, 0.44), "hair": Color(0.15, 0.1, 0.08), "apron": Color(0.95, 0.93, 0.88), "long_hair": true},
		"schedule": [
			{"from": 6.0, "to": 21.0, "anchor": "posada_porch", "activity": "stand"},
			{"from": 21.0, "to": 6.0, "anchor": "posada_door", "activity": "home"},
		],
	},
	"beto": {
		"name": "Beto",
		"look": {"shirt": Color(0.3, 0.55, 0.82), "pants": Color(0.55, 0.45, 0.32), "skin": Color(0.72, 0.52, 0.38), "hair": Color(0.1, 0.08, 0.06), "height": 0.72},
		"schedule": [
			{"from": 7.0, "to": 12.0, "anchor": "plaza", "activity": "wander", "radius": 12.0},
			{"from": 12.0, "to": 14.0, "anchor": "posada_door", "activity": "stand"},
			{"from": 14.0, "to": 19.0, "anchor": "beach", "activity": "wander", "radius": 9.0},
			{"from": 19.0, "to": 7.0, "anchor": "casa_3_door", "activity": "home"},
		],
	},
	"rosa": {
		"name": "Capitana Rosa",
		"look": {"shirt": Color(0.55, 0.18, 0.16), "pants": Color(0.16, 0.2, 0.3), "skin": Color(0.8, 0.62, 0.5), "hair": Color(0.45, 0.42, 0.4), "hat": Color(0.12, 0.15, 0.25)},
		"schedule": [
			{"from": 5.0, "to": 20.0, "anchor": "dock_end", "activity": "stand"},
			{"from": 20.0, "to": 5.0, "anchor": "dock_end", "activity": "home"},
		],
	},
	"ulises": {
		"name": "Ulises",
		"navigation": false,
		"look": {"shirt": Color(0.42, 0.46, 0.5), "pants": Color(0.25, 0.25, 0.28), "skin": Color(0.74, 0.6, 0.5), "hair": Color(0.85, 0.85, 0.82)},
		"schedule": [
			{"from": 6.0, "to": 22.0, "anchor": "lighthouse_door", "activity": "wander", "radius": 4.0},
			{"from": 22.0, "to": 6.0, "anchor": "lighthouse_door", "activity": "home"},
		],
	},
	"villager_fisher": {
		"name": "Pescador",
		"look": {"shirt": Color(0.36, 0.52, 0.44), "pants": Color(0.3, 0.32, 0.36), "skin": Color(0.66, 0.48, 0.36), "hair": Color(0.2, 0.15, 0.1), "hat": Color(0.82, 0.74, 0.5)},
		"schedule": [
			{"from": 5.0, "to": 17.0, "anchor": "dock_mid", "activity": "stand"},
			{"from": 17.0, "to": 21.0, "anchor": "plaza", "activity": "wander", "radius": 8.0},
			{"from": 21.0, "to": 5.0, "anchor": "casa_5_door", "activity": "home"},
		],
	},
	"villager_teacher": {
		"name": "Maestra Inés",
		"look": {"shirt": Color(0.88, 0.8, 0.55), "pants": Color(0.35, 0.38, 0.5), "skin": Color(0.84, 0.66, 0.54), "hair": Color(0.32, 0.2, 0.12), "long_hair": true},
		"schedule": [
			{"from": 8.0, "to": 16.0, "anchor": "plaza", "activity": "wander", "radius": 14.0},
			{"from": 16.0, "to": 8.0, "anchor": "casa_7_door", "activity": "home"},
		],
	},
	"villager_vendor": {
		"name": "Don Toño",
		"look": {"shirt": Color(0.92, 0.9, 0.84), "pants": Color(0.4, 0.34, 0.28), "skin": Color(0.7, 0.52, 0.4), "hair": Color(0.25, 0.22, 0.2), "apron": Color(0.45, 0.6, 0.42)},
		"schedule": [
			{"from": 6.0, "to": 19.0, "anchor": "market", "activity": "stand"},
			{"from": 19.0, "to": 6.0, "anchor": "casa_2_door", "activity": "home"},
		],
	},
	"villager_grandma": {
		"name": "Doña Carmen",
		"look": {"shirt": Color(0.6, 0.45, 0.62), "pants": Color(0.32, 0.28, 0.36), "skin": Color(0.8, 0.64, 0.54), "hair": Color(0.92, 0.92, 0.9), "height": 0.92},
		"schedule": [
			{"from": 7.0, "to": 18.0, "anchor": "plaza_bench", "activity": "stand"},
			{"from": 18.0, "to": 7.0, "anchor": "casa_9_door", "activity": "home"},
		],
	},
	"villager_kid": {
		"name": "Sofi",
		"look": {"shirt": Color(0.92, 0.55, 0.3), "pants": Color(0.3, 0.42, 0.62), "skin": Color(0.62, 0.44, 0.32), "hair": Color(0.12, 0.08, 0.06), "height": 0.68, "long_hair": true},
		"schedule": [
			{"from": 8.0, "to": 18.0, "anchor": "plaza", "activity": "wander", "radius": 10.0},
			{"from": 18.0, "to": 8.0, "anchor": "casa_3_door", "activity": "home"},
		],
	},
	"villager_farmer": {
		"name": "Don Ramiro",
		"navigation": false,
		"look": {"shirt": Color(0.62, 0.5, 0.32), "pants": Color(0.36, 0.3, 0.24), "skin": Color(0.7, 0.5, 0.36), "hair": Color(0.3, 0.28, 0.26), "hat": Color(0.85, 0.78, 0.55)},
		"schedule": [
			{"from": 6.0, "to": 18.0, "anchor": "windmill_field", "activity": "wander", "radius": 7.0},
			{"from": 18.0, "to": 6.0, "anchor": "windmill_door", "activity": "home"},
		],
	},
}

var anchors: Dictionary = {}
var npcs: Dictionary = {}
var kiko: Kiko
var navigation_baked: bool = false

var _region: NavigationRegion3D


func setup(props: IslandProps, terrain: IslandTerrain, cycle: DayNight, player: Player, map_data: MapData) -> void:
	_build_anchors(props)
	_tag_navigation_sources(props, terrain)
	for id in ROSTER:
		var data: Dictionary = ROSTER[id]
		var resident := Npc.new()
		resident.id = id
		resident.name = id.to_pascal_case()
		resident.display_name = data.name
		resident.look = data.look
		resident.schedule = data.schedule
		resident.anchors = anchors
		resident.day_night = cycle
		resident.use_navigation = data.get("navigation", true)
		add_child(resident)
		npcs[id] = resident
	kiko = Kiko.new()
	kiko.name = "Kiko"
	kiko.player = player
	kiko.map_data = map_data
	add_child(kiko)
	kiko.global_position = anchors.kiko_spot
	_bake_navigation()


func npc(id: String) -> Npc:
	return npcs.get(id)


func _build_anchors(props: IslandProps) -> void:
	var plaza: Node3D = props.landmark_nodes.plaza
	var center := plaza.global_position
	# Un lado libre de la plaza (el centro lo ocupa la fuente).
	anchors.plaza = _ground(center + Vector3(0.0, 0, -5.5))
	anchors.market = _ground(center + Vector3(6.0, 0, -7.0))
	anchors.plaza_bench = _ground(center + Vector3(-7.0, 0, 5.0))
	for child in plaza.get_children():
		if child is Node3D and (child.name == "Posada" or child.name.begins_with("Casa")):
			var depth := 8.0 if child.name == "Posada" else 6.5
			var door: Vector3 = (child as Node3D).global_transform * Vector3(0, 0, depth / 2.0 + 1.0)
			var key := "posada_door" if child.name == "Posada" else "casa_%s_door" % child.name.trim_prefix("Casa")
			anchors[key] = _ground(door)
			if child.name == "Posada":
				# Marisol atiende a un lado de la puerta, para no taparla.
				anchors.posada_porch = _ground((child as Node3D).global_transform * Vector3(2.6, 0, depth / 2.0 + 1.0))
	anchors.dock_start = _ground(Vector3(0.0, 0, 444.0))
	anchors.dock_mid = Vector3(-0.8, 2.2, 478.0)
	anchors.dock_end = Vector3(1.0, 2.2, 500.0)
	anchors.beach = _ground(Vector3(28.0, 0, 452.0))
	var lh: Vector2 = IslandData.LANDMARKS.lighthouse
	anchors.lighthouse_door = _ground(Vector3(lh.x - 6.0, 0, lh.y + 3.0))
	var wm: Vector2 = IslandData.LANDMARKS.windmill_2
	anchors.windmill_door = _ground(Vector3(wm.x + 3.5, 0, wm.y))
	anchors.windmill_field = _ground(Vector3(wm.x + 12.0, 0, wm.y + 8.0))
	var lb: Vector2 = IslandData.LANDMARKS.lookout_bosque
	anchors.kiko_spot = _ground(Vector3(lb.x + LookoutData.HALF + 14.0, 0, lb.y + 5.0)) + Vector3.UP * 0.1


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, IslandData.height_at(p.x, p.z), p.z)


## Marca los colisionadores del pueblo y el muelle como fuente de navegacion.
func _tag_navigation_sources(props: IslandProps, terrain: IslandTerrain) -> void:
	var box := NAV_AABB
	for chunk in terrain.get_children():
		var mesh := (chunk.get_child(0) as MeshInstance3D)
		if mesh and box.intersects(mesh.get_aabb()):
			chunk.add_to_group(NAV_GROUP)
	for id in ["plaza", "dock"]:
		props.landmark_nodes[id].add_to_group(NAV_GROUP)
	props.get_node("TreeColliders").add_to_group(NAV_GROUP)
	props.get_node("Lamps").add_to_group(NAV_GROUP)


func _bake_navigation() -> void:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = NAV_GROUP
	mesh.filter_baking_aabb = NAV_AABB
	mesh.cell_size = 0.4
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.4
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.5
	mesh.agent_max_slope = 40.0
	_region = NavigationRegion3D.new()
	_region.name = "VillageNavigation"
	_region.navigation_mesh = mesh
	add_child(_region)
	_region.bake_finished.connect(_on_baked)
	_region.bake_navigation_mesh(true)


func _on_baked() -> void:
	navigation_baked = true
	navigation_ready.emit()
	# Que todos recalculen su camino ahora que hay navegacion.
	for npc_node in npcs.values():
		(npc_node as Npc).repath()
