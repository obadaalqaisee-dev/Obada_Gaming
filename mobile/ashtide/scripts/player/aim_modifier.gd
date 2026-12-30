class_name AimModifier
extends SkeletonModifier3D
## Bends the spine so the upper body follows the camera pitch and adds recoil after the animation pass.

var pitch := 0.0
var yaw := 0.0
var weight := 0.0
var _bones: PackedInt32Array = []


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _bones.is_empty():
		for b: String in ["spine_01", "spine_02", "spine_03"]:
			_bones.append(sk.find_bone(b))
	if weight < 0.01:
		return
	# The model faces +Z, so a positive pitch rotates around -X.
	var r := Basis(Vector3.UP, yaw * weight / 3.0) * Basis(Vector3.RIGHT, -pitch * weight / 3.0)
	for b in _bones:
		var g := sk.get_bone_global_pose(b)
		g.basis = r * g.basis
		sk.set_bone_global_pose(b, g)
