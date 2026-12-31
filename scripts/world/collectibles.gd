class_name Collectibles
extends Node3D
## Pone en la isla todo lo que se recoge: las 15 paginas del diario de Elias,
## los 30 Ecos de piedra, las 12 vistas para dibujar, los ingredientes de
## Marisol, las cajas de Rosa y el tesoro de Beto. Las posiciones son fijas
## (paginas, vistas, misiones) o salen de una semilla (Ecos), asi la isla es
## siempre la misma. Lo ya recogido no vuelve a aparecer.

signal collected(pickup: Pickup)

## Paginas del diario: cerca de los lugares que Elias describe.
const PAGE_SPOTS: Array[Vector2] = [
	Vector2(-30.0, 380.0), Vector2(14.0, 470.0), Vector2(-322.0, 62.0), Vector2(-250.0, 140.0),
	Vector2(-360.0, 20.0), Vector2(270.0, -210.0), Vector2(250.0, -120.0), Vector2(380.0, 205.0),
	Vector2(440.0, 135.0), Vector2(412.0, 52.0), Vector2(-236.0, -306.0), Vector2(70.0, 60.0),
	Vector2(10.0, -10.0), Vector2(-150.0, 300.0), Vector2(55.0, -55.0),
]

## Vistas para dibujar un boceto: miradores naturales con buena vista.
const VISTAS := {
	"cima": Vector2(28.0, -52.0),
	"mirador_bosque": Vector2(-352.0, 72.0),
	"mirador_cascadas": Vector2(304.0, -196.0),
	"mirador_costa": Vector2(380.0, 222.0),
	"faro": Vector2(440.0, 55.0),
	"muelle": Vector2(-2.0, 506.0),
	"molinos": Vector2(-205.0, -300.0),
	"borde_poza": Vector2(318.0, -195.0),
	"acantilado_oeste": Vector2(-440.0, 60.0),
	"costa_norte": Vector2(60.0, -440.0),
	"playa_sur": Vector2(90.0, 445.0),
	"claro_bosque": Vector2(-280.0, 40.0),
}

const INGREDIENTS := {
	"mushroom": Vector2(-305.0, 120.0),
	"watercress": Vector2(270.0, -120.0),
	"mint": Vector2(-200.0, -330.0),
}

const CRATE_SPOTS: Array[Vector2] = [
	Vector2(432.0, 112.0), Vector2(448.0, 178.0), Vector2(424.0, 238.0), Vector2(440.0, 88.0), Vector2(410.0, 268.0),
]

## El tesoro: "donde el bosque mira al mar, tres pinos y una piedra".
const TREASURE_SPOT := Vector2(-430.0, 150.0)

## Como se nombra cada ingrediente en "Recoger %s".
const INGREDIENT_NAMES := {"mushroom": "los hongos", "watercress": "los berros", "mint": "la hierbabuena"}

## Engranajes del faro de Ulises: arriba de una roca en los llanos (hay que
## escalar), en las ruinas del bosque y en un islote frente a la costa.
const GEAR_GROUND := Vector2(-258.0, 168.0)

const ECHO_COUNT: int = 30
const ECHO_MIN_SPACING: float = 55.0

var pickups: Dictionary = {}


func _ready() -> void:
	_spawn_all()


## Punto en tierra firme cerca de p: busca en espiral un lugar plano y seco.
static func valid_ground(p: Vector2, min_height: float = 2.6, max_slope: float = 28.0) -> Vector3:
	for ring in 30:
		var steps := maxi(1, ring * 6)
		for k in steps:
			var a := TAU * k / steps
			var q := p + Vector2(cos(a), sin(a)) * ring * 3.0
			var h := IslandData.height_at(q.x, q.y)
			if h >= min_height and IslandData.slope_deg(q.x, q.y) <= max_slope and Vector2(q).distance_to(IslandData.POND_CENTER) > IslandData.POND_RADIUS + 3.0 and not LookoutData.blocks(q) and not ClimbRocks.blocks(q):
				return Vector3(q.x, h, q.y)
	return IslandData.ground_point(p.x, p.y)


static func echo_spots() -> Array[Vector2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = IslandData.SEED + 3030
	var out: Array[Vector2] = []
	var tries := 0
	while out.size() < ECHO_COUNT and tries < 5000:
		tries += 1
		var p := Vector2(rng.randf_range(-480.0, 480.0), rng.randf_range(-480.0, 480.0))
		var h := IslandData.height_at(p.x, p.y)
		# Prefieren lugares altos: las alturas bajas se descartan mas seguido.
		if h < 4.0 or rng.randf() > 0.35 + h / 60.0:
			continue
		if IslandData.slope_deg(p.x, p.y) > 30.0:
			continue
		if p.distance_to(IslandData.LANDMARKS.plaza) < 90.0:
			continue
		var crowded := false
		for o in out:
			if o.distance_to(p) < ECHO_MIN_SPACING:
				crowded = true
				break
		if not crowded:
			out.append(p)
	return out


func _spawn_all() -> void:
	for k in PAGE_SPOTS.size():
		_spawn("page_%02d" % (k + 1), "page", "elias_page", "Recoger la página", valid_ground(PAGE_SPOTS[k]))
	var echoes := echo_spots()
	for k in echoes.size():
		_spawn("echo_%02d" % (k + 1), "echo", "echo", "Recoger el Eco de piedra", valid_ground(echoes[k]))
	for id in VISTAS:
		_spawn("vista_" + id, "vista", "sketch", "Dibujar la vista", valid_ground(VISTAS[id]))
	for item in INGREDIENTS:
		var p := _spawn("ingredient_" + item, "ingredient", item, "Recoger %s", valid_ground(INGREDIENTS[item]))
		if p:
			p.prompt_arg = INGREDIENT_NAMES[item]
			p.requires_flag = "quest_recetas_start"
			p.locked_prompt = "Una planta silvestre"
	for k in CRATE_SPOTS.size():
		var c := _spawn("crate_%d" % (k + 1), "crate", "crate", "Recoger la caja", valid_ground(CRATE_SPOTS[k], 1.0, 20.0))
		if c:
			c.requires_flag = "met_rosa"
			c.locked_prompt = "Una caja con un sello"
	var gears := {
		"gear_llanos": ClimbRocks.top_point("gear_llanos"),
		"gear_bosque": valid_ground(GEAR_GROUND),
		"gear_islet": ClimbRocks.top_point("gear_islet"),
	}
	for gid in gears:
		var g := _spawn(gid, "gear", "faro_gear", "Recoger el engranaje", gears[gid])
		if g:
			g.requires_flag = "quest_faro_start"
			g.locked_prompt = "Un engranaje de bronce"
	var t := _spawn("treasure", "treasure", "whistle", "Mover la piedra", valid_ground(TREASURE_SPOT))
	if t:
		t.requires_flag = "q:tesoro:buscar"
		t.locked_prompt = "Una piedra entre tres pinos"
		_three_pines(t.global_position)


## Donde estaria cada objetivo con lugar fijo (para el mapa y las pruebas).
func spot_of(pickup_id: String) -> Vector3:
	var p: Pickup = pickups.get(pickup_id)
	return p.global_position if p else Vector3.INF


func _spawn(id: String, kind: String, item: String, prompt: String, at: Vector3) -> Pickup:
	if Game.state().has_flag("picked:" + id):
		return null
	var p := Pickup.new()
	p.name = id.to_pascal_case()
	p.pickup_id = id
	p.kind = kind
	p.item_id = item
	p.prompt_text = prompt
	add_child(p)
	p.global_position = at
	p.picked.connect(_on_picked)
	pickups[id] = p
	return p


func _on_picked(p: Pickup) -> void:
	pickups.erase(p.pickup_id)
	collected.emit(p)


## Tres pinos alrededor del tesoro, la pista del mapa de Beto.
func _three_pines(center: Vector3) -> void:
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.2, 0.4, 0.25)
	var trunk := StandardMaterial3D.new()
	trunk.albedo_color = Color(0.4, 0.28, 0.18)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		var pos := center + Vector3(cos(a), 0.0, sin(a)) * 3.2
		pos.y = IslandData.height_at(pos.x, pos.z)
		var body := StaticBody3D.new()
		body.position = pos
		add_child(body)
		var top := CylinderMesh.new()
		top.top_radius = 0.0
		top.bottom_radius = 1.4
		top.height = 4.2
		top.radial_segments = 7
		top.material = leaf
		var mi := MeshInstance3D.new()
		mi.mesh = top
		mi.position.y = 3.6
		body.add_child(mi)
		var stem := CylinderMesh.new()
		stem.top_radius = 0.18
		stem.bottom_radius = 0.24
		stem.height = 1.6
		stem.radial_segments = 6
		stem.material = trunk
		var mi2 := MeshInstance3D.new()
		mi2.mesh = stem
		mi2.position.y = 0.8
		body.add_child(mi2)
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.3
		cyl.height = 2.0
		shape.shape = cyl
		shape.position.y = 1.0
		body.add_child(shape)
