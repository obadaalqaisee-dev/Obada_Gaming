class_name Player
extends CharacterBody3D
## A person: movement, shooting and health. Layth on this device, or anyone else in a room.
## Everyone is driven through PlayerInput, so touch, bots and later a network peer are interchangeable.

signal health_changed(value: float, maximum: float)
signal hurt_from(direction: Vector3)
signal died
signal hit_confirmed(head: bool, killed: bool)
signal struck(amount: float, by: Player, head: bool)      ## damage that landed

const JOG := 4.1
const SPRINT := 6.1
const DODGE_SPEED := 9.0
const DODGE_TIME := 0.42
const EYE := Vector3(0, 1.55, 0)
const SWIM := 2.7
const FLOAT := 1.42               ## how deep the feet hang below the surface
const COLD_AFTER := 25.0          ## seconds in the water before it bites
const COLD := 4.0                 ## health a second then
const COLD_LEAST := 0.15          ## share of health the cold leaves

var input := PlayerInput.new()
var arsenal: Arsenal
var animator: PlayerAnimator
var fx: FX
var camera: Camera3D
var match_ref: GameWorld          ## set by the owner
var local := true                 ## owns the camera, vibration and close-up sounds of this device
var look := "layth"               ## character model
var team := 0
var member: RoomMember            ## seat in a room, null in the night
var shield := 0.0                 ## seconds of protection after a respawn
var damage_taken := 1.0           ## arena modes soften weapon damage between people
var regen_cap := 0.35             ## health returns up to this share...
var regen_rate := 6.0             ## ...at this many points a second
var dodge_window := 0.08          ## a dodge stops protecting when this much of it is left
var killer: Player                ## who landed the last blow
var killed_by_head := false
var struck_from := Vector3.ZERO   ## where the last blow came from
var near_drop: WeaponDrop         ## a gun within reach
var bandages := 0
var offer := {}                   ## what the world lets this person do here, see SurvivalMatch.offer_for
var busy := false                 ## both hands on someone: no walking, no shooting
var puppet := false               ## played on another phone: follows track instead of input
var track := NetTrack.new()
var _seen_flags := 0
var swimming := false
var in_water := 0.0               ## seconds since getting in
var _climb := 0.0                 ## 0..1 of pulling oneself out
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _stroke := 0.0
var _pinned := 0.0                ## seconds of pushing without moving
var max_health := 100.0
var health := 100.0
var speed_mult := 1.0
var dodge_cooldown_mult := 1.0
var alive := true
var control := true
var yaw := 0.0                    ## camera yaw; 0 looks toward -Z
var pitch := -0.08
var shots := 0
var hits := 0
var kick := Vector2.ZERO

var _model: Node3D
var _sk: Skeleton3D
var _head := 0
var _chest := 0
var _head_up := Vector3.ZERO     ## bone origin to the middle of the head
var _mod: AimModifier
var _guns := {}
var _socket: BoneAttachment3D
var _combat := 0.0
var _dodge := 0.0
var _dodge_dir := Vector3.ZERO
var _dodge_cd := 0.0
var _regen := 0.0
var _held := false
var _step := 0.0
var _dist := 3.0
var _shoulder := 0.55
var _body_yaw := 0.0
var _zoom := 0.0
var _auto := false
var _heart := 0.0
var _torch: SpotLight3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4 | (1 << 4)
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.34
	s.height = 1.78
	c.shape = s
	c.position.y = 0.89
	add_child(c)
	_model = GameWorld.person(look).instantiate()
	_model.name = "Model"
	add_child(_model)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		finish_material(mi)
	animator = PlayerAnimator.new()
	add_child(animator)
	animator.setup(_model)
	_sk = _model.find_child("Skeleton3D", true, false)
	_head = _sk.find_bone("head")
	_chest = _sk.find_bone("spine_03")
	_head_up = RigUtil.local_offset(_sk, _head, Vector3(0, 0.09, 0.02))
	_mod = AimModifier.new()
	_sk.add_child(_mod)
	_socket = BoneAttachment3D.new()
	_socket.bone_name = "weapon_r"
	_sk.add_child(_socket)
	arsenal = Arsenal.new()
	add_child(arsenal)
	arsenal.give("pistol")
	arsenal.give("rifle")
	arsenal.index = 1
	arsenal.weapon_changed.connect(_show_weapon.bind(true))
	arsenal.fired.connect(_on_fired)
	arsenal.reload_started.connect(_on_reload)
	arsenal.dry.connect(func() -> void: _sound(&"dry", -6.0))
	_show_weapon(false)
	_body_yaw = yaw + PI
	if not local:
		return
	_torch = SpotLight3D.new()        # chest lamp: keeps targets readable in the dark corners
	_torch.light_color = Color(1.0, 0.94, 0.84)
	_torch.light_energy = 9.0
	_torch.spot_range = 24.0
	_torch.spot_angle = 27.0
	_torch.spot_attenuation = 0.8
	_torch.spot_angle_attenuation = 1.4
	_torch.top_level = true
	_torch.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_torch)
	camera = Camera3D.new()
	camera.top_level = true
	camera.fov = 66.0
	camera.near = 0.08
	camera.far = 260.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)


static func finish_material(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
		if m == null:
			continue
		m.vertex_color_use_as_albedo = false      # vertex colours are masks, not tint
		if "_body" in m.resource_name:
			m.rim_enabled = true
			m.rim = 0.35
			m.rim_tint = 0.3
			if "_head_" in m.resource_name:           # light bleeds through skin a little
				m.rim = 0.2
				m.backlight_enabled = true
				m.backlight = Color(0.16, 0.05, 0.035)
		else:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.42
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _show_weapon(animate: bool) -> void:
	var d := arsenal.current().data
	if not _guns.has(d.id):
		var g := Node3D.new()
		# bone axes: +X left, -Y barrel, +Z up. Model axes: +Z barrel, +Y up.
		g.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3.ZERO)
		var m: Node3D = d.model.instantiate()
		m.position = d.hold_offset
		g.add_child(m)
		_socket.add_child(g)
		_guns[d.id] = g
	for k: StringName in _guns:
		(_guns[k] as Node3D).visible = k == d.id
	if animate:
		animator.cancel_reload()
		animator.reload(&"swap", 0.4)
		_sound(&"latch", -4.0)


## Full volume for the person holding the phone, positional for everyone else.
func _sound(n: StringName, db := 0.0, pitch := 1.0) -> void:
	if local:
		Sfx.play(n, db, pitch)
	else:
		Sfx.at(n, global_position + Vector3.UP, db, pitch)


func head_position() -> Vector3:
	return _sk.global_transform * (_sk.get_bone_global_pose(_head) * _head_up)


func chest_position() -> Vector3:
	return _sk.global_transform * _sk.get_bone_global_pose(_chest).origin


func hit_radius() -> float:
	return 0.31


func body_height() -> float:
	return 1.78


## Where bullets start: the camera on this device, the eyes for everyone else.
func aim_origin() -> Vector3:
	return camera.global_position if camera else global_position + EYE


func muzzle_position() -> Vector3:
	var d := arsenal.current().data
	return (_guns[d.id] as Node3D).global_transform * (d.muzzle + d.hold_offset)


func aim_basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)


func forward() -> Vector3:
	return -aim_basis().z


func in_combat() -> bool:
	return _combat > 0.0


func _physics_process(delta: float) -> void:
	_dodge_cd = maxf(0.0, _dodge_cd - delta)
	shield = maxf(0.0, shield - delta)
	_combat = maxf(0.0, _combat - delta)
	if not alive:
		velocity = Vector3(0, velocity.y - 20.0 * delta, 0)
		move_and_slide()
		return
	if puppet:
		_puppet_step(delta)
		_mind_water()
		if swimming:
			_stroke_pose(delta)
		return
	if not local:
		if control:
			yaw -= input.look.x
			pitch = clampf(pitch - input.look.y, -0.85, 0.75)
		input.look = Vector2.ZERO
	if _swim_step(delta):
		return
	var mv := input.move if control and not busy else Vector2.ZERO
	var flat := Basis(Vector3.UP, yaw)
	var want := flat * Vector3(mv.x, 0, -mv.y)
	var firing := control and not busy and (input.fire or _auto)
	if (firing or input.aim) and not busy:
		_combat = 1.1
	elif input.rush and mv.y > -0.2:
		_combat = 0.0
	if arsenal.reloading > 0.0:
		_combat = maxf(_combat, 0.25)
	var sprinting := input.sprint and mv.length() > 0.93 and _combat <= 0.0 and mv.y > -0.2
	var top := (SPRINT if sprinting else JOG * (0.72 if input.aim else 1.0)) * speed_mult * arsenal.current().data.move
	if mv.y < -0.3 and _combat > 0.0:
		top *= 0.78
	if control and not busy and input.dodge and _dodge_cd <= 0.0:
		_dodge = DODGE_TIME
		_dodge_cd = 1.15 * dodge_cooldown_mult
		_dodge_dir = want.normalized() if want.length() > 0.2 else -(flat * Vector3(0, 0, -1))
		_body_yaw = atan2(_dodge_dir.x, _dodge_dir.z)
		animator.full_body(&"dodge")
		arsenal.reloading = 0.0
		animator.cancel_reload()
		_sound(&"whoosh", -9.0, randf_range(1.1, 1.3))
	var hv := Vector3(velocity.x, 0, velocity.z)
	if _dodge > 0.0:
		_dodge -= delta
		hv = _dodge_dir * DODGE_SPEED * (0.45 + 0.55 * clampf(_dodge / DODGE_TIME, 0.0, 1.0))
	else:
		hv = hv.lerp(want * top, 1.0 - exp(-delta * (13.0 if want.length() > 0.05 else 16.0)))
	velocity = Vector3(hv.x, velocity.y - 20.0 * delta if not is_on_floor() else -0.5, hv.z)
	move_and_slide()
	if global_position.z < match_ref.harbor.sea_from:
		global_position.y = maxf(global_position.y, -0.5)
	_free_step(mv, delta)

	_pose(hv, sprinting, delta)

	# weapons
	if control and not busy:
		if input.select >= 0:
			arsenal.select(input.select)
		if input.swap:
			arsenal.next()
		if input.grab and is_instance_valid(near_drop):
			near_drop.take(self)
		if input.reload:
			arsenal.reload()
		var ready_to_fire := animator.aim_weight() > 0.6 and _dodge <= 0.0
		if ready_to_fire:
			var semi_auto := _auto and arsenal.cooldown <= 0.0
			arsenal.trigger(firing, not _held or semi_auto)
			_held = firing
		elif not firing:
			_held = false
	input.clear_edges()
	_footsteps(hv.length(), delta)
	_health_tick(delta)


# ------------------------------------------------------------ water
func _wet() -> bool:
	var h := match_ref.harbor
	return h != null and global_position.z > h.sea_from and global_position.y < -0.45


## Getting in and out, as everyone sees it.
func _mind_water() -> void:
	var wet := alive and _wet()
	if wet == swimming:
		return
	swimming = wet
	in_water = 0.0
	_socket.visible = not wet
	arsenal.reloading = 0.0
	if not wet:
		_model.rotation.x = 0.0
		_model.position = Vector3.ZERO
		if alive and not busy:
			animator.revive()
	if wet:
		_combat = 0.0
		animator.cancel_reload()
		animator.learn_to_swim()
		animator.direct(&"swim", 0.3)
		Sfx.at(&"splash", global_position + Vector3.UP, 4.0, randf_range(0.9, 1.1))
		fx.burst("dust", Vector3(global_position.x, match_ref.harbor.sea_level + 0.1, global_position.z))


## Leans into the stroke when moving and hangs upright when not. The head stays above the water either way.
func _stroke_pose(delta: float) -> void:
	var v := Vector2(velocity.x, velocity.z).length()
	var go := clampf(v / SWIM, 0.0, 1.0)
	if v > 0.4:
		_body_yaw = lerp_angle(_body_yaw, atan2(velocity.x, velocity.z), 1.0 - exp(-delta * 6.0))
	var lean := lerp_angle(_model.rotation.x, go * 0.95, 1.0 - exp(-delta * 4.0))
	_model.rotation = Vector3(lean, _body_yaw, 0.0)
	_model.position = Vector3(0, 1.62 * (1.0 - cos(lean)), 0) - Basis(Vector3.UP, _body_yaw) * Vector3(0, 0, 1.1 * sin(lean))
	animator.player.speed_scale = lerpf(0.55, 1.15, go)


## Swims, and climbs whatever edge is swum against. True while the water has the say.
func _swim_step(delta: float) -> bool:
	var h := match_ref.harbor
	if h == null or h.sea_from == INF:
		return false
	if _climb > 0.0:
		_climb = minf(1.0, _climb + delta / 0.65)
		var up := smoothstep(0.0, 0.7, _climb)
		var over := smoothstep(0.45, 1.0, _climb)
		global_position = Vector3(lerpf(_climb_from.x, _climb_to.x, over), lerpf(_climb_from.y, _climb_to.y, up), lerpf(_climb_from.z, _climb_to.z, over))
		velocity = Vector3.ZERO
		if _climb >= 1.0:
			_climb = 0.0
			_mind_water()
		_model.rotation.x = lerp_angle(_model.rotation.x, 0.0, 1.0 - exp(-delta * 9.0))
		_model.position = _model.position.lerp(Vector3.ZERO, 1.0 - exp(-delta * 9.0))
		input.clear_edges()
		return true
	_mind_water()
	if not swimming:
		return false
	in_water += delta
	var mv := input.move if control else Vector2.ZERO
	var want := Basis(Vector3.UP, yaw) * Vector3(mv.x, 0, -mv.y)
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(want * SWIM, 1.0 - exp(-delta * 4.0))
	var line := h.sea_level - FLOAT + sin(in_water * 2.1) * 0.05
	velocity = Vector3(hv.x, clampf((line - global_position.y) * 4.0, -4.0, 3.0), hv.z)
	move_and_slide()
	_stroke_pose(delta)
	if want.length() > 0.4:
		_try_climb(want.normalized())
		_stroke -= delta
		if _stroke <= 0.0:
			_stroke = 0.85
			Sfx.at(Sfx.variant("swim", 2, 0), global_position + Vector3.UP * 1.4, -4.0 if local else -8.0, randf_range(0.9, 1.15))
	if match_ref.referee and in_water > COLD_AFTER and health > max_health * COLD_LEAST:
		health = maxf(max_health * COLD_LEAST, health - COLD * delta)
		_regen = 0.0
		health_changed.emit(health, max_health)
	input.clear_edges()
	return true


func _try_climb(dir: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var at := Vector3(global_position.x, match_ref.harbor.sea_level + 0.15, global_position.z)
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + dir * 0.95, 1))
	if wall.is_empty():
		return
	var over: Vector3 = wall.position + dir * 0.75
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(over.x, 1.2, over.z), Vector3(over.x, -1.0, over.z), 1))
	if top.is_empty() or top.position.y > 0.6:
		return
	_climb = 0.001
	_climb_from = global_position
	_climb_to = top.position + Vector3.UP * 0.03
	Sfx.at(Sfx.variant("swim", 2, 0), global_position + Vector3.UP, 0.0, 0.8)


## Pushing hard and going nowhere with something on every side: put back on open ground. Nobody stays locked in.
func _free_step(mv: Vector2, delta: float) -> void:
	_pinned = _pinned + delta if mv.length() > 0.5 and get_real_velocity().length() < 0.25 else 0.0
	if _pinned < 1.8:
		return
	_pinned = 0.6
	var shut := 0
	for i in 8:
		var a := i * TAU / 8.0
		shut += int(test_move(global_transform, Vector3(cos(a), 0.02, sin(a)) * 0.45))
	if shut < 7:
		return
	var out := match_ref.open_ground(global_position)
	if out != Vector3.INF:
		global_position = out
		reset_physics_interpolation()


## Turns the body and feeds the animation, for people and puppets alike.
func _pose(hv: Vector3, sprinting: bool, delta: float) -> void:
	# body facing: camera direction in combat, travel direction otherwise
	if _dodge <= 0.0:
		var goal := _body_yaw
		if _combat > 0.0:
			goal = yaw + PI
		elif hv.length() > 0.5:
			goal = atan2(hv.x, hv.z)
		_body_yaw = lerp_angle(_body_yaw, goal, 1.0 - exp(-delta * 15.0))
	_model.rotation.y = _body_yaw
	var local := Basis(Vector3.UP, _body_yaw).inverse() * Vector3(velocity.x, 0, velocity.z)
	animator.locomotion(Vector2(-local.x, local.z), sprinting, delta)
	animator.aim(1.0 if _combat > 0.0 and _dodge <= 0.0 else 0.0, arsenal.current().data.stance, delta)


## Someone on another phone: placed where they were a moment ago, moving and holding what they hold.
func _puppet_step(delta: float) -> void:
	var s := track.sample()
	if s.is_empty():
		_pose(Vector3.ZERO, false, delta)
		return
	global_position = s[0]
	yaw = s[1]
	pitch = s[2]
	velocity = (s[5] as Vector3).limit_length(DODGE_SPEED)
	var f: int = s[3]
	input.aim = f & ArenaSync.ADS != 0
	if f & ArenaSync.AIM:
		_combat = maxf(_combat, 0.3)
	if f & ArenaSync.DODGE and not _seen_flags & ArenaSync.DODGE:
		_dodge = DODGE_TIME
		_body_yaw = atan2(velocity.x, velocity.z)
		animator.full_body(&"dodge")
		Sfx.at(&"whoosh", global_position, -6.0, 1.2)
	_dodge = maxf(0.0, _dodge - delta)
	var gun := Arsenal.ALL[clampi(s[4], 0, Arsenal.ALL.size() - 1)]
	if String(arsenal.current().data.id) != gun and (gun == "pistol" or arsenal.has(gun) or not match_ref.referee):
		arsenal.hold(StringName(gun))
	if f & ArenaSync.RELOAD and not _seen_flags & ArenaSync.RELOAD:
		var d := arsenal.current().data
		animator.reload(d.reload_anim, d.reload_time)
		_sound(&"reload_out", -5.0)
	_seen_flags = f
	var hv := Vector3(velocity.x, 0, velocity.z)
	_pose(hv, hv.length() > JOG + 0.8 and _combat <= 0.0, delta)
	_footsteps(hv.length(), delta)
	if match_ref.referee:
		_health_tick(delta)


func _footsteps(speed: float, delta: float) -> void:
	if speed < 1.0 or _dodge > 0.0:
		return
	_step += speed * delta
	if _step > (2.05 if speed > 5.0 else 1.45):
		_step = 0.0
		Sfx.at(Sfx.variant("step", 4, 0), global_position, -13.0 if local else -7.0, randf_range(0.85, 1.1))
		match_ref.noise(global_position, 13.0 if speed > 5.0 else 7.0, self)


func _health_tick(delta: float) -> void:
	_regen += delta
	if match_ref.referee and _regen > 5.0 and health < max_health * regen_cap:
		health = minf(max_health * regen_cap, health + regen_rate * delta)
		health_changed.emit(health, max_health)
	if local and health < max_health * 0.3:
		_heart -= delta
		if _heart <= 0.0:
			_heart = 1.0
			Sfx.play(&"heartbeat", -5.0)


# ------------------------------------------------------------ shooting
func _on_fired(d: WeaponData) -> void:
	shots += 1
	shield = 0.0
	animator.fire(d.fire_anim)
	var moving := clampf(Vector2(velocity.x, velocity.z).length() / JOG, 0.0, 1.0)
	var spread := arsenal.spread(input.aim, moving) * (float(Difficulty.now().spread) if local else 1.0)
	var from := aim_origin()
	var base := forward()
	if local and Settings.aim_assist:
		base = match_ref.assist(from, base, float(Difficulty.now().cone) * (1.0 if not input.aim else 0.8), d.range_m)
	var muzzle := muzzle_position()
	fx.muzzle(muzzle, d.flash_scale)
	match_ref.noise(global_position, 34.0, self)
	Sfx.at(d.fire_sound, muzzle, 1.0 if local else -2.0, randf_range(0.95, 1.05))
	var landed := false
	var best_head := false
	var killed := false
	var dirs := PackedVector3Array()
	var first := from + base * d.range_m
	for i in d.pellets:
		var a := randf() * TAU
		var r := sqrt(randf()) * spread
		var side := base.cross(Vector3.UP).normalized()
		var dir := (base + side * cos(a) * r + side.cross(base) * sin(a) * r).normalized()
		dirs.append(dir)
		var res: Dictionary = match_ref.shoot(from, dir, d, arsenal.damage_mult, i == 0, i < 3, self)
		if i < 3 and (d.pellets > 1 or shots % 2 == 0):
			fx.tracer(muzzle, res.point)
		if i == 0:
			first = res.point
		landed = landed or res.enemy
		best_head = best_head or res.head
		killed = killed or res.killed
	match_ref.shot_fired(self, d, from, dirs, first)
	if landed and match_ref.referee:
		hits += 1
		hit_confirmed.emit(best_head, killed)
	kick += Vector2(randf_range(-0.35, 0.35), 1.0) * deg_to_rad(d.recoil) * (float(Difficulty.now().kick) if local else 1.0)
	if local:
		fx.add_shake(0.05 * d.recoil)
		Settings.buzz(int(10 + d.recoil * 9))
	if randf() < 0.35:
		Sfx.at(&"casing", global_position, -20.0, randf_range(1.0, 1.3), 0.6)


func _on_reload(d: WeaponData, time: float) -> void:
	animator.reload(d.reload_anim, time)
	_sound(&"reload_out", -5.0)
	for s: Array in [[0.55, &"reload_in"], [0.82, &"reload_rack"]]:
		get_tree().create_timer(time * float(s[0]), false).timeout.connect(func() -> void:
			if arsenal.reloading > 0.0:
				_sound(s[1], -5.0))


# ------------------------------------------------------------ health
func heal(v: float) -> void:
	health = minf(max_health, health + v)
	health_changed.emit(health, max_health)


func take_hit(amount: float, dir: Vector3, at: Vector3, head: bool, _knock: float, by: Player) -> bool:
	if not alive or shield > 0.0:
		return false
	fx.burst("ash", at, -dir)
	hurt(amount * damage_taken, by.global_position if by else global_position - dir, by, head)
	return not alive


func hurt(amount: float, from: Vector3, by: Player = null, head := false) -> void:
	if not match_ref.referee or not alive or not control or _dodge > dodge_window or shield > 0.0:
		return
	_regen = 0.0
	health -= amount
	struck_from = from
	killer = by
	killed_by_head = head
	struck.emit(amount, by, head)
	feel(amount, from)
	if health <= 0.0:
		fall()


## What a hit looks and feels like. No health changes here.
func feel(amount: float, from: Vector3) -> void:
	health_changed.emit(maxf(0.0, health), max_health)
	hurt_from.emit((from - global_position).normalized())
	if local:
		fx.add_shake(0.35)
		Settings.buzz(70)
		fx.burst("ash", global_position + Vector3.UP * 1.2)
	_sound(Sfx.variant("punch", 3, 0), -2.0 if local else -8.0)
	if health > 0.0 and arsenal.reloading <= 0.0 and _dodge <= 0.0 and amount > 20.0:
		animator.full_body(&"hit")


func fall() -> void:
	alive = false
	collision_layer = 0
	arsenal.reloading = 0.0
	_mod.weight = 0.0
	animator.direct(&"death")
	_sound(&"breath", -2.0, 0.8)
	died.emit()


## Hurt too badly to stand: on the knees, holding on.
func collapse() -> void:
	animator.learn_injuries()
	animator.direct(&"down")
	animator.player.queue(&"downed")
	_socket.visible = false


## Nobody came in time.
func bleed_out() -> void:
	animator.direct(&"bleed_out")


## Kneels and works on whoever is at that spot, or stops.
func tend(on: bool, at := Vector3.ZERO) -> void:
	if on == busy:
		return
	busy = on
	_socket.visible = not on
	if on:
		_combat = 0.0
		arsenal.reloading = 0.0
		animator.cancel_reload()
		animator.learn_injuries()
		animator.direct(&"tend", 0.2)
		if at.distance_to(global_position) > 0.2:
			_body_yaw = atan2(at.x - global_position.x, at.z - global_position.z)
			_model.rotation.y = _body_yaw
	elif alive:
		animator.revive()


## Back on their feet somewhere else with a fresh kit.
func revive(at: Vector3, facing: float, protect: float, fresh := true, share := 1.0) -> void:
	global_position = at
	velocity = Vector3.ZERO
	yaw = facing
	pitch = -0.04
	_body_yaw = yaw + PI
	kick = Vector2.ZERO
	health = max_health * share
	alive = true
	control = true
	collision_layer = 2
	shield = protect
	killer = null
	_dodge = 0.0
	_dodge_cd = 0.0
	_combat = 0.0
	_regen = 9.0
	if fresh:
		arsenal.restock()
	animator.revive()
	busy = false
	_socket.visible = true
	reset_physics_interpolation()
	health_changed.emit(health, max_health)


func celebrate() -> void:
	control = false
	_mod.weight = 0.0
	velocity = Vector3.ZERO
	animator.direct(&"cheer", 0.3)


# ------------------------------------------------------------ camera
func _process(delta: float) -> void:
	if control and not alive and local:              # someone on the ground can still look around
		yaw -= input.look.x
		pitch = clampf(pitch - input.look.y, -0.6, 0.5)
		input.look = Vector2.ZERO
	if control and alive and local:
		var slow := 1.0
		if Settings.aim_assist and match_ref and match_ref.is_on_target:
			slow = 0.6
		var follow: float = Difficulty.now().follow
		if Settings.aim_assist and follow > 0.0 and match_ref and (input.fire or _auto or input.aim) and camera and not has_node("Bot"):
			# the view leans after whoever is near the sights; a firm swipe always wins
			var reach := arsenal.current().data.range_m * 0.8
			var p := match_ref.pull_view(camera.global_position, forward(), float(Difficulty.now().cone) * 1.6, reach)
			if p == Vector2.ZERO and input.fire:      # nobody near the sights: go and find the closest one in view
				p = match_ref.pull_view(camera.global_position, forward(), Difficulty.now().seek, reach)
			var give := clampf(1.0 - input.look.length() * 22.0, 0.0, 1.0)
			var k := (1.0 - exp(-delta * follow)) * give
			yaw += p.x * k
			pitch = clampf(pitch + p.y * k, -0.85, 0.75)
		yaw -= input.look.x * slow
		pitch = clampf(pitch - input.look.y * slow, -0.85, 0.75)
		input.look = Vector2.ZERO
		_auto = Settings.auto_fire and match_ref != null and match_ref.is_on_target
	var k := kick * (1.0 - exp(-delta * 18.0))
	kick -= k
	pitch = clampf(pitch + k.y, -0.85, 0.8)
	yaw += k.x * 0.5
	_mod.weight = animator.aim_weight() if alive and control and not busy and not swimming else 0.0
	_mod.pitch = pitch
	_zoom = lerpf(_zoom, 1.0 if input.aim and control else (0.35 if _combat > 0.0 else 0.0), 1.0 - exp(-delta * 9.0))
	if not local:
		return
	if camera.current:
		_place_camera(delta)
	var tb := aim_basis() if _combat > 0.0 and control else Basis(Vector3.UP, _body_yaw + PI)
	var o := get_global_transform_interpolated().origin + Vector3.UP * 1.38 - tb.z * 0.35
	_torch.global_transform = Transform3D(_torch.global_basis.slerp(tb, 1.0 - exp(-delta * 12.0)).orthonormalized(), o)


func _place_camera(delta: float) -> void:
	var b := aim_basis()
	var pivot := get_global_transform_interpolated().origin + EYE
	if not alive:
		pivot.y -= 0.7
	elif swimming:
		pivot.y += 0.75
	var side := _shoulder * (1.0 - 0.12 * _zoom)
	var want := lerpf(3.0, 1.55, _zoom)
	var space := get_world_3d().direct_space_state
	var sq := PhysicsRayQueryParameters3D.create(pivot, pivot + b.x * (side + 0.2), 1)
	var sh := space.intersect_ray(sq)
	if sh:
		side = maxf(0.0, pivot.distance_to(sh.position) - 0.2)
	var origin := pivot + b.x * side
	var end := origin + b.z * want + Vector3.UP * 0.12
	var q := PhysicsRayQueryParameters3D.create(origin, end + b.z * 0.2, 1)
	var h := space.intersect_ray(q)
	var d := want
	if h:
		d = maxf(0.35, origin.distance_to(h.position) - 0.22)
	_dist = d if d < _dist else lerpf(_dist, d, 1.0 - exp(-delta * 6.0))
	_model.visible = _dist > 0.6
	var s := fx.shake * fx.shake
	var t := Time.get_ticks_msec() * 0.001
	var jitter := Basis.from_euler(Vector3(sin(t * 47.0) * 0.022, sin(t * 39.0 + 2.0) * 0.022, sin(t * 43.0 + 4.0) * 0.03) * s)
	camera.global_transform = Transform3D(b * jitter, origin + b.z * _dist + Vector3.UP * 0.12)
	camera.fov = lerpf(66.0, arsenal.current().data.zoom_fov, _zoom) + (4.0 if Vector2(velocity.x, velocity.z).length() > 5.3 else 0.0) * (1.0 - _zoom)
