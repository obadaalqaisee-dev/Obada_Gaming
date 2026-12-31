class_name DefenseMatch
extends SurvivalMatch
## Defence: the crew starts in the yard with the generator already running, and has to keep it alive through seven
## attacks while the batteries fill. Money, lockers, wounds, bots and the radio are those of survival.
## Won when the last attack is beaten. Lost when the generator dies or nobody is left standing.

var post: GeneratorPost
var mending := {}                        ## person -> work done towards the next paid step
var _whole := 1                          ## size of this attack
var _half := false
var why := ""                            ## "post" when it was lost with the generator, not the crew
var _charged := 0.0


func _ready() -> void:
	super()
	extracts = false
	gate_index = 1
	map.gates[1].free = false
	gate_price = DefenseRules.QUAY
	power_begun = true                       # it was running before anyone came
	map.gates[0].open(true)
	map.opened = [true, true, false]
	map.power_on()
	map.gates[1].write(_gate_text())
	post = GeneratorPost.new()
	post.fx = fx
	post.full = DefenseRules.HEALTH
	post.health = post.full
	post.position = Terminal.POWER
	add_child(post)
	post.struck.connect(_on_post_struck)
	post.broken.connect(_on_post_broken)
	for i in people.size():
		var p := people[i]
		p.position = Terminal.POWER + guard_spot(i)
		(wallets[p] as Wallet).cash = DefenseRules.START_CASH


## Everyone has a side of the generator.
func guard_spot(i: int) -> Vector3:
	return [Vector3(2.6, 0.05, 2.8), Vector3(-2.4, 0.05, -2.6), Vector3(3.4, 0.05, -2.2), Vector3(-1.4, 0.05, 3.4)][i]


func begin() -> void:
	super()
	rest_left = DefenseRules.REST_FIRST
	objective.emit("OBJ_DEFENSE")
	wave_cleared.emit(rest_left)
	radio.drop("ask")
	radio.say("defend")


func charge() -> float:
	if phase == Phase.OVER or not referee:
		return _charged
	var left := queue.size() + alive.size()
	return DefenseRules.charge(maxi(0, wave) + int(phase == Phase.REST and wave >= 0), 1.0 - float(left) / _whole if phase == Phase.WAVE else 0.0)


func _wave_of(i: int) -> Dictionary:
	return DefenseRules.wave(i, people.size())


func _start_wave(i: int) -> void:
	super(i)
	_whole = maxi(1, queue.size())
	if i == DefenseRules.WAVES - 1:
		radio.drop("wave")
		radio.say("last")


func _is_final(i: int) -> bool:
	return i == DefenseRules.WAVES - 1


func _end_wave() -> void:
	if wave >= DefenseRules.WAVES - 1:
		_held()
		return
	super()
	post.mend(post.full * DefenseRules.REST_MEND)
	if not _half and wave + 1 >= DefenseRules.WAVES / 2.0:
		_half = true
		radio.drop("clear")
		radio.say("half")


func _spawn(kind: StringName, rise_chance: float) -> void:
	var n := alive.size()
	super(kind, rise_chance)
	if alive.size() > n and randf() < float(DefenseRules.SEEK.get(kind, 0.0)):
		alive[-1].post = post
		alive[-1].post_blow = DefenseRules.blow(kind)


## They come from every open side, most of them by the nearest ones, so that there is no quiet corner.
func pick_way() -> Vector3:
	var far := _open_ways().filter(func(w: Array) -> bool: return standing().all(func(p: Player) -> bool: return p.global_position.distance_to(w[0]) > 9.0))
	if far.is_empty():
		return super()
	var near := far.filter(func(w: Array) -> bool: return w[1] > 0)
	return (near if not near.is_empty() and randf() < 0.7 else far).pick_random()[0]


func pick_ground() -> Vector3:
	var at := super()
	return Vector3.ZERO if at.distance_to(Terminal.POWER) < 8.0 else at


func _lost_way(a: Ashen) -> bool:
	return super(a) and a.global_position.distance_to(post.global_position) > 6.0


# ------------------------------------------------------------ the generator
func _on_post_struck(_h: float) -> void:
	radio.say("genlow" if post.share() < 0.35 else "genhit")


func _on_post_broken() -> void:
	if phase == Phase.OVER:
		return
	why = "post"
	_go_dark()
	radio.say("gendead")
	_lose()


func _go_dark() -> void:
	map.black_out()
	fx.add_shake(0.8)


func _why() -> String:
	return why


func show_end(how: String, on: Array, reason: String) -> void:
	if how == "held":
		_held()
		return
	if reason == "post":
		why = reason
		fx.explode(post.global_position + Vector3.UP * 0.5, 2.0)
		post.health = 0.0
		_go_dark()
	super(how, on, reason)


func extra_state() -> Array:
	return [snappedf(post.health, 1.0), snappedf(charge(), 0.001)]


func take_extra(a: Array) -> void:
	if float(a[0]) < post.health - 0.5:
		post.show_blow()
	post.health = a[0]
	_charged = a[1]


func show_work(p: Player, what: String, whom: Player, on: bool, well: bool) -> void:
	if what != "mend":
		super(p, what, whom, on, well)
		return
	if on:
		mending[p] = 0.0
	else:
		mending.erase(p)
	p.tend(on, post.global_position)


func offer_for(p: Player) -> Dictionary:
	var o := super(p)
	if not o.is_empty() or not p.alive or phase == Phase.OVER or not p.control:
		return o
	if post.health < post.full - 1.0 and p.global_position.distance_to(post.global_position) < DefenseRules.REACH:
		var poor: bool = (wallets[p] as Wallet).cash < DefenseRules.MEND_COST
		return {"kind": "mend", "at": post.global_position, "key": "DO_MEND", "cost": 0, "ok": not poor, "why": "NO_CASH" if poor else "", "hold": true}
	return {}


func _work_step(delta: float) -> void:
	super(delta)
	_charged = charge()
	for p in people:
		_mend_step(p, delta)


## Held like a bandage, paid in small steps by whoever does it, and broken off by any blow.
func _mend_step(p: Player, delta: float) -> void:
	var on := p.input.use and p.alive and p.control and p.input.move.length() < 0.6 and not tending.has(p) and not _shaky.has(p)
	if on and not mending.has(p):
		on = offer_for(p).get("kind", "") == "mend" and (wallets[p] as Wallet).cash >= DefenseRules.MEND_COST
	if on and mending.has(p):
		on = post.health < post.full and p.global_position.distance_to(post.global_position) < DefenseRules.REACH + 0.3
	if not on:
		_stop_mending(p)
		return
	if not mending.has(p):
		mending[p] = 0.0
		p.tend(true, post.global_position)
		_tell_work(p, "mend", null, true)
	mending[p] -= DefenseRules.MEND * delta
	if mending[p] <= 0.0:
		if not (wallets[p] as Wallet).pay(DefenseRules.MEND_COST):
			_stop_mending(p)
			return
		mending[p] += DefenseRules.MEND_STEP
		(wallets[p] as Wallet).mended += int(DefenseRules.MEND_STEP)
		Sfx.at(&"latch", post.global_position + Vector3.UP * 0.6, -2.0, randf_range(0.9, 1.3))
	post.mend(DefenseRules.MEND * delta)


func _stop_mending(p: Player) -> void:
	if mending.erase(p):
		p.tend(false)
		_tell_work(p, "mend", null, false)


func _on_struck(amount: float, by: Player, head: bool, p: Player) -> void:
	if mending.has(p):
		_stop_mending(p)
		_shaky[p] = 0.7
	super(amount, by, head, p)


func _on_fallen(p: Player) -> void:
	if referee:
		_stop_mending(p)
	super(p)


# ------------------------------------------------------------ the end
func _held() -> void:
	phase = Phase.OVER
	home = people
	_tell_end("held", people)
	for p: Player in bleed.keys():
		_raise(p)
	for p: Player in out.keys():
		_return(p)
	for i in people.size():
		var p := people[i]
		_stop_mending(p)
		if tending.has(p):
			_stop_tending(p, false)
		p.input = PlayerInput.new()
		p.global_position = on_floor(Terminal.POWER + guard_spot(i))
		p.celebrate()
		p._body_yaw = PI * 0.25 * i
		p._model.rotation.y = p._body_yaw
		p._model.visible = true
		p.reset_physics_interpolation()
	_cine_t = 0.0
	_cine.current = true
	map.power_on()
	Sfx.play(&"wave_clear", 0.0)
	Sfx.play(&"ship_horn", -6.0, 1.1)
	Sfx.score({&"music_menu": 1.0})
	radio.drop("wave")
	radio.say("done")
	_finish(true, 4.5)


func _cinematic() -> void:
	if phase != Phase.OVER:
		super()
		return
	var a := 0.7 + _cine_t * 0.16
	var at := Terminal.POWER + Vector3(1.0, 1.0, 0.0)
	var eye := at + Vector3(cos(a) * 6.6, 2.3 + _cine_t * 0.1, sin(a) * 6.6)
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, eye, 1))
	if h:
		eye = (h.position as Vector3).lerp(at, 0.08)
	_cine.look_at_from_position(eye, at)


func _stats(won: bool) -> Dictionary:
	return super(won).merged({"defense": true, "why": why, "post": int(post.share() * 100.0), "charge": 100 if won else int(charge() * 100.0), "crew_left": false}, true)


func _is_best(won: bool) -> bool:
	var n := 100 if won else int(charge() * 100.0)
	var best := n > Settings.best_defense
	Settings.best_defense = maxi(Settings.best_defense, n)
	return best


func title_key() -> String:
	return "DEFENSE"


func title_of(i: int) -> String:
	return "%s %d / %d" % [tr("WAVE"), i + 1, DefenseRules.WAVES]


func brief() -> Array:
	var warn := post.quiet < 3.0
	return ["%s  %d%%" % [tr("M_POST_HIT" if warn else "M_DEFEND"), int(charge() * 100.0)], Terminal.POWER]


func snapshot() -> Dictionary:
	return super().merged({"post": post.health, "charge": charge()})
