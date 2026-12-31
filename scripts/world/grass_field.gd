class_name GrassField
extends Node3D
## Hierba alrededor de Lia. La isla se parte en bloques de CHUNK metros y solo
## existen los bloques cercanos: se construyen de a uno por cuadro mientras
## Lia camina y se borran al quedar lejos, asi la hierba cubre toda la isla
## sin pesar en memoria ni en el arranque. Cada mata toma el color del suelo
## donde crece.

const CHUNK: float = 40.0
const SPACING: float = 1.25
const MAX_SLOPE_DEG: float = 27.0
const MIN_HEIGHT: float = 2.5
const MAX_HEIGHT: float = 62.0
const REFRESH_INTERVAL: float = 0.25

## Densidad por zona (probabilidad de que un punto de la grilla lleve mata).
const ZONE_DENSITY := {
	"llanos": 0.9,
	"bosque": 0.55,
	"cascadas": 0.75,
	"puerto_niebla": 0.3,
	"costa": 0.35,
	"pico": 0.4,
	"default": 0.65,
}

## Ajustes por calidad grafica: [radio, densidad, inicio y fin del desvanecido].
const QUALITY := [
	[0.0, 0.0, 0.0, 0.0],
	[58.0, 0.6, 38.0, 54.0],
	[92.0, 1.0, 64.0, 86.0],
]

var target: Node3D
var terrain: IslandTerrain
var radius: float = 92.0
var density: float = 1.0
var enabled: bool = true
## Bloques construidos: Vector2i -> MultiMeshInstance3D.
var chunks: Dictionary = {}

var _queue: Array[Vector2i] = []
var _refresh_timer: float = 0.0
var _mesh: ArrayMesh
var _blocked: Array[Vector3] = []


func setup(follow: Node3D, ground: IslandTerrain, props: IslandProps) -> void:
	target = follow
	terrain = ground
	_mesh = _tuft_mesh()
	for id in IslandProps.CLEAR_RADIUS:
		var p: Vector2 = IslandData.LANDMARKS[id]
		_blocked.append(Vector3(p.x, p.y, IslandProps.CLEAR_RADIUS[id] * (0.45 if id == "plaza" else 0.6)))
	for lamp in IslandData.LAMPS:
		_blocked.append(Vector3(lamp.x, lamp.y, 2.5))
	_blocked.append(Vector3(IslandData.SPAWN.x, IslandData.SPAWN.z, 4.0))
	if props:
		for rock in props.rock_positions:
			_blocked.append(Vector3(rock.x, rock.z, 1.6))
	set_quality(Game.settings().quality)
	refresh(true)


func set_quality(quality: int) -> void:
	var q: Array = QUALITY[clampi(quality, 0, QUALITY.size() - 1)]
	var new_radius: float = q[0]
	var new_density: float = q[1]
	var mat := WorldMaterials.grass()
	mat.set_shader_parameter("fade_start", q[2])
	mat.set_shader_parameter("fade_end", q[3])
	enabled = new_radius > 0.0
	if not is_equal_approx(new_density, density) or not enabled:
		clear()
	radius = new_radius
	density = new_density
	visible = enabled


func clear() -> void:
	for key in chunks:
		(chunks[key] as Node).queue_free()
	chunks.clear()
	_queue.clear()


func _process(delta: float) -> void:
	if not enabled or target == null:
		return
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		_refresh_timer = REFRESH_INTERVAL
		refresh(false)
	if not _queue.is_empty():
		var key: Vector2i = _queue.pop_front()
		if not chunks.has(key):
			chunks[key] = _build_chunk(key)


## Recalcula que bloques hacen falta. Con build_now los construye en el acto.
func refresh(build_now: bool) -> void:
	if not enabled or target == null:
		return
	var p := target.global_position
	# En los interiores (muy por debajo de la isla) no hace falta hierba.
	if p.y < IslandData.SEA_FLOOR - 50.0:
		return
	var center := Vector2(p.x, p.z)
	var reach := radius + CHUNK * 0.75
	var wanted: Array[Vector2i] = []
	var span := int(ceil(reach / CHUNK))
	var origin := _chunk_of(center)
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			var key := origin + Vector2i(dx, dz)
			if _chunk_center(key).distance_to(center) <= reach:
				wanted.append(key)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return _chunk_center(a).distance_squared_to(center) < _chunk_center(b).distance_squared_to(center))
	for key in chunks.keys():
		if _chunk_center(key).distance_to(center) > reach + CHUNK:
			(chunks[key] as Node).queue_free()
			chunks.erase(key)
	_queue.clear()
	for key in wanted:
		if not chunks.has(key):
			if build_now and _chunk_center(key).distance_to(center) < radius * 0.5:
				chunks[key] = _build_chunk(key)
			else:
				_queue.append(key)


## Posiciones de las matas de un bloque construido.
func origins_of(key: Vector2i) -> PackedVector3Array:
	if not chunks.has(key):
		return PackedVector3Array()
	return (chunks[key] as Node).get_meta("origins", PackedVector3Array())


## Cuantas matas hay en total en los bloques construidos.
func tuft_count() -> int:
	var total := 0
	for key in chunks:
		total += (chunks[key] as MultiMeshInstance3D).multimesh.instance_count
	return total


func _chunk_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK))


func _chunk_center(key: Vector2i) -> Vector2:
	return (Vector2(key) + Vector2(0.5, 0.5)) * CHUNK


func _build_chunk(key: Vector2i) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(key.x * 7919, key.y * 104729)) ^ IslandData.SEED
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var x0 := key.x * CHUNK
	var z0 := key.y * CHUNK
	var steps := int(CHUNK / SPACING)
	# Solo los obstaculos que tocan este bloque.
	var local_blocked: Array[Vector3] = []
	for b in _blocked:
		if b.x + b.z > x0 and b.x - b.z < x0 + CHUNK and b.y + b.z > z0 and b.y - b.z < z0 + CHUNK:
			local_blocked.append(b)
	for j in steps:
		for i in steps:
			var x := x0 + (i + rng.randf()) * SPACING
			var z := z0 + (j + rng.randf()) * SPACING
			var roll := rng.randf()
			var zone_id: String = IslandData.zone_at(x, z).get("id", "default")
			if roll > ZONE_DENSITY.get(zone_id, ZONE_DENSITY.default) * density:
				continue
			var h := terrain.surface_height(x, z)
			if not _can_grow(x, z, h, local_blocked):
				continue
			var s := rng.randf_range(0.7, 1.35)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.25), s))
			transforms.append(Transform3D(b, Vector3(x, h - 0.03, z)))
			var c := IslandTerrain.grass_color_at(x, z, h)
			var v := rng.randf_range(-0.05, 0.05)
			colors.append(Color(c.r + v, c.g + v * 1.2, c.b + v * 0.5))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mesh
	mm.instance_count = transforms.size()
	for k in transforms.size():
		mm.set_instance_transform(k, transforms[k])
		mm.set_instance_color(k, colors[k])
	var instance := MultiMeshInstance3D.new()
	instance.name = "Grass_%d_%d" % [key.x, key.y]
	instance.multimesh = mm
	instance.material_override = WorldMaterials.grass()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Las posiciones quedan a mano (el servidor grafico sin pantalla no las guarda).
	var origins := PackedVector3Array()
	for t in transforms:
		origins.append(t.origin)
	instance.set_meta("origins", origins)
	add_child(instance)
	return instance


func _can_grow(x: float, z: float, h: float, blocked: Array[Vector3]) -> bool:
	if h < MIN_HEIGHT or h > MAX_HEIGHT:
		return false
	if Vector2(x, z).distance_to(IslandData.POND_CENTER) < IslandData.POND_RADIUS + 15.0:
		return false
	for b in blocked:
		if absf(b.x - x) < b.z and absf(b.y - z) < b.z and Vector2(x, z).distance_to(Vector2(b.x, b.y)) < b.z:
			return false
	return terrain.surface_slope_deg(x, z) <= MAX_SLOPE_DEG


## Una mata: cinco hojas finas que se abren desde el centro, cada una con un
## quiebre a media altura para que se curve.
static func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := 5
	for k in blades:
		var a := TAU * k / blades + 0.4 * sin(k * 2.3)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var height := 0.55 + 0.25 * fposmod(k * 0.618, 1.0)
		var lean := 0.12 + 0.1 * fposmod(k * 0.37, 1.0)
		var w := 0.055
		var b0 := dir * 0.05 - side * w
		var b1 := dir * 0.05 + side * w
		var mid := dir * (0.05 + lean * 0.45) + Vector3.UP * height * 0.55
		var m0 := mid - side * w * 0.7
		var m1 := mid + side * w * 0.7
		var tip := dir * (0.05 + lean) + Vector3.UP * height
		for v in [b0, b1, m1, b0, m1, m0, m0, m1, tip]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()
