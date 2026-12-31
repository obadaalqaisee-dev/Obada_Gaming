class_name TeamBoard
extends RefCounted
## What one crew knows and who does what. Bots of a crew share sightings here, with a delay, and get a role.

enum Role { HUNT, ATTACK, DEFEND, SUPPORT, FLANK }

const MEMORY := 9.0

var team := 0
var world: ArenaMatch
var sightings := {}            ## enemy Player -> {pos, time}
var orders := {}               ## BotBrain -> {role, goal, point, friend}
var _next := 0.0


func report(enemy: Player, pos: Vector3, now: float) -> void:
	if not sightings.has(enemy) or now >= float(sightings[enemy].time):
		sightings[enemy] = {"pos": pos, "time": now}


func tick(now: float, brains: Array[BotBrain]) -> void:
	for e: Player in sightings.keys():
		if not e.alive or now - float(sightings[e].time) > MEMORY:
			sightings.erase(e)
	if now < _next:
		return
	_next = now + 1.0
	var free: Array[BotBrain] = []
	for b in brains:
		if b.me.team == team and b.me.alive:
			free.append(b)
	if free.is_empty():
		return
	if world.rules.points.is_empty():
		_hunt_orders(free, now)
	else:
		_zone_orders(free, now)


## Freshest known enemy near a position, or an empty dictionary.
func lead(from: Vector3, now: float) -> Dictionary:
	var best := {}
	var score := INF
	for e: Player in sightings:
		var s: Dictionary = sightings[e]
		var v := from.distance_to(s.pos) + (now - float(s.time)) * 4.0
		if v < score:
			score = v
			best = s
	return best


# ------------------------------------------------------------ team deathmatch
func _hunt_orders(free: Array[BotBrain], now: float) -> void:
	for i in free.size():
		var b := free[i]
		var old: Dictionary = orders.get(b, {})
		var role := Role.HUNT
		if i == 1:
			role = Role.SUPPORT
		elif i == 2:
			role = Role.FLANK
		var o := {"role": role, "goal": b.me.global_position, "point": -1, "friend": null}
		var l := lead(b.me.global_position, now)
		if role == Role.SUPPORT:
			o.friend = _friend_of(b)
		if l.is_empty():
			# nobody in sight: sweep the map, moving on once a spot has been checked
			var keep: bool = not old.is_empty() and old.get("sweep", false) and b.me.global_position.distance_to(old.goal) > 3.0 and now < float(old.until)
			if keep:
				o = old
			else:
				o.goal = _sweep_spot(b)
				o.sweep = true
				o.until = now + 14.0
		else:
			o.goal = l.pos if role != Role.FLANK else _side_of(l.pos, b)
		orders[b] = o


func _friend_of(b: BotBrain) -> Player:
	var best: Player = null
	var d := INF
	for p in world.people:
		if p == b.me or p.team != team or not p.alive:
			continue
		var v := p.global_position.distance_to(b.me.global_position) - (8.0 if p.local else 0.0)
		if v < d:
			d = v
			best = p
	return best


func _sweep_spot(b: BotBrain) -> Vector3:
	var best := Vector3.ZERO
	var score := -INF
	for s in world.map.hot_spots:
		var v := randf() * 12.0 - absf(s.distance_to(b.me.global_position) - 16.0) * 0.4
		for o: BotBrain in orders:
			if o != b and orders[o].goal.distance_to(s) < 4.0:
				v -= 9.0
		if v > score:
			score = v
			best = s
	return best


## A spot beside the enemy, reached from the side rather than head on.
func _side_of(at: Vector3, b: BotBrain) -> Vector3:
	var to := at - b.me.global_position
	to.y = 0.0
	if to.length() < 9.0:
		return at
	var side := to.normalized().cross(Vector3.UP) * (9.0 if b.lean > 0.0 else -9.0)
	return world.on_floor(at + side - to.normalized() * 2.0)


# ------------------------------------------------------------ domination
func _zone_orders(free: Array[BotBrain], now: float) -> void:
	var pts := world.rules.points
	var jobs: Array[Dictionary] = []
	for i in pts.size():
		var at := world.map.points[i]
		var danger := 0
		for e: Player in sightings:
			danger += int((sightings[e].pos as Vector3).distance_to(at) < 9.0)
		var here := 0                      # people the board cannot command still count as cover
		for p in world.people:
			here += int(p.team == team and p.local and p.alive and p.global_position.distance_to(at) < world.map.point_radius + 1.0)
		var mine := pts[i].owner == team
		if mine and pts[i].pushing < 0 and not pts[i].contested and danger == 0:
			jobs.append({"point": i, "role": Role.DEFEND, "value": 3.0 - here * 3.0, "want": 1})
		elif mine:
			jobs.append({"point": i, "role": Role.DEFEND, "value": 9.0 - here * 2.0, "want": 2})
		else:
			jobs.append({"point": i, "role": Role.ATTACK, "value": 8.0 - here * 3.0, "want": 2})
	var left := free.duplicate()
	var filled := {}
	while not left.is_empty():
		var best_v := -INF
		var pick: BotBrain
		var job := {}
		for b: BotBrain in left:
			for j in jobs:
				var n: int = filled.get(j.point, 0)
				var v: float = j.value - n * (3.5 if n < int(j.want) else 7.0) - b.me.global_position.distance_to(world.map.points[j.point]) * 0.16
				if orders.has(b) and orders[b].point == j.point:
					v += 2.0                   # finish what you started
				if v > best_v:
					best_v = v
					pick = b
					job = j
		left.erase(pick)
		filled[job.point] = int(filled.get(job.point, 0)) + 1
		var old: Dictionary = orders.get(pick, {})
		var at := world.map.points[job.point]
		var goal: Vector3 = old.goal if old.get("point", -1) == job.point and old.get("role", -1) == job.role and now < float(old.get("until", 0.0)) else _stand(at)
		orders[pick] = {"role": job.role, "goal": goal, "point": job.point, "friend": null,
			"until": old.until if goal == old.get("goal", Vector3.INF) else now + randf_range(4.0, 8.0)}


func _stand(at: Vector3) -> Vector3:
	var a := randf() * TAU
	return world.on_floor(at + Vector3(cos(a), 0, sin(a)) * randf_range(0.5, world.map.point_radius * 0.75))
