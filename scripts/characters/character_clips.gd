class_name CharacterClips
extends RefCounted
## Animaciones que no trae la Universal Animation Library y que Veralta
## necesita: trepar, planear, subir y caer en un salto, y aterrizar (suave y
## fuerte, cortos para que Lia pueda seguir caminando enseguida). Se arman al vuelo sobre el mismo esqueleto
## humanoide. Cada clip parte de una pose de la libreria y apunta algunos
## huesos hacia direcciones dadas en el espacio del modelo (el personaje mira
## hacia +Z, arriba es +Y), con cinematica directa para pasar de direcciones
## a rotaciones locales. Asi el clip sirve para cualquier cuerpo importado con
## el mismo mapa de huesos.

const SKELETON_PATH := "%GeneralSkeleton"

## Cadenas que se apuntan: hueso -> hueso hijo que marca su direccion.
const CHILD := {
	"LeftUpperArm": "LeftLowerArm", "LeftLowerArm": "LeftHand",
	"RightUpperArm": "RightLowerArm", "RightLowerArm": "RightHand",
	"LeftUpperLeg": "LeftLowerLeg", "LeftLowerLeg": "LeftFoot",
	"RightUpperLeg": "RightLowerLeg", "RightLowerLeg": "RightFoot",
}


## Libreria con "Climb" y "Glide", armada sobre el esqueleto de skeleton.
static func build(library: AnimationLibrary, skeleton: Skeleton3D) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	lib.add_animation("Climb", _climb(library, skeleton))
	lib.add_animation("Glide", _glide(library, skeleton))
	lib.add_animation("Rise", _rise(library, skeleton))
	lib.add_animation("Fall", _fall(library, skeleton))
	lib.add_animation("Land_Soft", _land(library, 0.42, 0.5))
	lib.add_animation("Land_Hard", _land(library, 0.75, 1.0))
	return lib


## Subiendo en un salto: la pose de despegue, con una rodilla arriba.
static func _rise(library: AnimationLibrary, skeleton: Skeleton3D) -> Animation:
	var pose := sample_pose(library.get_animation("Jump_Start"), 0.5)
	var arms := {
		"LeftUpperArm": Vector3(0.3, -0.45, 0.5).normalized(),
		"LeftLowerArm": Vector3(0.1, 0.55, 0.55).normalized(),
		"RightUpperArm": Vector3(-0.35, -0.8, -0.3).normalized(),
		"RightLowerArm": Vector3(-0.15, -0.6, 0.35).normalized(),
	}
	var a := _aimed(skeleton, pose, arms)
	return clip_from_poses([[0.0, a], [0.6, a]], 0.6, true)


## Cayendo: piernas listas para recibir el suelo y brazos abiertos a media
## altura para equilibrarse, con un leve vaiven.
static func _fall(library: AnimationLibrary, skeleton: Skeleton3D) -> Animation:
	var base := sample_pose(library.get_animation("Jump"), 0.4)
	var keys: Array = []
	for k in 3:
		var w := 0.08 * sin(PI * k)
		var dirs := {
			"LeftUpperArm": Vector3(0.8, -0.35 + w, 0.15).normalized(),
			"LeftLowerArm": Vector3(0.45, 0.35 + w, 0.35).normalized(),
			"RightUpperArm": Vector3(-0.8, -0.35 - w, 0.15).normalized(),
			"RightLowerArm": Vector3(-0.45, 0.35 - w, 0.35).normalized(),
			"LeftUpperLeg": Vector3(0.08, -0.8, 0.45).normalized(),
			"LeftLowerLeg": Vector3(0.03, -1.0, -0.05).normalized(),
			"RightUpperLeg": Vector3(-0.08, -1.0, 0.1).normalized(),
			"RightLowerLeg": Vector3(-0.03, -1.0, -0.3).normalized(),
		}
		keys.append([0.5 * k, _aimed(skeleton, base, dirs)])
	return clip_from_poses(keys, 1.0, true)


## Aterrizaje: baja hasta depth de la flexion de Jump_Land y se endereza a
## la pose de quieta en length segundos.
static func _land(library: AnimationLibrary, length: float, depth: float) -> Animation:
	var land := library.get_animation("Jump_Land")
	var idle := sample_pose(library.get_animation("Idle"), 0.0)
	var touch := blend_poses(idle, sample_pose(land, 0.05), 0.9)
	var crouch := blend_poses(idle, sample_pose(land, 0.28), depth)
	var rise := blend_poses(idle, sample_pose(land, 0.55), depth * 0.6)
	return clip_from_poses([[0.0, touch], [length * 0.25, crouch], [length * 0.6, rise], [length, idle]], length, false)


## Pose de una animacion en un tiempo: rotaciones locales por hueso y la
## posicion de la cadera.
static func sample_pose(anim: Animation, time: float) -> Dictionary:
	var rot := {}
	var hips := Vector3.ZERO
	for i in anim.get_track_count():
		var bone := String(anim.track_get_path(i)).get_slice(":", 1)
		if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			rot[bone] = anim.rotation_track_interpolate(i, time)
		elif anim.track_get_type(i) == Animation.TYPE_POSITION_3D and bone == "Hips":
			hips = anim.position_track_interpolate(i, time)
	return {"rot": rot, "hips": hips}


## Mezcla dos poses (0 = a, 1 = b).
static func blend_poses(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	var rot := {}
	for bone in a.rot:
		rot[bone] = (a.rot[bone] as Quaternion).slerp(b.rot.get(bone, a.rot[bone]), weight)
	for bone in b.rot:
		if not rot.has(bone):
			rot[bone] = b.rot[bone]
	return {"rot": rot, "hips": (a.hips as Vector3).lerp(b.hips, weight)}


## Una pose con algunos huesos apuntados hacia direcciones del modelo.
static func _aimed(skeleton: Skeleton3D, pose: Dictionary, dirs: Dictionary) -> Dictionary:
	var local: Dictionary = (pose.rot as Dictionary).duplicate()
	for bone in ["LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg"]:
		if dirs.has(bone) and skeleton.find_bone(bone) >= 0:
			local[bone] = _aim(skeleton, local, bone, dirs[bone])
	return {"rot": local, "hips": pose.hips}


## Clip a partir de poses clave: [[tiempo, pose], ...].
static func clip_from_poses(keys: Array, length: float, loop: bool) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tracks := {}
	var hips_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hips_track, "%s:Hips" % SKELETON_PATH)
	for key in keys:
		var pose: Dictionary = key[1]
		for bone in pose.rot:
			if not tracks.has(bone):
				var idx := anim.add_track(Animation.TYPE_ROTATION_3D)
				anim.track_set_path(idx, "%s:%s" % [SKELETON_PATH, bone])
				tracks[bone] = idx
			anim.rotation_track_insert_key(tracks[bone], key[0], pose.rot[bone])
		anim.position_track_insert_key(hips_track, key[0], pose.hips)
	return anim


## Trepar: brazos que se estiran hacia arriba por turnos y rodillas que suben.
static func _climb(library: AnimationLibrary, skeleton: Skeleton3D) -> Animation:
	var base := library.get_animation("Idle")
	var length := 1.2
	var keys: Array = []
	for k in 5:
		var t := length * k / 4.0
		var phase := TAU * k / 4.0
		var l := sin(phase)
		var r := -l
		var dirs := {
			"LeftUpperArm": Vector3(0.35, 0.75 + 0.25 * l, 0.35).normalized(),
			"LeftLowerArm": Vector3(0.15, 0.85 + 0.15 * l, 0.25 - 0.2 * l).normalized(),
			"RightUpperArm": Vector3(-0.35, 0.75 + 0.25 * r, 0.35).normalized(),
			"RightLowerArm": Vector3(-0.15, 0.85 + 0.15 * r, 0.25 - 0.2 * r).normalized(),
			"LeftUpperLeg": Vector3(0.12, -0.75 + 0.35 * maxf(r, 0.0), 0.35 + 0.35 * maxf(r, 0.0)).normalized(),
			"LeftLowerLeg": Vector3(0.05, -1.0, -0.15 + 0.1 * r).normalized(),
			"RightUpperLeg": Vector3(-0.12, -0.75 + 0.35 * maxf(l, 0.0), 0.35 + 0.35 * maxf(l, 0.0)).normalized(),
			"RightLowerLeg": Vector3(-0.05, -1.0, -0.15 + 0.1 * l).normalized(),
		}
		keys.append([t, dirs])
	return _make(base, 0.0, skeleton, keys, length, ["Spine", "Chest"], -0.12)


## Planear: colgada de la barra del velero, brazos arriba y piernas juntas
## que se mecen un poco.
static func _glide(library: AnimationLibrary, skeleton: Skeleton3D) -> Animation:
	var base := library.get_animation("Jump")
	var length := 2.0
	var keys: Array = []
	for k in 5:
		var t := length * k / 4.0
		var sway := sin(TAU * k / 4.0)
		var dirs := {
			"LeftUpperArm": Vector3(0.28, 0.95, 0.05).normalized(),
			"LeftLowerArm": Vector3(0.05, 1.0, 0.08).normalized(),
			"RightUpperArm": Vector3(-0.28, 0.95, 0.05).normalized(),
			"RightLowerArm": Vector3(-0.05, 1.0, 0.08).normalized(),
			"LeftUpperLeg": Vector3(0.06, -1.0, 0.08 + 0.12 * sway).normalized(),
			"LeftLowerLeg": Vector3(0.02, -1.0, -0.25 + 0.1 * sway).normalized(),
			"RightUpperLeg": Vector3(-0.06, -1.0, 0.08 - 0.12 * sway).normalized(),
			"RightLowerLeg": Vector3(-0.02, -1.0, -0.25 - 0.1 * sway).normalized(),
		}
		keys.append([t, dirs])
	return _make(base, 0.2, skeleton, keys, length, [], 0.0)


## Arma el clip: pose base de la libreria y, en cada tiempo, los huesos
## apuntados hacia sus direcciones. lean inclina la columna hacia adelante.
static func _make(base: Animation, base_time: float, skeleton: Skeleton3D, keys: Array, length: float, spine: Array, lean: float) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR
	# Pose base: la rotacion local de cada hueso en base_time.
	var pose := {}
	var hips_position := Vector3.ZERO
	for i in base.get_track_count():
		var path := String(base.track_get_path(i))
		var bone := path.get_slice(":", 1)
		if base.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			pose[bone] = base.rotation_track_interpolate(i, base_time)
		elif base.track_get_type(i) == Animation.TYPE_POSITION_3D and bone == "Hips":
			hips_position = base.position_track_interpolate(i, base_time)
	var tracks := {}
	for bone in pose:
		var idx := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(idx, "%s:%s" % [SKELETON_PATH, bone])
		tracks[bone] = idx
	var hips_track := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(hips_track, "%s:Hips" % SKELETON_PATH)
	anim.position_track_insert_key(hips_track, 0.0, hips_position)
	for key in keys:
		var t: float = key[0]
		var dirs: Dictionary = key[1]
		var local := pose.duplicate()
		for bone in spine:
			if local.has(bone):
				local[bone] = Quaternion(Vector3.RIGHT, lean) * local[bone]
		# Se apunta de la raiz a la punta para que cada hueso use la pose
		# ya corregida de su padre.
		for bone in ["LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm", "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg"]:
			if dirs.has(bone) and skeleton.find_bone(bone) >= 0:
				local[bone] = _aim(skeleton, local, bone, dirs[bone])
		for bone in local:
			if tracks.has(bone):
				anim.rotation_track_insert_key(tracks[bone], t, local[bone])
	return anim


## Rotacion local de bone para que apunte hacia dir (espacio del modelo).
static func _aim(skeleton: Skeleton3D, local: Dictionary, bone: String, dir: Vector3) -> Quaternion:
	var idx := skeleton.find_bone(bone)
	var child := skeleton.find_bone(CHILD[bone])
	var parent_global := _global_rotation(skeleton, local, skeleton.get_bone_parent(idx))
	var bone_global := parent_global * (local.get(bone, skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()) as Quaternion)
	var child_offset := skeleton.get_bone_rest(child).origin
	var current := (bone_global * child_offset).normalized()
	var delta := Quaternion(current, dir.normalized())
	return (parent_global.inverse() * delta * bone_global).normalized()


static func _global_rotation(skeleton: Skeleton3D, local: Dictionary, idx: int) -> Quaternion:
	var q := Quaternion.IDENTITY
	var chain: Array[int] = []
	while idx >= 0:
		chain.push_front(idx)
		idx = skeleton.get_bone_parent(idx)
	for b in chain:
		var name := skeleton.get_bone_name(b)
		var r: Quaternion = local.get(name, skeleton.get_bone_rest(b).basis.get_rotation_quaternion())
		q = q * r
	return q
