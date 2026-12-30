class_name FigureBuilder
extends RefCounted
## Arma una figura low-poly de persona con primitivas, con los colores y la
## altura de cada personaje. Provisional hasta los modelos de la Fase 10.
##
## look: {shirt, pants, skin, hair, height (1 = adulto), hat (Color o null),
##        apron (Color o null), long_hair (bool)}

static func build(parent: Node3D, look: Dictionary) -> Node3D:
	var body := Node3D.new()
	body.name = "Body"
	parent.add_child(body)
	var h: float = look.get("height", 1.0)
	body.scale = Vector3.ONE * h
	_part(body, _capsule(0.1, 0.8), look.pants, Vector3(-0.11, 0.4, 0))
	_part(body, _capsule(0.1, 0.8), look.pants, Vector3(0.11, 0.4, 0))
	_part(body, _capsule(0.24, 0.8), look.shirt, Vector3(0, 1.05, 0))
	_part(body, _capsule(0.075, 0.6), look.shirt, Vector3(-0.31, 1.05, 0), 0.17)
	_part(body, _capsule(0.075, 0.6), look.shirt, Vector3(0.31, 1.05, 0), -0.17)
	if look.get("apron") != null:
		_part(body, _box(Vector3(0.4, 0.5, 0.04)), look.apron, Vector3(0, 0.92, -0.24))
	var head := _part(body, _sphere(0.19), look.skin, Vector3(0, 1.6, 0))
	var hair := _part(head, _sphere(0.205, true), look.hair, Vector3(0, 0.02, 0.02))
	hair.name = "Hair"
	if look.get("long_hair", false):
		_part(head, _box(Vector3(0.34, 0.3, 0.12)), look.hair, Vector3(0, -0.15, 0.14))
	if look.get("hat") != null:
		_part(head, _cylinder(0.3, 0.3, 0.03), look.hat, Vector3(0, 0.15, 0))
		_part(head, _cylinder(0.16, 0.18, 0.16), look.hat, Vector3(0, 0.24, 0))
	for x in [-0.07, 0.07]:
		_part(head, _sphere(0.025), Color(0.1, 0.09, 0.09), Vector3(x, 0.01, -0.175))
	return body


static func _part(parent: Node3D, mesh: PrimitiveMesh, color: Color, pos: Vector3, roll: float = 0.0) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.z = roll
	parent.add_child(mi)
	return mi


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 8
	m.rings = 2
	return m


static func _sphere(radius: float, hemi: bool = false) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 10
	m.rings = 5
	m.is_hemisphere = hemi
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _cylinder(bottom: float, top: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = 10
	m.rings = 1
	return m
