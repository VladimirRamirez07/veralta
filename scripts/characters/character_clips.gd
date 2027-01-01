class_name CharacterClips
extends RefCounted
## Animaciones que no trae la Universal Animation Library y que Veralta
## necesita: trepar y planear. Se arman al vuelo sobre el mismo esqueleto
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
	return lib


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
