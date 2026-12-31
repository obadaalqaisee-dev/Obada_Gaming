class_name Ashen
extends CharacterBody3D
## One of the Ashen. It walks toward the last thing it saw or heard, searches when it finds nothing, and
## barks once when it spots its target, so the player can always tell what it knows.

signal killed(who: Ashen, head: bool)
signal called(who: Ashen)
signal threw(e: EmberShot)

enum { SPAWN, CHASE, ATTACK, STAGGER, ROAR, DEAD, SEARCH, CHARGE, CALL }

const FORGET := 2.5             ## seconds it keeps heading for the target after losing sight
const SEARCH_TIME := 7.0
const MAX_THROWERS := 2         ## throws in the air at once, so distance never becomes a barrage

static var _noise: Texture2D
static var _mats := {}

var data: EnemyData
var health := 100.0
var state := SPAWN
var target: Player
var prey: Array[Player] = []    ## everyone it may go for; target is the current choice
var last_by: Player             ## who hurt it last
var dealt := {}                 ## Player -> damage done, for sharing the reward
var full_health := 100.0
var fx: FX
var others: Array[Ashen] = []
var seed_v := randf()
var speed := 1.5
var damage_scale := 1.0
var shore := INF                ## it does not go past this z: the Ashen fear the water
var post: GeneratorPost         ## a thing it would rather break than chase people; null for most
var fell_to := Vector3.ZERO     ## the way the last blow pushed
var post_blow := 10.0           ## what one hit does to it

var _model: Node3D
var _anim: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _head: int
var _chest: int
var _head_up := Vector3.ZERO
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
var alert := false              ## has its target; false while wandering or searching
var known := Vector3.ZERO       ## where it believes the target is
var _unseen := 0.0
var _look := randf() * 0.2
var _search := 0.0
var _spot := Vector3.INF        ## where it is looking while searching
var _flank := 0.0               ## -1, 0 or 1: side it circles on
var _charge_cd := 4.0
var _charge_dir := Vector3.ZERO
var _rammed := false
var _call_cd := 5.0
var _called := false
var _owed := 0.0
var _tick := randi() % 6


static var _stock := {}         ## PackedScene -> bodies made ahead of time, and those that have been used
const SHELF := 5                ## used bodies kept of each model

var _from: PackedScene
var _home := Vector3.ZERO
var look_index := -1            ## which of the kind's models; -1 picks one
var puppet := false             ## lives on the host's phone: follows track
var track := NetTrack.new()
var _code := -1                 ## animation the host last named
var _shown_rate := 1.0
var _at_post := false           ## going for the post right now


static func _take(scene: PackedScene) -> Node3D:
	var shelf: Array = _stock.get(scene, [])
	return shelf.pop_back() if not shelf.is_empty() else scene.instantiate()


## Makes one missing body at most, so a quiet frame pays for it and not the frame of a spawn.
static func stock_up(kinds: Array, each := 2) -> void:
	for d: EnemyData in kinds:
		for m in d.models:
			var shelf: Array = _stock.get_or_add(m, [])
			if shelf.size() < (1 if d.boss else each):
				shelf.append(m.instantiate())
				return


static func clear_stock() -> void:
	for shelf: Array in _stock.values():
		for n: Node in shelf:
			n.free()
	_stock.clear()


## Far bodies move at a third or half of the frame rate; nobody can tell at that size.
func _process(delta: float) -> void:
	_owed += delta
	_tick += 1
	var every := 1
	if fx.camera:
		var d := fx.camera.global_position.distance_squared_to(global_position)
		every = 3 if d > 480.0 else (2 if d > 170.0 else 1)
	if _tick % every == 0:
		_anim.advance(_owed)
		_owed = 0.0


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
	if look_index < 0 or look_index >= data.models.size():
		look_index = randi() % data.models.size()
	_from = data.models[look_index]
	_model = _take(_from)
	add_child(_model)
	_anim = _model.find_child("AnimationPlayer", true, false)
	for n: StringName in [&"idle", &"walk_a", &"walk_b", &"run"]:
		_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_sk = _model.find_child("Skeleton3D", true, false)
	_head = _sk.find_bone("head")
	_chest = _sk.find_bone("spine_03")
	_head_up = RigUtil.local_offset(_sk, _head, Vector3(0, 0.09 * data.height / 1.75, 0.02))
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(mi)
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _material(mi.mesh.surface_get_material(i), false))
		mi.set_instance_shader_parameter("seed", seed_v)
		mi.set_instance_shader_parameter("heat", data.heat)
		mi.set_instance_shader_parameter("dissolve", 0.0)
		mi.visible = true
		if "_body" not in String(mi.mesh.surface_get_material(0).resource_name):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_walk = data.walk_anims.pick_random()
	speed = data.speed * randf_range(0.88, 1.15)
	_voice = randf_range(0.5, 5.0)
	if randf() < data.flank_chance:
		_flank = 1.0 if randf() < 0.5 else -1.0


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
	_home = pos
	# the tide carries them toward the living, roughly
	known = target.global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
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
	_anim.play(_walk, blend, _pace() * speed / data.anim_speed)
	if blend == 0.0:
		_anim.seek(randf() * _anim.current_animation_length, true)


func _pace() -> float:
	return 1.0 if alert or data.boss or _at_post else 0.72


# ------------------------------------------------------------ senses
func _sense(delta: float, dist: float) -> void:
	_unseen += delta
	_look -= delta
	if _look > 0.0:
		return
	_look = 0.2
	_pick_target()
	if not target.alive or state == SPAWN:
		return
	var eye := head_position()
	var to := target.chest_position() - eye
	var facing := Basis(Vector3.UP, _model.rotation.y) * Vector3(0, 0, 1)
	var limit := data.view_angle if not alert else 110.0
	if dist < data.view_range and (rad_to_deg(facing.angle_to(Vector3(to.x, 0, to.z))) < limit or dist < 2.6) \
			and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + to, 1)).is_empty():
		_notice(true)
	elif alert and _unseen > FORGET:
		alert = false                          # lost: go and look where it last was
		_play_walk()


## Goes for whoever is nearest and still standing, but does not flip between two people at equal range.
func _pick_target() -> void:
	if prey.size() < 2 or state in [ATTACK, ROAR, CHARGE, CALL]:
		return
	var best := target
	var score := INF
	for p in prey:
		if not p.alive:
			continue
		var v := p.global_position.distance_to(global_position) - (2.5 if p == target else 0.0)
		if v < score:
			score = v
			best = p
	target = best


## Sees the target, or is told about it by a neighbour that does.
func _notice(call_others: bool) -> void:
	known = target.global_position
	_unseen = 0.0
	if alert:
		return
	alert = true
	if state == SEARCH:
		state = CHASE
	if state == CHASE:
		_play_walk()
	if call_others:
		Sfx.at(&"roar_5" if data.boss else Sfx.variant("zombie", 5), global_position + Vector3.UP * 1.5, 4.0, randf_range(1.15, 1.35), 0.5)
		for o in others:
			if o != self and o.state != DEAD and not o.alert and o.global_position.distance_to(global_position) < 7.0:
				o._notice(false)


func hear(at: Vector3) -> void:
	if alert or state == DEAD:
		return
	known = at + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	_search = 0.0
	if state == SEARCH:
		state = CHASE
		_play_walk()


func _begin_search() -> void:
	state = SEARCH
	_search = SEARCH_TIME * randf_range(0.7, 1.2)
	_spot = Vector3.INF
	_t = randf_range(0.8, 1.6)
	_anim.play(&"idle", 0.35, 1.3)


## Looks around, shuffles to a nearby spot, looks again. Then the tide pulls it on toward the living.
func _search_step(delta: float) -> Vector3:
	_search -= delta
	if _search <= 0.0:
		known = target.global_position + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
		state = CHASE
		_play_walk()
		return Vector3.ZERO
	if _spot == Vector3.INF:
		_t -= delta
		_model.rotation.y += sin(_search * 2.2) * delta * 1.1
		if _t <= 0.0:
			var a := randf() * TAU
			_spot = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, known + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 5.5))
			_repath = 0.0
			_play_walk()
		return Vector3.ZERO
	var d := Vector2(_spot.x - global_position.x, _spot.z - global_position.z).length()
	if d < 0.8 or _stuck > 1.0:
		_spot = Vector3.INF
		_t = randf_range(0.7, 1.5)
		_anim.play(&"idle", 0.35, 1.3)
		return Vector3.ZERO
	return _steer(delta, _spot) * speed * 0.6


func head_position() -> Vector3:
	return _sk.global_transform * (_sk.get_bone_global_pose(_head) * _head_up)


func chest_position() -> Vector3:
	return _sk.global_transform * _sk.get_bone_global_pose(_chest).origin


func hit_radius() -> float:
	return data.radius * 0.98 * Difficulty.now().target


func body_height() -> float:
	return data.height


func _face(p: Vector3, delta: float, rate := 6.0) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() < 0.05:
		return
	_model.rotation.y = lerp_angle(_model.rotation.y, atan2(d.x, d.z), 1.0 - exp(-delta * rate) if rate != 1.0 else 1.0)


func _physics_process(delta: float) -> void:
	if state == DEAD:
		return
	if puppet:
		_puppet_step(delta)
		return
	_cool -= delta
	_charge_cd -= delta
	_call_cd -= delta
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
	_sense(delta, dist)
	if post and state in [CHASE, SEARCH]:
		_at_post = post.health > 0.0 and (dist > DefenseRules.NEAR or not target.alive)
		if _at_post and state == SEARCH:
			state = CHASE
			_play_walk()
	if _at_post:
		to = (post.global_position - global_position) * Vector3(1, 0, 1)
		dist = maxf(0.0, to.length() - GeneratorPost.RADIUS)
	if data.ranged and state == ATTACK and not _did_hit:
		_glow(data.heat + 1.6 * _t / (data.attack_time * data.attack_hit_at))
	var want := Vector3.ZERO
	match state:
		SPAWN, STAGGER:
			_t -= delta
			if _t <= 0.0:
				state = CHASE
				_play_walk()
		ROAR:                                      # the warning before a rush
			_t -= delta
			_face(target.global_position, delta, 5.0)
			if _t <= 0.0:
				_begin_charge()
		CHARGE:
			want = _charge_step(delta)
		CALL:
			_t -= delta
			_glow(data.heat + 1.4 * sin(clampf(_t / 2.4, 0.0, 1.0) * PI))
			if not _called and _t < 1.2:
				_called = true
				called.emit(self)
			if _t <= 0.0:
				_call_cd = data.call_every
				state = CHASE
				_play_walk()
		SEARCH:
			want = _search_step(delta)
		CHASE:
			if not target.alive and not _at_post:
				want = _steer(delta, target.global_position) * speed * 0.4 if dist > 2.2 else Vector3.ZERO
				if dist <= 2.2:
					_anim.play(&"idle", 0.4)
			else:
				want = _hunt(delta, dist, to)
		ATTACK:
			_t += delta
			var k := _t / data.attack_time
			if k < data.attack_hit_at:
				_face(global_position + to, delta, 7.0)
				if dist > data.reach * 0.6 and not data.ranged:
					want = to.normalized() * speed * 0.7
			elif not _did_hit:
				_did_hit = true
				if data.ranged:
					_throw()
				else:
					_strike(dist, to)
			if k >= 1.0:
				state = CHASE
				_cool = data.attack_cooldown
				_play_walk()
	velocity = Vector3(want.x + _push.x, velocity.y - 18.0 * delta if not is_on_floor() else -0.4, want.z + _push.z)
	move_and_slide()
	if global_position.z > shore:
		global_position.z = shore
	if global_position.y < -3.0:
		global_position = _home + Vector3.UP * 0.1          # fell through something: back to where it came in


## Walks the way its kind fights: straight in, around the side, or keeping its distance.
func _hunt(delta: float, dist: float, to: Vector3) -> Vector3:
	if _at_post:                                # each comes at it from its own side
		if dist < data.reach * 0.85:
			_stuck = 0.0
			if _cool <= 0.0:
				_begin_attack()
			else:
				_face(post.global_position, delta, 6.0)
			return Vector3.ZERO
		return _steer(delta, post.global_position - to.normalized() * GeneratorPost.RADIUS) * speed
	if not alert:
		if Vector2(known.x - global_position.x, known.z - global_position.z).length() < 1.4 or _stuck > 2.5:
			_stuck = 0.0
			_begin_search()
			return Vector3.ZERO
		return _steer(delta, known) * speed * _pace()
	if data.ranged:
		return _keep_distance(delta, dist, to)
	if data.calls and _call_cd <= 0.0 and dist > 3.0:
		state = CALL
		_called = false
		_t = 2.4
		_anim.play(&"roar", 0.2, 0.72)
		Sfx.at(&"wail_1", head_position(), 8.0, 0.62)
		return Vector3.ZERO
	if data.charges and _charge_cd <= 0.0 and dist > 5.0 and dist < 13.0 and _unseen < 0.3:
		state = ROAR
		_t = 0.95
		_anim.play(&"roar", 0.12, 1.5)
		Sfx.at(&"roar_4", global_position, 8.0, 0.6)
		return Vector3.ZERO
	if dist < data.reach and _cool <= 0.0:
		_begin_attack()
		return Vector3.ZERO
	var goal := target.global_position
	if _flank != 0.0 and dist > 4.5 and dist < 18.0:
		goal += to.normalized().cross(Vector3.UP) * _flank * minf(6.0, dist * 0.5)
	return _steer(delta, goal) * speed


func _keep_distance(delta: float, dist: float, to: Vector3) -> Vector3:
	var sight := _unseen < 0.3
	if sight and _cool <= 0.0 and dist > 4.0 and dist < data.keep.y + 5.0 and _throwing() < MAX_THROWERS:
		_begin_attack()
		return Vector3.ZERO
	if dist < data.keep.x and sight:               # backs away facing you: rush it to shut it down
		_face(target.global_position, delta, 6.0)
		return -to.normalized() * speed * (1.0 if dist > 3.0 else 0.6)
	if dist > data.keep.y or not sight:
		return _steer(delta, target.global_position) * speed
	_face(target.global_position, delta, 6.0)
	return to.normalized().cross(Vector3.UP) * (1.0 if seed_v > 0.5 else -1.0) * speed * 0.5


func _throwing() -> int:
	var n := 0
	for o in others:
		n += int(o.data.ranged and o.state == ATTACK)
	return n


func _throw() -> void:
	var from := head_position() + Basis(Vector3.UP, _model.rotation.y) * Vector3(0, -0.05, 0.25)
	var e := EmberShot.new()
	e.fx = fx
	e.victims = prey if not prey.is_empty() else [target] as Array[Player]
	e.damage = data.throw_damage * damage_scale
	e.burn = data.burn_time
	get_parent().add_child(e)
	e.global_position = from
	e.reset_physics_interpolation()
	var there := known + target.velocity * Vector3(1, 0, 1) * 0.35       # leads a little; changing direction beats it
	e.velocity = EmberShot.aim(from, there + Vector3.UP * 0.3, data.throw_speed)
	Sfx.at(&"spit_throw", from, 2.0, randf_range(0.9, 1.1))
	threw.emit(e)
	_glow(data.heat)


func _begin_charge() -> void:
	state = CHARGE
	_t = data.charge_time
	_rammed = false
	_charge_dir = (target.global_position - global_position) * Vector3(1, 0, 1)
	_charge_dir = _charge_dir.normalized()
	_anim.play(&"run", 0.12, 1.15)


## Commits to a line. A step aside makes it miss, and a wall leaves it open.
func _charge_step(delta: float) -> Vector3:
	_t -= delta
	_face(global_position + _charge_dir, delta, 12.0)
	var near := target.global_position.distance_to(global_position)
	if not _rammed and near < data.radius + 0.95:
		_rammed = true
		target.hurt(data.damage * 0.8 * damage_scale, global_position)
	var blocked := _t < data.charge_time - 0.25 and Vector2(get_real_velocity().x, get_real_velocity().z).length() < 1.2
	if blocked or _t <= 0.0 or _rammed:
		_charge_cd = data.charge_every
		_cool = 0.5
		state = STAGGER if blocked else CHASE
		if blocked:
			fx.burst("dust", global_position + Vector3.UP)
			fx.add_shake(clampf(0.7 - near / 20.0, 0.0, 0.5))
			Sfx.at(Sfx.variant("metal", 3, 0), global_position, 4.0, 0.6)
			_anim.play(&"stagger", 0.08, 0.7)
			_t = _anim.get_animation(&"stagger").length / 0.7
		else:
			_play_walk()
		return Vector3.ZERO
	return _charge_dir * data.charge_speed


func _glow(v: float) -> void:
	for m in _meshes:
		m.set_instance_shader_parameter("heat", v)


func _begin_attack() -> void:
	state = ATTACK
	_t = 0.0
	_did_hit = false
	var a: StringName = data.attack_anims.pick_random()
	_anim.play(a, 0.12, _anim.get_animation(a).length / data.attack_time)
	if data.boss:
		Sfx.at(&"roar_4", global_position, 6.0, 0.7)
	elif data.ranged:
		Sfx.at(&"spit_charge", global_position + Vector3.UP * 1.6, 3.0, randf_range(0.9, 1.05))
	else:
		Sfx.at(Sfx.variant("zombie", 5), chest_position(), 1.0, randf_range(1.05, 1.3), 0.2)


func _strike(dist: float, to: Vector3) -> void:
	var facing := Basis(Vector3.UP, _model.rotation.y) * Vector3(0, 0, 1)
	if _at_post and dist < data.reach + 0.3:
		post.hurt(post_blow)
		if not data.boss:
			return
	if data.boss:
		var p := global_position + facing * 1.5
		fx.burst("dust", p + Vector3.UP * 0.2)
		fx.burst("rise", p)
		fx.scorch(p, 2.6)
		fx.add_shake(clampf(1.0 - dist / 14.0, 0.0, 0.8))
		Sfx.at(&"explosion_b", p, 2.0, 0.7)
		for q: Player in (prey if not prey.is_empty() else [target] as Array[Player]):
			if q.global_position.distance_to(p) < 2.3:
				q.hurt(data.damage * damage_scale, global_position)
	elif dist < data.reach + 0.25 and facing.dot(to.normalized()) > 0.4:
		target.hurt(data.damage * damage_scale, global_position)


## Direct pursuit with a clear line, otherwise a staggered navmesh path, plus crowd separation.
func _steer(delta: float, to: Vector3) -> Vector3:
	var dist := Vector2(to.x - global_position.x, to.z - global_position.z).length()
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.35 + randf() * 0.25 + clampf(dist * 0.02, 0.0, 0.5)
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, to + Vector3.UP * 0.5, 1)
		if dist < 9.0 and get_world_3d().direct_space_state.intersect_ray(q).is_empty() and _stuck < 0.6:
			_path = []
		else:
			_path = NavigationServer3D.map_get_path(get_world_3d().navigation_map, global_position, to, true)
			_pi = 1
	var goal := to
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
	_stuck = _stuck + delta if moved < speed * 0.25 * _pace() and dist > data.reach else maxf(0.0, _stuck - delta * 2.0)
	if _stuck > 1.2:
		sep += Vector3(d.z, 0, -d.x) * (1.0 if seed_v > 0.5 else -1.0)
	var dir := (d + sep * 1.5).normalized()
	_face(global_position + dir, delta, 7.0)
	if alert and dist < data.reach * 0.75 and not _at_post:
		return sep * 0.8
	return dir


# ------------------------------------------------------------ on a guest's phone
## Comes in where the host says, without looking for anyone.
func appear(pos: Vector3, rise: bool) -> void:
	global_position = pos
	track.clear()
	reset_physics_interpolation()
	if rise:
		state = SPAWN
		_t = _anim.get_animation(&"rise").length
		_anim.play(&"rise")
		_code = SiegeSync.ANIMS.find(&"rise")
		fx.burst("rise", pos + Vector3.UP * 0.1)
		Sfx.at(Sfx.variant("zombie", 5), pos, -2.0, randf_range(0.7, 0.9), 0.3)
	else:
		state = CHASE
		_anim.play(_walk)
		if data.boss:
			Sfx.at(&"roar_2", pos, 8.0, 0.65)


func told(at: float, pos: Vector3, yaw: float, code: int, rate: float, hp: float) -> void:
	track.push(at, pos, yaw, rate, code, 0)
	if absf(hp - health) > 0.5:
		health = hp
		_glow(data.heat + (1.0 - clampf(health / full_health, 0.0, 1.0)) * 0.7)


func _puppet_step(delta: float) -> void:
	_t -= delta
	if state == SPAWN and _t <= 0.0:
		state = CHASE
	_voice -= delta
	if _voice <= 0.0:
		_voice = randf_range(3.5, 9.0)
		if data.boss:
			Sfx.at(Sfx.variant("roar", 5), global_position, 5.0, randf_range(0.6, 0.75))
		else:
			Sfx.at(Sfx.variant("zombie", 5), chest_position(), -3.0, randf_range(0.85, 1.15), 0.35)
	var s := track.sample()
	if s.is_empty():
		return
	velocity = s[5]
	global_position = Vector3(s[0].x, 0.0, s[0].z)
	_model.rotation.y = s[1]
	alert = true
	var code: int = s[3]
	if code == _code:
		return
	_code = code
	if code < 0 or code >= SiegeSync.ANIMS.size():
		return                                       # the last movement has ended; its pose stays
	var a := SiegeSync.ANIMS[code]
	if not _anim.has_animation(a):
		return
	_anim.play(a, 0.12, clampf(track._b[-1][3], 0.1, 4.0))
	state = ATTACK if a in data.attack_anims else (ROAR if a == &"roar" else (STAGGER if a in [&"stagger", &"hit_l", &"hit_r"] else CHASE))
	if state == ATTACK:
		if data.boss:
			Sfx.at(&"roar_4", global_position, 6.0, 0.7)
			get_tree().create_timer(data.attack_time * data.attack_hit_at, false).timeout.connect(_puppet_slam)
		else:
			Sfx.at(&"spit_charge" if data.ranged else Sfx.variant("zombie", 5), chest_position(), 1.0, randf_range(1.0, 1.25), 0.2)
	elif state == ROAR:
		Sfx.at(&"roar_4", global_position, 8.0, 0.6)


func _puppet_slam() -> void:
	if state != ATTACK or not is_inside_tree():
		return
	var p := global_position + Basis(Vector3.UP, _model.rotation.y) * Vector3(0, 0, 1.5)
	fx.burst("dust", p + Vector3.UP * 0.2)
	fx.burst("rise", p)
	fx.scorch(p, 2.6)
	if fx.camera:
		fx.add_shake(clampf(1.0 - fx.camera.global_position.distance_to(p) / 14.0, 0.0, 0.8))
	Sfx.at(&"explosion_b", p, 2.0, 0.7)


## A bullet struck it on this screen. The host decides what that did.
func show_hit(dir: Vector3, at: Vector3) -> void:
	fx.burst("ash", at, -dir)
	fx.burst("ember", at, -dir)


## Applies damage; returns true when this hit kills.
func take_hit(amount: float, dir: Vector3, at: Vector3, head: bool, knock: float, by: Player) -> bool:
	if state == DEAD:
		return false
	last_by = by
	if by:
		dealt[by] = float(dealt.get(by, 0.0)) + minf(amount, health)
	if state == CALL:
		amount *= 2.0
	health -= amount
	if not alert:
		_notice(true)
	_poise += amount * (1.6 if head else 1.0)
	_push += Vector3(dir.x, 0, dir.z).normalized() * knock * (0.15 if data.boss else 0.9)
	fx.burst("ash", at, -dir)
	fx.burst("ember", at, -dir)
	var glow := data.heat + (1.0 - clampf(health / data.health, 0.0, 1.0)) * 0.7
	_glow(glow)
	if health <= 0.0:
		_die(dir, head)
		return true
	if _poise >= data.stagger_at and state != SPAWN and state != CHARGE and state != CALL:
		_poise = 0.0
		var clip: StringName = &"stagger" if amount > 40.0 or data.boss else [&"hit_l", &"hit_r"].pick_random()
		state = STAGGER
		_t = _anim.get_animation(clip).length * (0.9 if clip == &"stagger" else 0.8)
		_anim.play(clip, 0.06)
		Sfx.at(Sfx.variant("flesh", 4), at, -4.0, randf_range(0.8, 1.1), 0.08)
	return false


func _die(dir: Vector3, head: bool) -> void:
	state = DEAD
	fell_to = dir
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
	tw.tween_callback(func() -> void:
		_give_back()
		queue_free())


## The body goes back on the shelf for the next one instead of being thrown away and made again.
func _give_back() -> void:
	var shelf: Array = _stock.get_or_add(_from, [])
	if shelf.size() >= SHELF:
		return
	_anim.stop()
	remove_child(_model)
	_model.transform = Transform3D.IDENTITY
	shelf.append(_model)
