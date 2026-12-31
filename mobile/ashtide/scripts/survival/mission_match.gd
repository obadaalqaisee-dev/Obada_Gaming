class_name MissionMatch
extends SurvivalMatch
## Mission and extraction: the crew lands on the quay, fuels and starts the generator, opens the safe in the customs
## hall, and carries the medicine back to the tug. There are no waves: they keep coming, more of them at every stage
## and the longer a stage takes. Won when the case and the player are aboard. Lost when nobody is left standing, or
## when the tug has to leave without the case.

signal staged(stage: int)

var stage := -1
var stage_time := 0.0
var cans: Array[Cargo] = []
var poured := 0
var crack := 0.0
var case: Cargo
var safe: SafeBox
var cracking: Player
var led := false                         ## the player has begun the work of this stage, so the bots join in
var why := ""                            ## "case" when the tug left without it
var _lull := 0.0
var _giant := false
var _hurried := false
var _strays := 0.0


func _ready() -> void:
	super()
	extracts = false
	map.opened = [false, true, true]
	map.gates[1].open(true)
	map.gates[0].free = true
	safe = SafeBox.new()
	safe.position = MissionRules.SAFE_AT
	add_child(safe)
	map.belongs(safe, 0)
	var quay: Array = MissionRules.SPOTS[0].duplicate()
	var yard: Array = MissionRules.SPOTS[1].duplicate()
	quay.shuffle()
	yard.shuffle()
	var many := people.size() + MissionRules.CANS
	for i in many:
		var c := Cargo.create("fuel")
		c.position = quay[i] if i < many / 2 and i < 2 else yard[i]
		add_child(c)
		cans.append(c)
	for i in people.size():
		people[i].position = Vector3(0.6 + [0.0, -1.7, 1.7, 0.3][i], 0.05, [13.2, 12.6, 12.4, 11.4][i])
		(wallets[people[i]] as Wallet).cash = MissionRules.START_CASH


func begin() -> void:
	super()
	rest_left = MissionRules.GRACE
	harbor.tug.visible = true                    # it has just put them ashore
	harbor.tug.position = Vector3(1.0, 0, 19.6)
	harbor.tug.rotation.y = 0.0
	harbor.tug.reset_physics_interpolation()
	harbor.depart_tug()
	Sfx.play(&"ship_horn", -8.0, 1.05)
	objective.emit("OBJ_MISSION")
	wave_cleared.emit(rest_left)
	radio.drop("ask")
	radio.drop("start")
	radio.say("mstart")


func title_of(i: int) -> String:
	return "%s %d / %d" % [tr("STAGE"), i + 1, MissionRules.STAGES]


func counts_left() -> bool:
	return false


# ------------------------------------------------------------ stages
func _start_wave(_i: int) -> void:
	_go_to(MissionRules.FUEL)


func _go_to(s: int) -> void:
	led = false
	_giant = MissionRules.giant(s)
	while plan.size() <= s:
		plan.append({})
	plan[s] = {"health": MissionRules.health(s), "rise": 0.12 + 0.08 * s, "gap": MissionRules.gap(s)}
	if s > 0:
		_lull = MissionRules.LULL
		for p in standing():
			(wallets[p] as Wallet).earn(MissionRules.STAGE_PAY)
			p.heal(maxf(0.0, p.max_health * SurvivalRules.BREATH - p.health))
		for p: Player in out.keys():
			_return(p)
		_restock_spots()
	if sync:
		sync.to_all("stage", [s])
	show_stage(s)
	match s:
		MissionRules.POWER: radio.say("mpower")
		MissionRules.ESCAPE: radio.say("mcase")


func show_stage(s: int) -> void:
	stage = s
	stage_time = 0.0
	wave = s
	phase = Phase.WAVE
	if s == MissionRules.ESCAPE:
		tug_left = MissionRules.TUG_IN
	if s > 0:
		Sfx.play(&"wave_clear", -4.0)
	else:
		_war_cry(0)
	wave_started.emit(s, false)
	Sfx.score({&"music_menu": 0.2, &"music_combat": 0.45 + 0.15 * s}, 3.0)
	staged.emit(s)


func _live_step(delta: float) -> void:
	stage_time += delta
	_lull -= delta
	_hunt_step(delta)
	_terror_step(delta)
	_gather_strays(delta)
	if stage == MissionRules.ESCAPE:
		tug_left -= delta
		if tug_left < 13.0 and not _docking:
			_dock()
		if tug_left <= 0.0:
			_begin_boarding(MissionRules.TUG_STAYS)


func _hunt_step(delta: float) -> void:
	_spawn_t -= delta
	if _spawn_t > 0.0 or _lull > 0.0:
		return
	if _giant and stage_time > 14.0:
		_giant = false
		_spawn(&"hulk", 0.0)
	if alive.size() < mini(int(Settings.preset().alive), MissionRules.crowd(stage, standing().size(), stage_time)):
		_spawn_t = float(plan[stage].gap) * randf_range(0.7, 1.3)
		_spawn(MissionRules.kind(stage, randf()), plan[stage].rise)


## Whoever has lost the crew comes in again nearer to it, so the count never fills with bodies nobody meets.
func _gather_strays(delta: float) -> void:
	_strays -= delta
	if _strays > 0.0:
		return
	_strays = 2.0
	for a in alive:
		if standing().all(func(p: Player) -> bool: return p.global_position.distance_to(a.global_position) > 42.0):
			come_again(a)
			return


func can_start_power() -> bool:
	return stage == MissionRules.POWER


func _powered_up() -> void:
	map.power_on()
	if sync:
		sync.to_all("power")
		if not map.is_open(0):
			sync.to_all("open", [0, 0])
	if not map.is_open(0):
		show_open(0, 0)
	radio.say("mhall")
	_go_to(MissionRules.SAFE)


# ------------------------------------------------------------ carrying
func load_of(p: Player) -> Cargo:
	if case and case.holder == p:
		return case
	for c in cans:
		if c.holder == p:
			return c
	return null


func holder() -> Player:
	return case.holder if case else null


func _loose() -> Array[Cargo]:
	var all := cans.filter(func(c: Cargo) -> bool: return not c.used and c.holder == null)
	if case and case.holder == null:
		all.append(case)
	return all


func offer_for(p: Player) -> Dictionary:
	var o := super(p)
	if phase in [Phase.OVER, Phase.INTRO] or not p.alive or not p.control or o.get("kind", "") == "tend":
		return o
	var has := load_of(p)
	if has and has.kind == "fuel" and p.global_position.distance_to(Terminal.POWER) < 2.8:
		return {"kind": "pour", "at": Terminal.POWER, "key": "DO_POUR", "cost": 0, "ok": true, "why": "", "hold": false}
	if has == null:
		for c in _loose():
			if c.global_position.distance_to(p.global_position) < MissionRules.REACH:
				return {"kind": "lift", "what": c, "at": c.global_position, "key": "DO_LIFT_" + c.kind, "cost": 0, "ok": true, "why": "", "hold": false}
	if stage == MissionRules.SAFE and p.global_position.distance_to(safe.global_position) < MissionRules.REACH and (cracking == null or cracking == p):
		return {"kind": "crack", "at": safe.global_position, "key": "DO_CRACK", "cost": 0, "ok": true, "why": "", "hold": true}
	return o


func _do(p: Player, o: Dictionary) -> bool:
	match o.kind:
		"lift":
			_lift(p, o.what)
			return true
		"pour":
			var c := load_of(p)
			c.used = true
			c.put(Terminal.POWER)
			c.visible = false
			p.speed_mult = 1.0
			_tell_cargo(c)
			poured += 1
			(wallets[p] as Wallet).given += 1
			(wallets[p] as Wallet).earn(MissionRules.CAN_PAY)
			Sfx.at(&"spit_burn", Terminal.POWER + Vector3.UP, 2.0, 1.4)
			if poured >= cans.size():
				_go_to(MissionRules.POWER)
			return true
	var ok := super(p, o)
	radio.drop("power")                          # already said when the last can went in
	return ok


func _lift(p: Player, c: Cargo) -> void:
	c.lift(p)
	p.speed_mult = MissionRules.LOAD
	_tell_cargo(c)
	if not p.has_node("Bot"):
		led = true
	Sfx.at(&"pickup", p.global_position + Vector3.UP, 2.0, 0.8)
	if c.kind == "fuel":
		radio.say("mfuel")


func _things() -> Array[Cargo]:
	var all := cans.duplicate()
	if case:
		all.append(case)
	return all


func _tell_cargo(c: Cargo) -> void:
	if sync:
		sync.to_all("cargo", [_things().find(c), sync.id_of(c.holder), c.global_position, c.used])


## The case is the thing after the last can.
func show_cargo(i: int, by: Player, at: Vector3, used: bool) -> void:
	if i == cans.size() and case == null:
		case = Cargo.create("case")
		add_child(case)
	var all := _things()
	if i < 0 or i >= all.size():
		return
	var c := all[i]
	if c.holder and c.holder != by:
		c.holder.speed_mult = 1.0
	c.used = used
	c.visible = not used
	if by:
		c.lift(by)
		by.speed_mult = MissionRules.LOAD
		Sfx.at(&"pickup", by.global_position + Vector3.UP, 2.0, 0.8)
	else:
		c.put(at)
		if used:
			Sfx.at(&"spit_burn", at + Vector3.UP, 2.0, 1.4)


func extra_state() -> Array:
	return [poured, snappedf(crack, 0.001), led, snappedf(stage_time, 0.1)]


func take_extra(a: Array) -> void:
	poured = a[0]
	crack = a[1]
	led = a[2]
	stage_time = a[3]


func full_extra() -> Array:
	return [stage, _things().map(func(c: Cargo) -> Array: return [c.global_position, sync.id_of(c.holder), c.used])]


func take_full_extra(a: Array) -> void:
	for i in (a[1] as Array).size():
		show_cargo(i, sync.player(a[1][i][1]), a[1][i][0], a[1][i][2])
	if a[0] != stage:
		show_stage(a[0])
	if stage == MissionRules.ESCAPE:
		safe.open()


func show_work(p: Player, what: String, whom: Player, on: bool, well: bool) -> void:
	if what != "crack":
		super(p, what, whom, on, well)
		return
	cracking = p if on else null
	p.tend(on, safe.global_position)


func gate_of(zone: int) -> int:
	return 0 if zone == 0 else 1


func title_key() -> String:
	return "MISSION"


func _why() -> String:
	return why


func show_end(how: String, on: Array, reason: String) -> void:
	why = reason
	super(how, on, reason)


func _let_go(p: Player) -> void:
	var c := load_of(p)
	if c == null:
		return
	p.speed_mult = 1.0
	c.put(on_floor(p.global_position) + Vector3.UP * 0.02)
	_tell_cargo(c)
	if c == case:
		radio.say("mdrop")


func _work_step(delta: float) -> void:
	super(delta)
	if stage != MissionRules.SAFE:
		return
	for p in people:
		var on := p.input.use and p.alive and p.control and p.input.move.length() < 0.6 and not tending.has(p) and not _shaky.has(p) and p.global_position.distance_to(safe.global_position) < MissionRules.REACH + 0.2
		if on and cracking == null and offer_for(p).get("kind", "") == "crack":
			cracking = p
			p.tend(true, safe.global_position)
			_tell_work(p, "crack", null, true)
			if not p.has_node("Bot"):
				led = true
		elif cracking == p and not on:
			_stop_cracking()
	if cracking == null:
		return
	crack += delta / MissionRules.CRACK
	if fmod(crack * MissionRules.CRACK, 1.0) < delta:
		Sfx.at(&"tick", safe.global_position + Vector3.UP, 0.0, randf_range(0.7, 1.0))
	if crack >= 1.0:
		var by := cracking
		_stop_cracking()
		(wallets[by] as Wallet).earn(MissionRules.SAFE_PAY)
		safe.open()
		if sync:
			sync.to_all("safe")
		case = Cargo.create("case")
		add_child(case)
		tug_left = MissionRules.TUG_IN
		if load_of(by) == null:
			_lift(by, case)
		else:
			case.put(safe.global_position + Vector3(0, 0, 1.2))
			_tell_cargo(case)
		_go_to(MissionRules.ESCAPE)


## What has been done on the safe stays done.
func _stop_cracking() -> void:
	if cracking:
		var p := cracking
		cracking = null
		p.tend(false)
		_tell_work(p, "crack", null, false)


func _on_struck(amount: float, by: Player, head: bool, p: Player) -> void:
	if cracking == p:
		_stop_cracking()
		_shaky[p] = 0.7
	super(amount, by, head, p)


func _on_fallen(p: Player) -> void:
	if referee:
		if cracking == p:
			_stop_cracking()
		_let_go(p)
	super(p)


# ------------------------------------------------------------ the way out
func _boarding_step(delta: float) -> void:
	boarding_left -= delta
	stage_time += delta
	_hunt_step(delta)
	_terror_step(delta)
	_gather_strays(delta)
	if boarding_left < 25.0 and not _hurried:
		_hurried = true
		Sfx.play(&"ship_horn", -2.0, 0.95)
		radio.say("mhurry")
	var up := standing()
	var on := up.filter(aboard)
	var got := holder() != null and holder() in on
	if got and on.size() == up.size():
		_leave(on)
	elif boarding_left <= 0.0:
		if got:
			_leave(on)
		else:
			why = "case"
			_lose()


func _leave(on: Array) -> void:
	if case:
		case.visible = false
	radio.say("mwin")
	super(on)


func _stats(won: bool) -> Dictionary:
	return super(won).merged({"mission": true, "why": why, "crew_left": not won and why == "" and people.any(func(p: Player) -> bool: return p.alive)}, true)


func _is_best(won: bool) -> bool:
	if not won or Settings.best_mission > 0 and int(time) >= Settings.best_mission:
		return false
	Settings.best_mission = maxi(1, int(time))
	return true


# ------------------------------------------------------------ for the screen
func brief() -> Array:
	var has := load_of(player)
	if phase == Phase.BOARDING:
		var t := "  %s" % ArenaHud.clock(boarding_left)
		if case.holder == null:
			return [tr("M_CASE_DOWN") + t, case.global_position]
		return [tr("M_CASE_BOARD") + t, harbor.zone.global_position]
	match stage:
		MissionRules.POWER: return ["%s  %d%%" % [tr("M_STAY"), int(power * 100)] if power_begun else tr("M_POWER"), Terminal.POWER]
		MissionRules.SAFE: return ["%s  %d%%" % [tr("M_SAFE"), int(crack * 100)], safe.global_position]
		MissionRules.ESCAPE:
			if case.holder == null:
				return [tr("M_CASE_DOWN"), case.global_position]
			return ["%s  %s" % [tr("M_BACK"), ArenaHud.clock(tug_left)], harbor.zone.global_position]
	if has:
		return ["%s  %d / %d" % [tr("M_POUR"), poured, cans.size()], Terminal.POWER]
	var near := Vector3.INF
	for c in _loose():
		if near == Vector3.INF or c.global_position.distance_to(player.global_position) < near.distance_to(player.global_position):
			near = c.global_position
	return ["%s  %d / %d" % [tr("M_FUEL"), poured, cans.size()], near if near != Vector3.INF else Terminal.POWER]


## Things worth a mark on the screen: [where, colour, sign].
func marks() -> Array:
	var all: Array = []
	for c in _loose():
		if c.kind == "fuel" and stage > MissionRules.FUEL:
			continue
		all.append([c.global_position + Vector3.UP * 0.9, c.color(), c.kind])
	if stage <= MissionRules.FUEL and load_of(player) or stage == MissionRules.POWER:
		all.append([Terminal.POWER + Vector3.UP * 1.6, UIKit.EMBER, "power"])
	if stage == MissionRules.SAFE:
		all.append([safe.global_position + Vector3.UP * 1.9, UIKit.EMBER, "safe"])
	if stage == MissionRules.ESCAPE:
		var h := holder()
		if h and h != player:
			all.append([h.global_position + Vector3.UP * 2.3, case.color(), "case"])
		if phase != Phase.BOARDING:                  # the ring has its own mark once it is there
			all.append([Harbor.BOARD + Vector3.UP * 1.6, UIKit.GOOD, "tug"])
	return all


func snapshot() -> Dictionary:
	return super().merged({"stage": stage, "poured": poured, "crack": crack, "case": people.find(holder()) if case else -2, "opened": map.opened})
