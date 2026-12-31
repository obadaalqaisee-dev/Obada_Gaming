class_name RigUtil
## Skeletons come from two sources whose bones point different ways, so offsets are given in the
## character's own space (Y up, +Z forward, rest pose) and converted once.


static func local_offset(sk: Skeleton3D, bone: int, model_offset: Vector3) -> Vector3:
	return sk.get_bone_global_rest(bone).basis.orthonormalized().inverse() * model_offset


## Hangs a node on a bone at a transform given in the character's rest pose space.
static func attach(sk: Skeleton3D, bone: String, at: Transform3D, node: Node3D) -> void:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	sk.add_child(a)
	node.transform = sk.get_bone_global_rest(sk.find_bone(bone)).affine_inverse() * at
	a.add_child(node)
