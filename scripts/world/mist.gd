class_name Mist
extends Node3D
## La bruma: de noche cubre lo que no esta en el mapa. Aqui vive la regla del
## juego (is_in_mist) y el volumen de niebla que la dibuja en Forward+.

## Radio libre de bruma alrededor de cada farol, en metros.
const LAMP_CLEAR_RADIUS: float = 14.0
const MASK_UPDATE_INTERVAL: float = 0.3

var day_night: DayNight
var map_data: MapData
var lantern: Lantern
var lamp_positions: PackedVector3Array = []
## Zonas despejadas para siempre por los miradores: (x, z, radio).
var cleared: Array[Vector3] = []
## Al final de la historia la bruma se va de toda la isla.
var cleared_forever: bool = false

var _volume: FogVolume
var _material: ShaderMaterial
var _mask_image: Image
var _mask_texture: ImageTexture
var _mask_dirty: bool = true
var _mask_timer: float = 0.0


func setup(cycle: DayNight, data: MapData, light: Lantern, terrain: IslandTerrain, lamps: PackedVector3Array) -> void:
	day_night = cycle
	map_data = data
	lantern = light
	lamp_positions = lamps
	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/mist.gdshader")
	_material.set_shader_parameter("island_size", IslandData.SIZE)
	_material.set_shader_parameter("height_map", _height_texture(terrain))
	_mask_image = Image.create(MapData.GRID, MapData.GRID, false, Image.FORMAT_L8)
	_mask_texture = ImageTexture.create_from_image(_mask_image)
	_material.set_shader_parameter("reveal_mask", _mask_texture)
	var packed: Array[Vector4] = []
	for p in lamps:
		packed.append(Vector4(p.x, p.y, p.z, LAMP_CLEAR_RADIUS))
	_material.set_shader_parameter("lamps", packed)
	_material.set_shader_parameter("lamp_count", packed.size())
	_volume = FogVolume.new()
	_volume.name = "MistVolume"
	_volume.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_volume.size = Vector3(IslandData.SIZE, 160.0, IslandData.SIZE)
	_volume.position = Vector3(0.0, 70.0, 0.0)
	_volume.material = _material
	add_child(_volume)
	map_data.revealed_changed.connect(func() -> void: _mask_dirty = true)
	_update_mask()


## Regla de la bruma: es de noche, el punto no esta en el mapa y no lo
## alumbra un farol ni la linterna encendida.
func is_in_mist(point: Vector3) -> bool:
	if day_night == null or day_night.night_factor() < 0.5 or cleared_forever:
		return false
	# Los interiores estan muy por debajo de la isla: ahi no hay bruma.
	if point.y < IslandData.SEA_FLOOR - 50.0:
		return false
	if map_data.is_revealed(point.x, point.z):
		return false
	for p in lamp_positions:
		if Vector2(p.x, p.z).distance_to(Vector2(point.x, point.z)) < LAMP_CLEAR_RADIUS:
			return false
	for c in cleared:
		if Vector2(c.x, c.y).distance_to(Vector2(point.x, point.z)) < c.z:
			return false
	return true


## Un mirador encendido despeja la bruma de su zona para siempre.
func clear_area(center: Vector2, radius: float) -> void:
	for c in cleared:
		if Vector2(c.x, c.y).is_equal_approx(center):
			return
	cleared.append(Vector3(center.x, center.y, radius))
	if _material:
		var packed: Array[Vector4] = []
		for c in cleared:
			packed.append(Vector4(c.x, 0.0, c.y, c.z))
		_material.set_shader_parameter("cleared", packed)
		_material.set_shader_parameter("cleared_count", packed.size())


## La linterna encendida alumbra el punto.
func lit_by_lantern(point: Vector3) -> bool:
	return lantern != null and lantern.is_on and lantern.global_position.distance_to(point) < lantern.light_radius


func shader_material() -> ShaderMaterial:
	return _material


func _process(delta: float) -> void:
	if _material == null:
		return
	_mask_timer -= delta
	if _mask_dirty and _mask_timer <= 0.0:
		_update_mask()
	var night := day_night.night_factor() if day_night and not cleared_forever else 0.0
	_material.set_shader_parameter("night", night)
	_material.set_shader_parameter("time_offset", Time.get_ticks_msec() / 1000.0)
	if lantern and lantern.is_on:
		_material.set_shader_parameter("lantern_position", lantern.global_position)
		_material.set_shader_parameter("lantern_radius", lantern.light_radius)
	else:
		_material.set_shader_parameter("lantern_radius", 0.0)
	_volume.visible = night > 0.001


func _update_mask() -> void:
	_mask_dirty = false
	_mask_timer = MASK_UPDATE_INTERVAL
	_mask_image.set_data(MapData.GRID, MapData.GRID, false, Image.FORMAT_L8, map_data.revealed)
	_mask_texture.update(_mask_image)


func _height_texture(terrain: IslandTerrain) -> ImageTexture:
	var n := terrain.cells + 1
	var img := Image.create(n, n, false, Image.FORMAT_RF)
	for j in n:
		for i in n:
			img.set_pixel(i, j, Color(terrain.grid_height(i, j), 0, 0))
	return ImageTexture.create_from_image(img)
