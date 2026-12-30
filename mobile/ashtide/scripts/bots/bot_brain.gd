class_name BotBrain
extends Node
## Plays one seat by writing PlayerInput, exactly like a thumb on the glass. It never reads what it has not
## seen, heard or been told: sight needs a clear line inside its view, and noticing takes time.

var me: Player
var world: GameWorld
var skill: BotSkill
var board: TeamBoard
var lean := 1.0                 ## which side this bot prefers to flank and strafe
var target: Node3D              ## a Player, or an Ashen for AllyBrain
var retreating := false

var _aware := {}                ## enemy -> 0..1, acts at 1
var _seen := {}                 ## enemy -> visible right now
var _track := 0.0               ## seconds spent on the current target
var _sense := randf() * 0.12
var _path: PackedVector3Array = []
var _pi := 0
var _repath := 0.0
var _goal := Vector3.INF
var _burst := 0
var _rest := 0.0
var _at_head := false
var _strafe := 1.0
var _strafe_t := 0.0
var _turn := Vector2.ZERO       ## current turn rate, so the view accelerates and settles
var _phase := randf() * 100.0
var _stuck := 0.0
var _unstick := 0.0
var _heard := Vector3.INF
var _heard_t := -99.0
var _hide := Vector3.INF
var _glance := 0.0
var _glance_t := 0.0
var _last_shots := 0


func _ready() -> void:
	name = "Bot"
	lean = 1.0 if randf() < 0.5 else -1.0
	me.struck.connect(_on_struck)


func on_revive() -> void:
	_aware.clear()
	_seen.clear()
	target = null
	retreating = false
	_path = []
	_goal = Vector3.INF
	_heard = Vector3.INF
	_turn = Vector2.ZERO
	_rest = 0.4


## Someone made a sound within earshot.
func hear(at: Vector3) -> void:
	_heard = at + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))
	_heard_t = world.time


func _on_struck(_amount: float, by: Player, _head: bool) -> void:
	if by == null or by.team == me.team:
		return
	_heard = by.global_position
	_heard_t = world.time
	_aware[by] = maxf(_aware.get(by, 0.0), 0.7)
	if target == null and randf() < skill.dodge_chance * 2.0:
		me.input.dodge = true


func _physics_process(delta: float) -> void:
	if me == null or not me.alive or not me.control:
		return
	_phase += delta
	_sense -= delta
	if _sense <= 0.0:
		_look_around(0.12 - _sense)
		_sense = 0.12
	_choose_target(delta)
	var i := me.input
	i.fire = false
	i.aim = false
	i.move = Vector2.ZERO
	var order: Dictionary = board.orders.get(self, {"role": TeamBoard.Role.HUNT, "goal": me.global_position, "point": -1, "friend": null})
	_mind_health()
	if target:
		_fight(delta, order)
	else:
		_travel(delta, order)
	_mind_weapon()
	_avoid_friends()
	_unstick_check(delta)


# ------------------------------------------------------------ senses
func _look_around(dt: float) -> void:
	var eye := me.global_position + Player.EYE
	var fwd := me.forward()
	for e in world.people:
		if e.team == me.team or not e.alive:
			_aware.erase(e)
			_seen.erase(e)
			continue
		var chest := e.chest_position()
		var to := chest - eye
		var dist := to.length()
		var ang := rad_to_deg(fwd.angle_to(to))
		var vis := dist < skill.view_range and (ang < skill.view_angle or dist < 2.5) and (world.sees(eye, chest) or world.sees(eye, e.head_position()))
		_seen[e] = vis
		if vis:
			# close, central and moving people are noticed sooner
			var ease := 1.35 - 0.6 * dist / skill.view_range - 0.45 * ang / 90.0 + (0.25 if e.velocity.length() > 3.0 else 0.0)
			_aware[e] = minf(1.0, _aware.get(e, 0.0) + dt / skill.reaction * clampf(ease, 0.3, 1.5))
			if _aware[e] >= 1.0:
				board.report(e, e.global_position, world.time - (1.0 - skill.teamwork) * 2.0)
		else:
			_aware[e] = maxf(0.0, float(_aware.get(e, 0.0)) - dt * 0.35)


func _choose_target(delta: float) -> void:
	var best: Player = null
	var score := INF
	for e: Player in _aware:
		if not _seen.get(e, false) or float(_aware[e]) < 1.0 or not e.alive:
			continue
		var v := e.global_position.distance_to(me.global_position) - (6.0 if e == target else 0.0) - (4.0 if e == me.killer else 0.0)
		if v < score:
			score = v
			best = e
	if best != target:
		_track = 0.0
		_burst = 0
		_rest = maxf(_rest, randf_range(0.05, 0.2))
		_at_head = randf() < skill.head_chance
		target = best
	else:
		_track += delta


func _mind_health() -> void:
	var k := me.health / me.max_health
	if not retreating and k < 0.32:
		retreating = randf() < 0.75
		_hide = Vector3.INF
	elif retreating and k > 0.75:
		retreating = false


# ------------------------------------------------------------ moving
func _travel(delta: float, order: Dictionary) -> void:
	var goal: Vector3 = order.goal
	var hurry := true
	var friend: Player = order.friend
	if retreating:
		goal = _shelter()
	elif order.point < 0:
		var l := board.lead(me.global_position, world.time)
		if world.time - _heard_t < 5.0 and _heard.distance_to(me.global_position) < 26.0:
			goal = _heard
		elif friend and is_instance_valid(friend) and friend.alive and l.is_empty():
			goal = friend.global_position + Basis(Vector3.UP, friend.yaw) * Vector3(2.4 * lean, 0, 2.6)
	elif world.time - _heard_t < 3.0 and _heard.distance_to(goal) < 10.0 and order.role == TeamBoard.Role.DEFEND:
		hurry = false
	var flat := Vector2(goal.x - me.global_position.x, goal.z - me.global_position.z).length()
	var face := Vector3.ZERO
	if flat > 1.1:
		var step := _step_to(goal, delta)
		_move(step, 1.0 if hurry and flat > 4.0 else 0.75)
		face = step
	if world.time - _heard_t < 3.0 and (flat <= 1.1 or _heard.distance_to(me.global_position) < 14.0):
		face = _heard - me.global_position          # turn toward the noise instead of the path
	elif flat <= 1.1:
		_glance_t -= delta
		if _glance_t <= 0.0:                          # holding a spot: check the ways in, one at a time
			_glance_t = randf_range(1.2, 2.8)
			_glance = _open_side()
		face = Vector3(-sin(_glance), 0, -cos(_glance))
	if face.length() > 0.1:
		_steer_view(atan2(-face.x, -face.z) + sin(_phase * 0.9) * 0.10, -0.04 + sin(_phase * 0.6) * 0.03, 0.55, delta)


## The direction with the longest clear view out of a few random picks.
func _open_side() -> float:
	var best := me.yaw
	var far := 0.0
	var eye := me.global_position + Player.EYE
	for i in 5:
		var a := randf() * TAU
		var d := Vector3(-sin(a), 0, -cos(a))
		var h := me.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + d * 24.0, 1))
		var l := eye.distance_to(h.position) if h else 24.0
		if l > far:
			far = l
			best = a
	return best


func _step_to(goal: Vector3, delta: float) -> Vector3:
	_repath -= delta
	if _repath <= 0.0 or goal.distance_to(_goal) > 2.0:
		_repath = randf_range(0.7, 1.2)
		_goal = goal
		_path = NavigationServer3D.map_get_path(me.get_world_3d().navigation_map, me.global_position, goal, true)
		_pi = 1
	while _pi < _path.size() - 1 and Vector2(_path[_pi].x - me.global_position.x, _path[_pi].z - me.global_position.z).length() < 0.7:
		_pi += 1
	var to := (_path[_pi] if _pi < _path.size() else goal) - me.global_position
	to.y = 0.0
	return to.normalized()


## World direction to stick position.
func _move(dir: Vector3, amount: float) -> void:
	var d := Basis(Vector3.UP, me.yaw).inverse() * dir
	me.input.move = Vector2(d.x, -d.z).limit_length(1.0) * amount


func _avoid_friends() -> void:
	var push := Vector3.ZERO
	for p in world.people:
		if p == me or p.team != me.team or not p.alive:
			continue
		var d := me.global_position - p.global_position
		d.y = 0.0
		var l := d.length()
		if l < 1.3 and l > 0.01:
			push += d / l * (1.3 - l)
	if push != Vector3.ZERO:
		var d := Basis(Vector3.UP, me.yaw).inverse() * push
		me.input.move = (me.input.move + Vector2(d.x, -d.z) * 1.4).limit_length(1.0)


func _unstick_check(delta: float) -> void:
	if _unstick > 0.0:
		_unstick -= delta
		me.input.move = Vector2(lean, 0.4 if fmod(_phase, 2.0) < 1.0 else -0.6)
		return
	var moving := Vector2(me.velocity.x, me.velocity.z).length()
	_stuck = _stuck + delta if me.input.move.length() > 0.5 and moving < 0.7 else 0.0
	if _stuck > 0.6:
		_stuck = 0.0
		_unstick = 0.45
		lean = -lean
		_repath = 0.0


## A nearby spot the current threat cannot see. A medkit is worth a longer run.
func _shelter() -> Vector3:
	if _hide != Vector3.INF:
		return _hide
	var from := target.global_position if target else (_heard if _heard != Vector3.INF else me.global_position + me.forward() * 8.0)
	var best := me.global_position
	var score := -INF
	for s in world.supplies_ready("health"):
		if s.distance_to(me.global_position) < 14.0:
			_hide = s
			return s
	for i in 9:
		var a := randf() * TAU
		var p := world.on_floor(me.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(3.5, 9.0))
		var v := -p.distance_to(me.global_position) * 0.5 + p.distance_to(from) * 0.4
		if not world.sees(from + Player.EYE, p + Vector3.UP * 1.2):
			v += 10.0
		if v > score:
			score = v
			best = p
	_hide = best
	return best


# ------------------------------------------------------------ fighting
func _fight(delta: float, order: Dictionary) -> void:
	var gun := me.arsenal.current()
	var dist := target.global_position.distance_to(me.global_position)
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(0.5, 1.5)
		_strafe = -_strafe if randf() < 0.7 else _strafe
		if randf() > skill.strafe:
			_strafe = 0.0 if _strafe != 0.0 else lean
		_at_head = randf() < skill.head_chance and dist < 18.0
		if dist < 9.0 and randf() < skill.dodge_chance * 0.5:
			me.input.dodge = true
	var to := target.global_position - me.global_position
	to.y = 0.0
	var fwd := to.normalized()
	var side := fwd.cross(Vector3.UP)
	var near := 4.0 if gun.data.pellets > 1 else 8.0
	var far := 7.0 if gun.data.pellets > 1 else 19.0
	var go := side * _strafe * 0.75
	if retreating or me.arsenal.reloading > 0.0 and dist < 12.0:
		go = _step_to(_shelter(), delta) if retreating else go - fwd * 0.6
	elif dist > far:
		go += _step_to(target.global_position, delta) * 0.8
	elif dist < near:
		go -= fwd * 0.6
	if order.point >= 0 and not retreating:           # fight from inside the zone when that is the job
		var home: Vector3 = world.map.points[order.point] - me.global_position
		home.y = 0.0
		if home.length() < 12.0 and home.length() > world.map.point_radius * 0.7:
			go = go * 0.5 + _step_to(world.map.points[order.point], delta)
	_move(go.limit_length(1.0), 0.85)
	me.input.aim = dist > 9.0 and not retreating

	_aim_and_fire(delta, dist)


## Shared by everyone who shoots: where to look, how steadily, and when to pull the trigger.
func _aim_and_fire(delta: float, dist: float) -> void:
	var gun := me.arsenal.current()
	# a drifting hand that settles the longer it follows someone, and trails sudden movement
	var spot: Vector3 = target.head_position() if _at_head else target.chest_position()
	var moving: Vector3 = target.velocity
	spot -= moving * Vector3(1, 0, 1) * 0.05
	var err := deg_to_rad(skill.aim_error) * (1.0 + 2.2 * exp(-_track / skill.settle_time)) * (1.0 + 0.35 * clampf(moving.length() / 6.0, 0.0, 1.0))
	var wob := Vector2(sin(_phase * 1.7) + 0.6 * sin(_phase * 3.1 + 2.0), sin(_phase * 1.3 + 4.0) + 0.6 * sin(_phase * 2.7)) * 0.6 * err
	var aim := (spot - me.aim_origin()).normalized()
	var wy := atan2(-aim.x, -aim.z) + wob.x
	var wp := asin(clampf(aim.y, -1.0, 1.0)) + wob.y * 0.6
	_steer_view(wy, wp, 1.0, delta)
	# recoil has to be pulled down by hand
	if me.shots != _last_shots:
		_last_shots = me.shots
		me.input.look.y += deg_to_rad(gun.data.recoil) * skill.recoil_control
		_burst -= 1
		if _burst <= 0:
			_rest = randf_range(skill.burst_pause.x, skill.burst_pause.y) * (1.0 if dist > 7.0 else 0.6)
	_rest -= delta
	if _rest > 0.0 or me.arsenal.busy():
		return
	if _burst <= 0:
		_burst = randi_range(skill.burst.x, skill.burst.y) if gun.data.automatic else 1
	var off := absf(angle_difference(me.yaw, wy)) + absf(me.pitch - wp)
	if off < maxf(0.035, 0.45 / maxf(dist, 1.0)) and dist < gun.data.range_m * 0.9 and not _friend_in_line(aim, dist):
		me.input.fire = true
		if not gun.data.automatic:
			me._held = false


func _friend_in_line(aim: Vector3, dist: float) -> bool:
	var o := me.aim_origin()
	for p in world.people:
		if p == me or p.team != me.team or not p.alive:
			continue
		var r := GameWorld._ray_point(o, aim, p.chest_position())
		if r.x < dist and r.y < 0.55:
			return true
	return false


## Turns the view with limited speed and acceleration; weight below 1 is a relaxed look, not a snap.
func _steer_view(want_yaw: float, want_pitch: float, weight: float, delta: float) -> void:
	var top := skill.turn_speed * weight
	var want := Vector2(angle_difference(me.yaw, want_yaw), clampf(want_pitch, -0.8, 0.7) - me.pitch)
	var rate := (want * 9.0 * weight).limit_length(top)
	_turn = _turn.lerp(rate, 1.0 - exp(-delta * 14.0))
	me.input.look += Vector2(-_turn.x, -_turn.y) * delta


func _mind_weapon() -> void:
	var a := me.arsenal
	var s := a.current()
	if s.rounds == 0 and s.reserve == 0 and not s.data.infinite_reserve:
		me.input.select = 0                             # the pistol never runs dry
	elif target == null and a.reloading <= 0.0 and s.rounds < a.magazine_of(s.data) * 0.55:
		me.input.reload = true
	elif a.index == 0 and target == null and a.slots.size() > 1 and a.slots[1].reserve + a.slots[1].rounds > 0:
		me.input.select = 1
