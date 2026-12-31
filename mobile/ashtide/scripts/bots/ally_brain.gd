class_name AllyBrain
extends BotBrain
## The friend at the player's side in the night. Same hands and eyes as any bot, but his job is the player:
## stay near, cover the side they are not facing, clear whoever gets close, and get them up when they fall.

var leader: Player


func _ready() -> void:
	super()
	me.team = leader.team


func _physics_process(delta: float) -> void:
	if not me.alive or not me.control:
		return
	_phase += delta
	_sense -= delta
	if _sense <= 0.0:
		_sense = 0.15
		_find_foe()
	_track = _track + delta if target else 0.0
	var i := me.input
	i.fire = false
	i.aim = false
	i.move = Vector2.ZERO
	var to_leader := leader.global_position - me.global_position
	to_leader.y = 0.0
	var rescue := not leader.alive and (world as Match).bleed.has(leader)
	if target:
		_cover(delta, rescue, to_leader)
	else:
		_escort(delta, rescue, to_leader)
	_mind_weapon()
	if not rescue:
		_avoid_friends()
	_unstick_check(delta)


## Whoever threatens the player most, among those he can actually see.
func _find_foe() -> void:
	var best: Ashen = null
	var score := INF
	var eye := me.global_position + Player.EYE
	var watch := leader.forward()
	for a in (world as Match).alive:
		if a.state == Ashen.SPAWN or a.state == Ashen.DEAD:
			continue
		var d := a.global_position.distance_to(me.global_position)
		if d > skill.view_range or not world.sees(eye, a.chest_position()):
			continue
		var from_leader := a.global_position - leader.global_position
		var v := minf(d, from_leader.length() * 0.9)
		if watch.dot(from_leader.normalized()) < 0.2:
			v -= 5.0                                  # behind the player's back
		if a == target:
			v -= 3.0
		if a.data.boss:
			v += 4.0
		if v < score:
			score = v
			best = a
	if best != target:
		_track = 0.0
		_burst = 0
		_rest = maxf(_rest, randf_range(0.1, 0.3))
		_at_head = randf() < 0.3
	target = best


func _cover(delta: float, rescue: bool, to_leader: Vector3) -> void:
	var dist := target.global_position.distance_to(me.global_position)
	var away := me.global_position - target.global_position
	away.y = 0.0
	away = away.normalized()
	var go := Vector3.ZERO
	if rescue:
		if to_leader.length() > Match.LIFT_REACH * 0.7:
			go = _step_to(leader.global_position, delta)
	else:
		_strafe_t -= delta
		if _strafe_t <= 0.0:
			_strafe_t = randf_range(0.7, 1.6)
			_strafe = [-1.0, 0.0, 1.0].pick_random()
		if dist < 4.5:
			go = away + away.cross(Vector3.UP) * lean * 0.6
			if dist < 2.0 and me._dodge_cd <= 0.0:
				me.input.dodge = true
		elif to_leader.length() > 7.0:
			go = _step_to(leader.global_position, delta)
		else:
			go = away.cross(Vector3.UP) * _strafe * 0.6
	_move(go.limit_length(1.0), 0.95 if rescue else 0.85)
	me.input.aim = dist > 10.0 and not rescue
	_aim_and_fire(delta, dist)


func _escort(delta: float, rescue: bool, to_leader: Vector3) -> void:
	var goal := leader.global_position
	var near := Match.LIFT_REACH * 0.7
	if not rescue:                                    # a step behind and to one side, watching the other way
		goal = world.on_floor(leader.global_position + Basis(Vector3.UP, leader.yaw) * Vector3(2.3 * lean, 0, 1.2))
		near = 1.0
	var flat := Vector2(goal.x - me.global_position.x, goal.z - me.global_position.z).length()
	var face := -leader.forward()
	if flat > near:
		var step := _step_to(goal, delta)
		_move(step, 1.0 if flat > 4.5 or rescue else 0.7)
		if flat > 3.0:
			face = step
	elif not rescue:
		_glance_t -= delta
		if _glance_t <= 0.0:
			_glance_t = randf_range(1.5, 3.0)
			_glance = _open_side()
		face = Vector3(-sin(_glance), 0, -cos(_glance))
	else:
		face = to_leader
	_steer_view(atan2(-face.x, -face.z), -0.05, 0.6, delta)
