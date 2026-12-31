class_name MateBrain
extends AllyBrain
## A bot in the survival crew. It earns and spends its own money through the same offers as the player, puts money into
## the gate once the player has started, and goes to whoever is on the ground. captain also decides for the crew.

var m: SurvivalMatch
var wish := "rifle"
var captain := false
var _press := 0.0
var _job := {}
var _job_t := 0.0
var _can: Cargo                 ## the can it is going for


func _physics_process(delta: float) -> void:
	var i := me.input
	i.use = false
	i.fire = false
	i.aim = false
	i.move = Vector2.ZERO
	if not me.alive or not me.control:
		return
	if me.swimming:                                  # out again, the short way
		me.yaw = 0.0
		i.move = Vector2(0, 1)
		return
	_phase += delta
	_press -= delta
	_job_t -= delta
	_sense -= delta
	if _sense <= 0.0:
		_sense = 0.15
		leader = _leader()
		_find_foe()
	_track = _track + delta if target else 0.0
	var close := INF if target == null else target.global_position.distance_to(me.global_position)
	var hurt := _wounded()
	if hurt and _help(hurt, close, delta):
		return
	if _job_t <= 0.0:
		_job_t = 0.5
		_job = _errand()
	var urgent: bool = _job.get("urgent", false)
	var to_leader := (leader.global_position - me.global_position) * Vector3(1, 0, 1)
	if target and close < (3.5 if urgent else 16.0):
		_cover(delta, false, to_leader)
	elif not _job.is_empty():
		_go(delta, close)
	elif captain:
		_hold_middle(delta)
	else:
		_escort(delta, false, to_leader)
	_mind_giant(delta)
	if me.health < me.max_health * 0.5 and me.bandages > 0 and close > 6.0:
		i.heal = true
	_mind_weapon()
	_avoid_friends()
	_unstick_check(delta)


## Nobody stands next to a giant: back off while shooting, and dive aside from a blow or a charge.
func _mind_giant(delta: float) -> void:
	for a in m.alive:
		if not a.data.boss or a.state == Ashen.DEAD:
			continue
		var off := (me.global_position - a.global_position) * Vector3(1, 0, 1)
		var d := off.length()
		if d > 8.0:
			continue
		if me._dodge_cd <= 0.0 and (a.state == Ashen.ATTACK and d < 3.6 or a.state == Ashen.CHARGE and d < 5.0):
			me.input.dodge = true
			_move(off.normalized().cross(Vector3.UP) * lean, 1.0)
			return
		var to := world.on_floor(me.global_position + off.normalized() * 5.0 + off.normalized().cross(Vector3.UP) * lean * 2.5)
		if to.distance_to(me.global_position) < 2.0 or not world.walkable(me.global_position, to):
			to = Terminal.RALLY[Terminal.zone_at(me.global_position)]      # cornered: out through the middle
		_move(_step_to(to, delta), 1.0)
		return


func _leader() -> Player:
	if captain or m is DefenseMatch:                 # there everyone minds the generator, not the player
		return me
	if m is MissionMatch:                            # the one with the medicine is the one to stay with
		var h := (m as MissionMatch).holder()
		if h and h.alive and h != me:
			return h
	if m.player.alive:
		return m.player
	for p in m.people:
		if p != me and p.alive:
			return p
	return me


# ------------------------------------------------------------ helping
func _wounded() -> Player:
	var best: Player = null
	var d := INF
	for q: Player in m.bleed:
		if q == me or m.helped_by_other(q, me):
			continue
		var l := q.global_position.distance_to(me.global_position)
		# whoever is closest goes, the others keep shooting
		if m.people.any(func(p: Player) -> bool: return p != me and p != m.player and p.alive and p.global_position.distance_to(q.global_position) < l - 0.5):
			continue
		if l < d:
			d = l
			best = q
	return best


## True when this took the whole turn.
func _help(q: Player, close: float, delta: float) -> bool:
	var to := (q.global_position - me.global_position) * Vector3(1, 0, 1)
	var late: bool = m.bleed[q] < 7.0
	if to.length() < SurvivalRules.REACH * 0.75:
		if close > 4.2 or late or me.busy and close > 2.2:
			me.input.use = true
			return true
		me.input.move = Vector2.ZERO
		_aim_and_fire(delta, close)
		_mind_weapon()
		return true
	if close < 3.0 and not late:
		return false
	_move(_step_to(q.global_position, delta), 1.0)
	if target:
		_aim_and_fire(delta, close)
	else:
		_steer_view(atan2(-to.x, -to.z), -0.05, 0.8, delta)
	_unstick_check(delta)
	return true


# ------------------------------------------------------------ money and jobs
func _shop(kind: String) -> BuyPoint:
	var best: BuyPoint = null
	for s in m.map.shops:
		if s.kind == kind and m.map.is_open(s.zone) and s.stock != 0 and (best == null or s.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position)):
			best = s
	return best


func _errand() -> Dictionary:
	if m is MissionMatch:
		var job := _mission(m as MissionMatch)
		if job.get("first", false):
			return job
		var shop := _shopping()
		return shop if not shop.is_empty() else job
	if m.phase == Match.Phase.BOARDING:
		return {"at": m.harbor.zone.global_position, "near": 1.2, "urgent": true, "press": false}
	var buy := _shopping()
	if not buy.is_empty():
		return buy
	var cash: int = (m.wallets[me] as Wallet).cash
	var gun := m._long_gun(me)
	if m.extracts and not m.map.gates[0].is_open and cash >= SurvivalRules.INSTALMENT and (m.paid > 0 or captain) and (gun or cash >= 900):
		return {"at": m.map.gates[0].global_position + Vector3(0.9 * lean, 0, -1.6), "near": 0.9, "press": true}
	if captain and m.map.open_zones >= 2 and not m.map.powered:
		return {"at": Terminal.POWER + Vector3(1.6, 0, 1.0), "near": 0.8, "press": not m.power_begun, "stay": true}
	var d := m as DefenseMatch
	if d:
		return _guard(d, cash)
	if captain and m.map.powered and not m.calling and gun and m.wave >= (4 if me.arsenal.has(StringName(wish)) else 6):
		return {"at": Terminal.RADIO + Vector3(0, 0, -1.3), "near": 0.8, "press": true}
	return {}


## Its own needs: a gun, then ammunition, a better gun and a bandage.
func _shopping() -> Dictionary:
	var cash: int = (m.wallets[me] as Wallet).cash
	var gun := m._long_gun(me)
	if gun == null:
		var first := _best_gun(cash)
		if first:
			return _to_shop(first)
	else:
		if gun.reserve < gun.data.reserve * 0.3 and cash >= SurvivalRules.ammo_price(gun.data.id, gun.reserve, gun.data.reserve):
			var a := _shop("ammo")
			if a:
				return _to_shop(a)
		var up := _shop(wish)
		if up and not me.arsenal.has(StringName(wish)) and cash >= up.price() + 100:
			return _to_shop(up)
	if me.bandages == 0 and cash >= 450:
		var b := _shop("bandage")
		if b:
			return _to_shop(b)
	return {}


## The work of the mission. Bots begin once the player has, or when nobody has for a while; a captain at once.
func _mission(d: MissionMatch) -> Dictionary:
	var mine := d.load_of(me)
	var work := captain or d.led or d.stage_time > MissionRules.HELP_AFTER
	if d.stage == MissionRules.ESCAPE:
		if d.case.holder == null and not d.people.any(func(p: Player) -> bool: return p != me and p.alive and p.has_node("Bot") and p.global_position.distance_to(d.case.global_position) < me.global_position.distance_to(d.case.global_position) - 0.3):
			return {"at": d.case.global_position, "near": 1.2, "press": true, "urgent": true, "first": true}
		var h := d.holder()
		if h and h != me and not d.aboard(h):      # walk with the one who carries it
			return {"at": h.global_position + Vector3(1.6 * lean, 0, 1.2), "near": 1.6, "press": false, "urgent": true, "first": true} if h.global_position.distance_to(me.global_position) > 4.0 else {}
		return {"at": Harbor.BOARD, "near": 1.2, "press": false, "urgent": true, "first": true}
	if mine:
		return {"at": Terminal.POWER + Vector3(1.6, 0, 1.0), "near": 0.9, "press": true, "urgent": true, "first": true}
	match d.stage:
		MissionRules.FUEL:
			if work:
				var best: Cargo = null
				for c in d._loose():
					if d.people.any(func(p: Player) -> bool: return p != me and p.has_node("Bot") and p.alive and d.load_of(p) == null and p.get_node("Bot").get("_can") == c):
						continue
					if best == null or c.global_position.distance_to(me.global_position) < best.global_position.distance_to(me.global_position):
						best = c
				_can = best
				if best:
					return {"at": best.global_position, "near": 1.1, "press": true}
		MissionRules.POWER:
			if d.power_begun or work:
				return {"at": Terminal.POWER + [Vector3(1.6, 0, 1.0), Vector3(-1.6, 0, -1.7), Vector3(2.4, 0, -1.4), Vector3(-0.8, 0, 2.6)][d.people.find(me)], "near": 0.9, "press": not d.power_begun, "first": d.power_begun}
		MissionRules.SAFE:
			if work and (d.cracking == null or d.cracking == me) and (captain or not d.player.alive or d.player.global_position.distance_to(d.safe.global_position) > 6.0):
				return {"at": d.safe.global_position + Vector3(0, 0, 1.25), "near": 0.5, "press": false, "hold": true}
			return {"at": d.safe.global_position + [Vector3(0, 0, 1.3), Vector3(-1.8, 0, 3.0), Vector3(2.2, 0, 3.2), Vector3(0.2, 0, 4.4)][d.people.find(me)], "near": 1.3, "press": false}
	return {}


## The generator's guard: mend it when there is room to, help pay for the quay once the player has begun, else stay by it.
func _guard(d: DefenseMatch, cash: int) -> Dictionary:
	if d.post.share() < (0.6 if d.phase == Match.Phase.WAVE else 0.95) and cash >= 150 and not d.mending.keys().any(func(p: Player) -> bool: return p != me):
		var off := (me.global_position - d.post.global_position) * Vector3(1, 0, 1)
		return {"at": d.post.global_position + off.normalized() * 2.0, "near": 0.6, "press": false, "hold": true}
	if not d.map.gates[1].is_open and d.paid > 0 and cash >= 700 and d.phase == Match.Phase.REST:
		return {"at": d.map.gates[1].global_position + Vector3(0.9 * lean, 0, -1.6), "near": 0.9, "press": true}
	return {"at": Terminal.POWER + d.guard_spot(d.people.find(me)), "near": 1.6, "press": false}


func _best_gun(cash: int) -> BuyPoint:
	var best: BuyPoint = null
	for s in m.map.shops:
		if s.is_gun() and m.map.is_open(s.zone) and s.stock != 0 and s.price() <= cash and (best == null or s.kind == wish or (best.kind != wish and s.price() > best.price())):
			best = s
	return best


func _to_shop(s: BuyPoint) -> Dictionary:
	return {"at": s.stand(), "near": 0.7, "press": true}


func _go(delta: float, close: float) -> void:
	var at: Vector3 = _job.at
	var to := (at - me.global_position) * Vector3(1, 0, 1)
	if to.length() > float(_job.near):
		_move(_step_to(at, delta), 1.0)
	elif _job.get("hold", false) and close > 4.0:
		me.input.use = true
		return
	elif _job.press and _press <= 0.0:
		_press = 0.45
		me.input.grab = true
	if target and close < 20.0:
		_aim_and_fire(delta, close)
	elif to.length() > 0.5:
		_steer_view(atan2(-to.x, -to.z), -0.05, 0.6, delta)


func _hold_middle(delta: float) -> void:
	var at: Vector3 = Terminal.RALLY[mini(m.map.open_zones, 3) - 1]
	var to := (at - me.global_position) * Vector3(1, 0, 1)
	if to.length() > 3.0:
		_move(_step_to(at, delta), 0.8)
		_steer_view(atan2(-to.x, -to.z), -0.05, 0.6, delta)
