class_name PlayerAnimator
extends Node
## Builds Layth's AnimationTree: legs from a blend space, arms from the weapon layer, one-shots on top.

const LOOPS := ["idle", "run_f", "run_b", "run_l", "run_r", "sprint", "aim_rifle", "aim_pistol", "low_rifle", "low_pistol", "cheer"]
const UPPER := ["spine_02", "spine_03", "neck_01", "head", "clavicle", "upperarm", "lowerarm", "hand", "thumb", "index", "middle", "ring", "pinky", "weapon"]
## Ground speed (m/s) at which each clip plays without sliding.
const SPEED := {"run_f": 4.03, "sprint": 7.5, "run_b": 2.68, "run_l": 2.96, "run_r": 2.96}

var tree: AnimationTree
var player: AnimationPlayer
var _fire: AnimationNodeAnimation
var _reload: AnimationNodeAnimation
var _full: AnimationNodeAnimation
var _loco := Vector2.ZERO
var _rate := 1.0
var _stance := "rifle"
var _aim := 0.0


func setup(model: Node3D) -> void:
	player = model.find_child("AnimationPlayer", true, false)
	for n: String in LOOPS:
		player.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	tree = AnimationTree.new()
	tree.root_node = NodePath("../" + String(model.name))
	var bt := AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace2D.new()
	bs.min_space = Vector2(-1, -1)
	bs.max_space = Vector2(1, 2)
	bs.sync = true
	for p: Array in [["idle", Vector2.ZERO], ["run_f", Vector2(0, 1)], ["run_b", Vector2(0, -1)], ["run_l", Vector2(-1, 0)], ["run_r", Vector2(1, 0)], ["sprint", Vector2(0, 2)]]:
		bs.add_blend_point(_clip(p[0]), p[1], -1, p[0])
	bt.add_node("loco", bs)
	bt.add_node("rate", AnimationNodeTimeScale.new())
	bt.connect_node("rate", 0, "loco")
	var paths := _upper_paths()
	for s: String in ["rifle", "pistol"]:
		bt.add_node("low_" + s, _clip("low_" + s))
		bt.add_node("aim_" + s, _clip("aim_" + s))
		bt.add_node("mix_" + s, AnimationNodeBlend2.new())
		bt.connect_node("mix_" + s, 0, "low_" + s)
		bt.connect_node("mix_" + s, 1, "aim_" + s)
	bt.add_node("stance", AnimationNodeBlend2.new())
	bt.connect_node("stance", 0, "mix_rifle")
	bt.connect_node("stance", 1, "mix_pistol")
	bt.add_node("upper", _filtered(AnimationNodeBlend2.new(), paths))
	bt.connect_node("upper", 0, "rate")
	bt.connect_node("upper", 1, "stance")
	_fire = _clip("fire_rifle")
	_reload = _clip("reload_rifle")
	_full = _clip("hit")
	_shot(bt, "fire", _fire, "upper", paths, 0.02, 0.08)
	bt.add_node("reload_rate", AnimationNodeTimeScale.new())
	bt.add_node("reload_clip", _reload)
	bt.connect_node("reload_rate", 0, "reload_clip")
	var rs := _filtered(AnimationNodeOneShot.new(), paths) as AnimationNodeOneShot
	rs.fadein_time = 0.12
	rs.fadeout_time = 0.18
	bt.add_node("reload", rs)
	bt.connect_node("reload", 0, "fire")
	bt.connect_node("reload", 1, "reload_rate")
	_shot(bt, "full", _full, "reload", [], 0.06, 0.14)
	bt.connect_node("output", 0, "full")
	tree.tree_root = bt
	model.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.active = true
	tree.set("parameters/upper/blend_amount", 1.0)


func _clip(n: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = n
	return a


func _upper_paths() -> Array[NodePath]:
	var out: Array[NodePath] = []
	var a := player.get_animation("idle")
	for i in a.get_track_count():
		var p := a.track_get_path(i)
		for u: String in UPPER:
			if p.get_concatenated_subnames().begins_with(u) and p not in out:
				out.append(p)
	return out


func _filtered(n: AnimationNode, paths: Array[NodePath]) -> AnimationNode:
	n.filter_enabled = true
	for p in paths:
		n.set_filter_path(p, true)
	return n


func _shot(bt: AnimationNodeBlendTree, id: String, clip: AnimationNodeAnimation, under: String, paths: Array[NodePath], fin: float, fout: float) -> void:
	var s := AnimationNodeOneShot.new()
	s.fadein_time = fin
	s.fadeout_time = fout
	if not paths.is_empty():
		_filtered(s, paths)
	bt.add_node(id + "_clip", clip)
	bt.add_node(id, s)
	bt.connect_node(id, 0, under)
	bt.connect_node(id, 1, id + "_clip")


## local_velocity: x right, y forward, in m/s relative to the body.
func locomotion(local_velocity: Vector2, sprinting: bool, delta: float) -> void:
	var speed := local_velocity.length()
	var goal := Vector2.ZERO
	var rate := 1.0
	if speed > 0.25:
		var d := local_velocity / speed
		var ref: float = lerpf(SPEED.run_l, SPEED.run_f if d.y > 0.0 else SPEED.run_b, absf(d.y))
		goal = d * clampf(speed / (ref * 0.62), 0.0, 1.0)
		if sprinting and d.y > 0.7:
			goal = Vector2(d.x * 0.3, 1.65)
			ref = lerpf(SPEED.run_f, SPEED.sprint, 0.65)
		rate = clampf(speed / ref, 0.7, 1.7)
	_loco = _loco.lerp(goal, 1.0 - exp(-delta * 11.0))
	_rate = lerpf(_rate, rate, 1.0 - exp(-delta * 9.0))
	tree.set("parameters/loco/blend_position", _loco)
	tree.set("parameters/rate/scale", _rate)


func aim(amount: float, stance: String, delta: float) -> void:
	_aim = lerpf(_aim, amount, 1.0 - exp(-delta * 14.0))
	tree.set("parameters/mix_rifle/blend_amount", _aim)
	tree.set("parameters/mix_pistol/blend_amount", _aim)
	tree.set("parameters/stance/blend_amount", 1.0 if stance == "pistol" else 0.0)


func aim_weight() -> float:
	return _aim


func fire(clip: StringName) -> void:
	_fire.animation = clip
	tree.set("parameters/fire/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func reload(clip: StringName, time: float) -> void:
	_reload.animation = clip
	tree.set("parameters/reload_rate/scale", player.get_animation(clip).length / time)
	tree.set("parameters/reload/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func cancel_reload() -> void:
	tree.set("parameters/reload/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func full_body(clip: StringName) -> void:
	_full.animation = clip
	tree.set("parameters/full/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Leaves the tree for a scripted pose such as death or the ending.
func direct(clip: StringName, blend := 0.15) -> void:
	tree.active = false
	player.play(clip, blend)


## Hands control back to the tree after direct().
func revive() -> void:
	player.stop()
	tree.active = true
	_aim = 0.0
	_loco = Vector2.ZERO
	for s: String in ["fire", "reload", "full"]:
		tree.set("parameters/%s/request" % s, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
