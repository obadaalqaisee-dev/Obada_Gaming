class_name Ashen
extends CharacterBody3D
## One of the Ashen: rises or walks in, hunts with the navmesh, attacks, staggers and burns away on death.

signal killed(who: Ashen, head: bool)

enum { SPAWN, CHASE, ATTACK, STAGGER, ROAR, DEAD }

static var _noise: Texture2D
static var _mats := {}

var data: EnemyData
var health := 100.0
var state := SPAWN
var target: Player
var fx: FX
var others: Array[Ashen] = []
var seed_v := randf()
var speed := 1.5
var damage_scale := 1.0

var _model: Node3D
var _anim: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _head: int
var _chest: int
var _sk: Skeleton3D
var _t := 0.0
var _path: PackedVector3Array = []
var _pi := 0
var _repath := 0.0
var _did_hit := false
var _cool := 0.0
var _poise := 0.0
var _walk: StringName
var _voice := 0.0
var _push := Vector3.ZERO
var _stuck := 0.0
var _far := 0.0


static func create(d: EnemyData) -> Ashen:
	var a := Ashen.new()
	a.data = d
	return a


func _ready() -> void:
	add_to_group("ashen")
	collision_layer = 4
	collision_mask = 1
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = data.radius
	s.height = data.height
	c.shape = s
	c.position.y = data.height * 0.5
	add_child(c)
	health = data.health
	_model = (data.models.pick_random() as PackedScene).instantiate()
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false)
	for n: StringName in [&"idle", &"walk_a", &"walk_b", &"run"]:
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_sk = _model.find_child("Skeleton3D", true, false)
	_head = _sk.find_bone("head")
	_chest = _sk.find_bone("spine_03")
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _material(mi.mesh.surface_get_material(i), false))
		mi.set_instance_shader_parameter("seed", seed_v)
		mi.set_instance_shader_parameter("heat", data.heat)
		if "_body" not in String(mi.mesh.surface_get_material(0).resource_name):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_walk = data.walk_anims.pick_random()
	speed = data.speed * randf_range(0.88, 1.15)
	_voice = randf_range(0.5, 5.0)


static func _material(src: BaseMaterial3D, dissolving: bool) -> Material:
	var key := [src, dissolving]
	if _mats.has(key):
		return _mats[key]
	var out: Material
	if "_body" in src.resource_name:
		if _noise == null:
			_noise = load("res://assets/textures/noise.png")
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/ashen_dissolve.gdshader" if dissolving else "res://shaders/ashen.gdshader")
		m.set_shader_parameter("albedo_tex", src.albedo_texture)
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("noise_tex", _noise)
		out = m
	else:
		var h := src.duplicate() as BaseMaterial3D
		h.vertex_color_use_as_albedo = false
		h.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		h.alpha_scissor_threshold = 0.4
		h.cull_mode = BaseMaterial3D.CULL_DISABLED
		out = h
	_mats[key] = out
	return out


## rise: claw out of the ash on the quay instead of walking in from a doorway
func enter(pos: Vector3, rise: bool) -> void:
	global_position = pos
	_face(target.global_position, 1.0, 1.0)
	reset_physics_interpolation()
	if rise:
		state = SPAWN
		_t = _anim.get_animation(&"rise").length
		_anim.play(&"rise")
		fx.burst("rise", pos + Vector3.UP * 0.1)
		Sfx.at(Sfx.variant("zombie", 5), pos, -2.0, randf_range(0.7, 0.9), 0.3)
	elif data.boss:
		state = CHASE
		_anim.play(_walk)
		Sfx.at(&"roar_2", pos, 8.0, 0.65)
	else:
		state = CHASE
		_play_walk(0.0)


func _play_walk(blend := 0.25) -> void:
	_anim.play(_walk, blend, speed / data.anim_speed)
	if blend == 0.0:
		_anim.seek(randf() * _anim.current_animation_length, true)


func head_position() -> Vector3:
	return _sk.global_transform * (_sk.get_bone_global_pose(_head) * Vector3(0, 0.09 * data.height / 1.75, 0))


func chest_position() -> Vector3:
	return _sk.global_transform * _sk.get_bone_global_pose(_chest).origin


func _face(p: Vector3, delta: float, rate := 6.0) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() < 0.05:
		return
	_model.rotation.y = lerp_angle(_model.rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * rate) if rate != 1.0 else 1.0)


func _physics_process(delta: float) -> void:
	if state == DEAD:
		return
	_cool -= delta
	_poise = maxf(0.0, _poise - delta * 18.0)
	_push = _push.lerp(Vector3.ZERO, 1.0 - exp(-delta * 7.0))
	_voice -= delta
	if _voice <= 0.0:
		_voice = randf_range(3.5, 9.0)
		if data.boss:
			Sfx.at(Sfx.variant("roar", 5), global_position, 5.0, randf_range(0.6, 0.75))
		else:
			Sfx.at(Sfx.variant("zombie", 5), chest_position(), -3.0, randf_range(0.85, 1.15), 0.35)
	var to := target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var want := Vector3.ZERO
	match state:
		SPAWN, STAGGER, ROAR:
			_t -= delta
			if _t <= 0.0:
				state = CHASE
				_play_walk()
		CHASE:
			if not target.alive:
				want = _steer(delta, dist) * speed * 0.4 if dist > 2.2 else Vector3.ZERO
				if dist <= 2.2:
					_anim.play(&"idle", 0.4)
			else:
				want = _steer(delta, dist) * speed
				if dist < data.reach and _cool <= 0.0:
					_begin_attack()
		ATTACK:
			_t += delta
			var k := _t / data.attack_time
			if k < data.attack_hit_at:
				_face(target.global_position, delta, 7.0)
				if dist > data.reach * 0.6:
					want = to.normalized() * speed * 0.7
			elif not _did_hit:
				_did_hit = true
				_strike(dist, to)
			if k >= 1.0:
				state = CHASE
				_cool = data.attack_cooldown
				_play_walk()
	velocity = Vector3(want.x + _push.x, velocity.y - 18.0 * delta if not is_on_floor() else -0.4, want.z + _push.z)
	move_and_slide()
	if global_position.y < -3.0:
		global_position = Vector3(0, 0.1, -12)


func _begin_attack() -> void:
	state = ATTACK
	_t = 0.0
	_did_hit = false
	var a: StringName = data.attack_anims.pick_random()
	_anim.play(a, 0.12, _anim.get_animation(a).length / data.attack_time)
	if data.boss:
		Sfx.at(&"roar_4", global_position, 6.0, 0.7)
	else:
		Sfx.at(Sfx.variant("zombie", 5), chest_position(), 1.0, randf_range(1.05, 1.3), 0.2)


func _strike(dist: float, to: Vector3) -> void:
	var facing := Basis(Vector3.UP, _model.rotation.y) * Vector3(0, 0, 1)
	if data.boss:
		var p := global_position + facing * 1.5
		fx.burst("dust", p + Vector3.UP * 0.2)
		fx.burst("rise", p)
		fx.scorch(p, 2.6)
		fx.add_shake(clampf(1.0 - dist / 14.0, 0.0, 0.8))
		Sfx.at(&"explosion_b", p, 2.0, 0.7)
		if target.global_position.distance_to(p) < 2.3:
			target.hurt(data.damage * damage_scale, global_position)
	elif dist < data.reach + 0.25 and facing.dot(to.normalized()) > 0.4:
		target.hurt(data.damage * damage_scale, global_position)


## Direct pursuit with a clear line, otherwise a staggered navmesh path, plus crowd separation.
func _steer(delta: float, dist: float) -> Vector3:
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.35 + randf() * 0.25 + clampf(dist * 0.02, 0.0, 0.5)
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, target.global_position + Vector3.UP * 0.5, 1)
		if dist < 9.0 and get_world_3d().direct_space_state.intersect_ray(q).is_empty() and _stuck < 0.6:
			_path = []
		else:
			_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, target.global_position, true)
			_pi = 1
	var goal := target.global_position
	if _pi < _path.size():
		goal = _path[_pi]
		if Vector2(goal.x - global_position.x, goal.z - global_position.z).length() < 0.5:
			_pi += 1
	var d := goal - global_position
	d.y = 0.0
	d = d.normalized()
	var sep := Vector3.ZERO
	for o in others:
		if o == self or o.state == DEAD:
			continue
		var g := global_position - o.global_position
		var need := data.radius + o.data.radius + 0.28
		var l := Vector2(g.x, g.z).length()
		if l < need and l > 0.001:
			sep += Vector3(g.x, 0, g.z) / l * (1.0 - l / need)
	var moved := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	_stuck = _stuck + delta if moved < speed * 0.25 and dist > data.reach else maxf(0.0, _stuck - delta * 2.0)
	if _stuck > 1.2:
		sep += Vector3(d.z, 0, -d.x) * (1.0 if seed_v > 0.5 else -1.0)
	var dir := (d + sep * 1.5).normalized()
	_face(global_position + dir, delta, 7.0)
	if dist < data.reach * 0.75:
		return sep * 0.8
	return dir


## Applies damage; returns true when this hit kills.
func hurt(amount: float, dir: Vector3, at: Vector3, head: bool, knock: float) -> bool:
	if state == DEAD:
		return false
	health -= amount
	_poise += amount * (1.6 if head else 1.0)
	_push += Vector3(dir.x, 0, dir.z).normalized() * knock * (0.15 if data.boss else 0.9)
	fx.burst("ash", at, -dir)
	fx.burst("ember", at, -dir)
	var glow := data.heat + (1.0 - clampf(health / data.health, 0.0, 1.0)) * 0.7
	for m in _meshes:
		m.set_instance_shader_parameter("heat", glow)
	if health <= 0.0:
		_die(dir, head)
		return true
	if _poise >= data.stagger_at and state != SPAWN:
		_poise = 0.0
		var clip: StringName = &"stagger" if amount > 40.0 or data.boss else [&"hit_l", &"hit_r"].pick_random()
		state = STAGGER
		_t = _anim.get_animation(clip).length * (0.9 if clip == &"stagger" else 0.8)
		_anim.play(clip, 0.06)
		Sfx.at(Sfx.variant("flesh", 4), at, -4.0, randf_range(0.8, 1.1), 0.08)
	return false


func _die(dir: Vector3, head: bool) -> void:
	state = DEAD
	collision_layer = 0
	remove_from_group("ashen")
	var facing := Basis(Vector3.UP, _model.rotation.y) * Vector3(0, 0, 1)
	_anim.play(&"death_back" if facing.dot(dir) < 0.15 else &"death_fwd", 0.08, randf_range(0.95, 1.2))
	Sfx.at(Sfx.variant("flesh", 4), global_position + Vector3.UP, 0.0, randf_range(0.7, 0.9), 0.05)
	if data.boss:
		Sfx.at(&"roar_3", global_position, 9.0, 0.55)
	killed.emit(self, head)
	for m in _meshes:
		if "_body" in String(m.mesh.surface_get_material(0).resource_name):
			for i in m.mesh.get_surface_count():
				m.set_surface_override_material(i, _material(m.mesh.surface_get_material(i), true))
	var tw := create_tween()
	tw.tween_interval(1.15)
	tw.tween_callback(func() -> void:
		fx.burst("ember", global_position + Vector3.UP * 0.25)
		for m in _meshes:
			if "_body" not in String(m.mesh.surface_get_material(0).resource_name):
				m.visible = false)
	tw.tween_method(func(v: float) -> void:
		for m in _meshes:
			m.set_instance_shader_parameter("dissolve", v)
			m.set_instance_shader_parameter("heat", 1.0 - v), 0.0, 1.0, 1.5)
	tw.tween_callback(queue_free)
