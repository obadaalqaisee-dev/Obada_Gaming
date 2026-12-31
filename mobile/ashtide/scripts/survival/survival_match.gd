class_name SurvivalMatch
extends Match
## Survival: a crew of up to four against rising waves. Everyone earns and spends their own money, the crew opens the
## map gate by gate, helps its wounded, calls the tug and gets out.
##
## Everything a person can do goes through offer_for(person) and use(person). Both check the person's place, money and
## state here, so a bot, a thumb and later a message from another phone are all judged by the same rules.

signal cash_changed(who: Player, now: int, by: int)
signal refused(who: Player, key: String)
signal zone_opened(index: int)
signal tended(medic: Player, patient: Player, ok: bool)
signal lost(who: Player)
signal seat_changed(who: Player, gone: bool)      ## a phone dropped out, or is back

const LOOKS := ["faris", "ziad", "layth", "keeper_b"]
const NAMES := {"faris": "HERO_FARIS", "ziad": "HERO_ZIAD", "layth": "LAYTH", "keeper_b": "BOT_HALA"}
const WISHES := ["rifle", "smg", "shotgun"]

var mates := 2                           ## set before the scene enters the tree
var session: MatchSession                ## only in a room shared between phones; null when alone with bots
var sync: SiegeSync
var waiting := false                     ## for slow phones, before anything starts
var began := false
var home: Array = []                     ## seats that made it
var map: Terminal
var radio: Radio
var wallets := {}                        ## Player -> Wallet
var out := {}                            ## people lost until the wave ends
var tending := {}                        ## medic -> patient
var bleed_full := {}                     ## patient -> seconds this fall started with
var paid := 0                            ## put into the first gate so far
var power := 0.0                         ## 0..1 of the generator's start
var power_begun := false
var calling := false
var extracts := true                     ## ends with the tug; other modes end their own way
var gate_index := 0                      ## the gate that is paid for
var gate_price := SurvivalRules.GATE
var tug_left := 0.0
var boarding_left := 0.0
var patching := {}                       ## person bandaging themselves -> seconds done

var _need := {}                          ## medic -> seconds this help takes
var _shaky := {}                         ## medic -> seconds before trying again after being hit
var _cry := {}
var _docking := false
var _slow := 0.0
var _since_kill := 0.0
var _tick := 0.0
var _groan := 0.0
var _lying := {}                         ## supply spot -> what lies there


func _ready() -> void:
	for k: String in ["drifter", "sprinter", "spitter", "hulk"]:
		_data[StringName(k)] = load("res://data/enemies/%s.tres" % k)
	coop = true
	referee = session == null or session.is_authority()
	if session:
		mates = session.members.size() - 1
	plan = [SurvivalRules.wave(0, mates + 1)]
	_build(false, Terminal)
	map = harbor as Terminal
	radio = Radio.new()
	radio.world = self
	radio.mute = not referee
	add_child(radio)
	var first := Heroes.valid(Settings.hero)
	var looks: Array = session.members.map(func(r: RoomMember) -> String: return r.look) if session else [first] + LOOKS.filter(func(l: String) -> bool: return l != first)
	for i in mates + 1:
		_seat(looks[i], i, session.members[i] if session else null)
	if session:
		sync = SiegeSync.new()
		sync.world = self
		sync.name = "Sync"
		add_child(sync)
	fx.camera = player.camera
	map.gates[0].write(_gate_text())
	map.gates[1].free = true


## member: the seat in a shared room; its number is the place in people on every phone.
func _seat(look: String, i: int, member: RoomMember = null) -> void:
	var p := Player.new()
	p.look = look
	p.fx = fx
	p.match_ref = self
	p.member = member
	p.local = member.id == session.me if member else i == 0
	p.position = Terminal.RALLY[0] + Vector3([0.0, -1.8, 1.8, 0.4][i], 0, [0.0, 0.9, 1.1, 2.2][i])
	p.control = false
	add_child(p)
	people.append(p)
	p.arsenal.reset_kit(["pistol"])
	p.bandages = SurvivalRules.START_BANDAGES
	p.regen_cap = Difficulty.foes().regen
	var w := Wallet.new(SurvivalRules.START_CASH)
	wallets[p] = w
	w.changed.connect(func(now: int, by: int) -> void: cash_changed.emit(p, now, by))
	p.died.connect(_on_fallen.bind(p))
	p.struck.connect(_on_struck.bind(p))
	if p.local:
		player = p
	elif member and not (member.bot and referee):
		p.puppet = true
	else:
		add_brain(p, WISHES[(i - 1) % 3])


## captain: plays the whole match, for tests and captures.
func add_brain(p: Player, wish: String, captain := false) -> MateBrain:
	var b := MateBrain.new()
	b.me = p
	b.m = self
	b.world = self
	b.leader = player
	b.wish = wish
	b.captain = captain
	b.skill = load("res://data/bots/normal.tres")
	p.add_child(b)
	return b


func name_of(p: Player) -> String:
	if p.member:
		return p.member.name_key
	return NAMES.get(p.look, "BOT")


func standing() -> Array[Player]:
	return people.filter(func(p: Player) -> bool: return p.alive)


func look_around() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var before := get_viewport().get_camera_3d()
	var eye := Camera3D.new()
	eye.fov = 100.0
	add_child(eye)
	eye.current = true
	for at: Vector3 in Terminal.RALLY:
		for i in 4:
			eye.global_transform = Transform3D(Basis(Vector3.UP, i * PI * 0.5), at + Player.EYE)
			await get_tree().process_frame
	if is_instance_valid(before):
		before.current = true
	eye.queue_free()


func begin() -> void:
	map.close_zones()
	for p in people:
		p.control = true
	player.camera.current = true
	phase = Phase.REST
	rest_left = SurvivalRules.REST_FIRST
	objective.emit("OBJ_SURVIVAL")
	wave_cleared.emit(rest_left)
	Sfx.score({&"music_menu": 0.5})
	radio.say("start")
	radio.say("ask")
	began = true
	if referee:
		_restock_spots()
	if sync:
		waiting = true
		sync.im_ready()


# ------------------------------------------------------------ the loop
func _physics_process(delta: float) -> void:
	if not referee:
		_guest_step(delta)
		return
	if waiting:
		waiting = not sync.everyone_here(delta)
		_update_target()
		return
	if phase in [Phase.REST, Phase.WAVE, Phase.BOARDING]:
		time += delta
		_wounded_step(delta)
		if phase == Phase.OVER:
			return
		_work_step(delta)
		_power_step(delta)
		_doors_step()
	match phase:
		Phase.REST:
			rest_left -= delta
			if rest_left <= 0.0:
				_start_wave(wave + 1)
		Phase.WAVE:
			_live_step(delta)
		Phase.BOARDING:
			_boarding_step(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		_watch_ammo()
	_update_target()


## What goes on while they are coming.
func _live_step(delta: float) -> void:
	_spawn_step(delta)
	_terror_step(delta)
	if calling:
		_tug_step(delta)
	elif queue.is_empty() and alive.is_empty():
		_end_wave()
	else:
		_stragglers(delta)


## The line at the top of the screen, and whether the number still to come means anything.
func title_of(i: int) -> String:
	return "%s %d" % [tr("WAVE"), i + 1]


func counts_left() -> bool:
	return true


func _wave_of(i: int) -> Dictionary:
	return SurvivalRules.wave(i, people.size())


func _start_wave(i: int) -> void:
	wave = i
	phase = Phase.WAVE
	_since_kill = 0.0
	var w := _wave_of(i)
	while plan.size() <= i:
		plan.append(w)
	plan[i] = w
	queue = Waves.order(0, [w], Difficulty.foes().crowd * _more())
	_spawn_t = 2.5
	show_wave(i, _is_final(i))
	radio.say("wave")
	remaining_changed.emit(queue.size())


func _is_final(_i: int) -> bool:
	return calling


func _end_wave() -> void:
	for p in standing():
		(wallets[p] as Wallet).earn(SurvivalRules.wave_bonus(wave))
		p.heal(maxf(0.0, p.max_health * SurvivalRules.BREATH - p.health))
	for p: Player in out.keys():
		_return(p)
	for b: ExplosiveBarrel in harbor.barrels:
		if people.all(func(p: Player) -> bool: return p.global_position.distance_to(b.global_position) > 3.0):
			if b.dead and sync:
				sync.barrel_back(harbor.barrels.find(b))
			b.respawn()
	show_rest(SurvivalRules.REST)
	_restock_spots()
	radio.say("clear")
	if not map.gates[0].is_open:
		radio.say("ask")
	elif not map.powered and not power_begun:
		radio.say("power")


## Far wails before anything is seen, groans from where they really are, and a scream when one breaks into reach.
func _terror_step(delta: float) -> void:
	_groan -= delta
	if _groan > 0.0:
		return
	var soft := -9.0 if Settings.calm_scares else 0.0
	var near: Ashen = null
	var d := INF
	for a in alive:
		var l := a.global_position.distance_to(player.global_position)
		if a.state != Ashen.SPAWN and l < d:
			d = l
			near = a
	if near == null or d > 20.0:
		_groan = randf_range(4.0, 8.0)
		var way: Vector3 = _open_ways().pick_random()[0]
		Sfx.at(Sfx.variant("wail", 3), way + Vector3.UP, 2.0 + soft, randf_range(0.7, 0.95))
	elif d > 7.0:
		_groan = randf_range(2.0, 4.5)
		Sfx.at(Sfx.variant("zombie", 5), near.global_position + Vector3.UP * 1.5, 2.0 + soft * 0.5, randf_range(0.7, 0.9))
	else:
		_groan = randf_range(5.0, 9.0)
		if near.alert and near.data.id == &"sprinter" and not Settings.calm_scares:
			Sfx.at(&"scream", near.head_position(), 0.0, randf_range(0.85, 1.05))
		else:
			Sfx.at(Sfx.variant("roar", 5), near.head_position(), 0.0 + soft * 0.5, randf_range(1.0, 1.2))


# ------------------------------------------------------------ where they come from
func _open_ways() -> Array:
	return Terminal.WAYS.filter(func(w: Array) -> bool: return map.is_open(w[1]))


## An opening far from everyone, in a zone where somebody is if there is one.
func pick_way() -> Vector3:
	var up := standing()
	var zones := up.map(func(p: Player) -> int: return Terminal.zone_at(p.global_position))
	var best := Vector3.ZERO
	var score := -INF
	for w: Array in _open_ways():
		var near := INF
		for p in up:
			near = minf(near, p.global_position.distance_to(w[0]))
		var v := (0.0 if near > 11.0 else -40.0) + (6.0 if w[1] in zones else 0.0) - near * 0.25 + randf() * 7.0      # near enough to matter, never on top of anyone
		if v > score:
			score = v
			best = w[0]
	return best


## Open ground 8 to 16 m from somebody outdoors: away from every person, locker and wall. ZERO when there is none.
func pick_ground() -> Vector3:
	var up := standing().filter(func(p: Player) -> bool: return p.global_position.z < 16.8)
	if up.is_empty():
		return Vector3.ZERO
	var nav := get_world_3d().navigation_map
	for i in 8:
		var p: Player = up.pick_random()
		var a := randf() * TAU
		var at := p.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(8.0, 16.0)
		var c := NavigationServer3D.map_get_closest_point(nav, at)
		var z := Terminal.zone_at(c)
		if c.distance_to(at) > 1.0 or c.y > 0.6 or not map.is_open(z) or Terminal.under_roof(c) or absf(c.x) > 33.0 or c.z > 15.4 or c.z < -45.0 or minf(absf(c.z + 18.5), absf(c.z + 0.5)) < 1.6:
			continue
		if people.any(func(q: Player) -> bool: return q.global_position.distance_to(c) < 7.0) or map.shops.any(func(s: BuyPoint) -> bool: return s.global_position.distance_to(c) < 4.0):
			continue
		if not walkable(Terminal.RALLY[z], c):
			continue
		return Vector3(c.x, 0.05, c.z)
	return Vector3.ZERO


func _spawn_step(delta: float) -> void:
	if calling and alive.size() >= int(Difficulty.foes().siege) + 2 * standing().size():      # endless, but never more than the crew can turn to
		return
	super(delta)
	if calling:
		_spawn_t = maxf(_spawn_t, 0.7)


func _spawn(kind: StringName, rise_chance: float) -> void:
	var up := standing()
	if up.is_empty():
		return
	var a := Ashen.create(_data[kind])
	a.target = up.pick_random()
	a.prey = people
	a.fx = fx
	a.others = alive
	a.shore = map.sea_from - 0.7
	add_child(a)
	a.health *= float(plan[maxi(0, wave)].health) * Difficulty.foes().enemy_health * ((0.4 + 0.1 * people.size()) if a.data.boss else 1.0)
	a.full_health = a.health
	a.damage_scale = Difficulty.foes().enemy_damage
	a.threw.connect(func(e: EmberShot) -> void:
		if sync:
			sync.ember(e.global_position, e.velocity, e.burn))
	var at := pick_ground() if kind != &"hulk" and randf() < rise_chance else Vector3.ZERO
	var rise := at != Vector3.ZERO
	if not rise:
		at = pick_way() + Vector3(randf_range(-0.7, 0.7), 0, randf_range(-0.7, 0.7))
	a.killed.connect(_on_killed)
	alive.append(a)
	a.enter(at, rise)
	if sync:
		sync.spawned(a, rise)
	if a.data.boss:
		boss_spawned.emit(a)
		radio.hush(2.0)
		radio.say("hulk")
	elif a.data.ranged:
		radio.say("spit")
	remaining_changed.emit(queue.size() + alive.size())


func _lost_way(a: Ashen) -> bool:
	return standing().all(func(p: Player) -> bool: return p.global_position.distance_to(a.global_position) > 14.0)


func come_again(a: Ashen) -> void:
	a.enter(pick_way(), false)
	if sync:
		sync.moved(a)


## The last few may lose their way. After a while without a kill the far ones come in again closer to the crew.
func _stragglers(delta: float) -> void:
	_since_kill += delta
	if _since_kill < 35.0 or not queue.is_empty() or alive.size() > 4:
		return
	_since_kill = 20.0
	for a in alive:
		if _lost_way(a):
			come_again(a)


func _on_killed(who: Ashen, head: bool) -> void:
	alive.erase(who)
	_since_kill = 0.0
	kills += 1
	if not referee:                              # the host counts and pays
		return
	if sync:
		sync.slain(who, head, who.fell_to)
	var by := who.last_by
	if by:
		(wallets[by] as Wallet).kills += 1
		(wallets[by] as Wallet).headshots += int(head)
	var parts := SurvivalRules.share(who.data.id, head, by, who.dealt)
	for p: Player in parts:
		(wallets[p] as Wallet).earn(parts[p])
	remaining_changed.emit(queue.size() + alive.size())
	_drops += 1
	if who.data.boss:
		radio.hush(1.5)
		_drop("bandage", who.global_position + Vector3(0.8, 0, 0))
		_drop("ammo", who.global_position + Vector3(-0.8, 0, 0))
	elif _drops >= 9 and randf() < 0.4:
		_drops = 0
		_drop("bandage" if randf() < 0.45 else "ammo", who.global_position)


func _drop(kind: String, pos: Vector3) -> void:
	var c := NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, pos)
	if absf(c.x) > 33.6 or c.z < -45.5:                # down one of their holes: nobody should have to follow
		return
	_lay(kind, Vector3(c.x, 0.05, c.z))


func _lay(kind: String, at: Vector3) -> Pickup:
	var p := Pickup.create(kind, null)
	p.anyone = people
	add_child(p)
	p.global_position = at
	p.taken.connect(func(k: String) -> void: _found(p.taker, k))
	if sync:
		sync.dropped_item(p)
	return p


func _found(p: Player, kind: String) -> void:
	if kind == "ammo":
		p.arsenal.refill(0.3)
	else:
		p.bandages = mini(SurvivalRules.MOST_BANDAGES, p.bandages + 1)
	if p == player:
		show_found(kind)
	elif sync:
		sync.to_one(p, "got", [kind])


# ------------------------------------------------------------ what people can do
## The most important thing this person can do where they stand, or {} for nothing.
## kind, at, key (what it is called), cost, ok (allowed now), why (when not), hold (takes time).
func offer_for(p: Player) -> Dictionary:
	if phase in [Phase.OVER, Phase.INTRO] or not p.control:
		return {}
	if not p.alive:
		return {"kind": "call", "at": p.global_position, "key": "DO_CALL", "cost": 0, "ok": bleed.has(p), "why": "", "hold": false} if bleed.has(p) else {}
	var who := _nearest_wounded(p)
	if who:
		var kit := p.bandages > 0 or who.bandages > 0
		return {"kind": "tend", "who": who, "at": who.global_position, "key": "DO_TEND" if kit else "DO_TEND_BARE", "cost": 0, "ok": true, "why": "", "hold": true}
	var w: Wallet = wallets[p]
	var g := map.gates[gate_index]
	if not g.is_open and p.global_position.distance_to(g.global_position) < 3.4:
		var part := mini(SurvivalRules.INSTALMENT, gate_price - paid)
		return {"kind": "gate", "at": g.global_position, "key": "DO_GATE", "cost": part, "ok": w.cash >= part, "why": "NO_CASH", "hold": false}
	for s in map.shops:
		if map.is_open(s.zone) and s.stand().distance_to(p.global_position) < BuyPoint.REACH * 0.8:
			return _shop_offer(p, s, w)
	if can_start_power() and not power_begun and p.global_position.distance_to(Terminal.POWER) < 2.8:
		return {"kind": "power", "at": Terminal.POWER, "key": "DO_POWER", "cost": 0, "ok": true, "why": "", "hold": false}
	if extracts and map.powered and not calling and p.global_position.distance_to(Terminal.RADIO) < 2.6:
		return {"kind": "radio", "at": Terminal.RADIO, "key": "DO_RADIO", "cost": 0, "ok": true, "why": "", "hold": false}
	return {}


func _shop_offer(p: Player, s: BuyPoint, w: Wallet) -> Dictionary:
	var o := {"kind": "buy", "shop": s, "at": s.global_position, "key": s.name_key(), "cost": s.price(), "ok": true, "why": "", "hold": false}
	if s.stock == 0:
		return o.merged({"ok": false, "why": "SOLD_OUT"}, true)
	var gun: Arsenal.Slot = null
	if s.kind == "bandage":
		if p.bandages >= SurvivalRules.MOST_BANDAGES:
			return o.merged({"ok": false, "why": "FULL"}, true)
	elif s.kind == "ammo":
		gun = _long_gun(p)
		if gun == null:
			return o.merged({"ok": false, "why": "NO_GUN"}, true)
	elif p.arsenal.has(StringName(s.kind)):             # already carried: this locker sells its ammunition
		for x in p.arsenal.slots:
			if x.data.id == s.kind:
				gun = x
	else:
		if p.arsenal.slots.size() >= Arsenal.ROOM:
			o.swap = p.arsenal.slots[p.arsenal.index if p.arsenal.index > 0 else p.arsenal.slots.size() - 1].data.name_key
	if gun:
		o.gun = gun
		o.key = "AMMO_FOR"
		o.cost = SurvivalRules.ammo_price(gun.data.id, gun.reserve, gun.data.reserve)
		if gun.reserve >= gun.data.reserve:
			return o.merged({"ok": false, "why": "FULL"}, true)
	if w.cash < o.cost:
		o.merge({"ok": false, "why": "NO_CASH"}, true)
	return o


## The gun ammunition is bought for: the one in hand, or the emptiest when that is the pistol.
func _long_gun(p: Player) -> Arsenal.Slot:
	var cur := p.arsenal.current()
	if not cur.data.infinite_reserve:
		return cur
	var best: Arsenal.Slot = null
	for s in p.arsenal.slots:
		if not s.data.infinite_reserve and (best == null or float(s.reserve) / s.data.reserve < float(best.reserve) / best.data.reserve):
			best = s
	return best


## Does the one-press things. Returns true when it happened; refused says why not.
func use(p: Player) -> bool:
	var o := offer_for(p)
	if o.is_empty() or o.hold:
		return false
	if not o.ok:
		refused.emit(p, o.why)
		if sync:
			sync.to_one(p, "no", [o.why])
		if p == player:
			Sfx.play(&"denied", -7.0)
		return false
	return _do(p, o)


func _do(p: Player, o: Dictionary) -> bool:
	var w: Wallet = wallets[p]
	match o.kind:
		"call":
			_shout(p)
		"gate":
			if not w.pay(o.cost):
				return false
			w.given += o.cost
			paid += o.cost
			map.gates[gate_index].write(_gate_text())
			Sfx.at(&"latch", o.at + Vector3.UP, 4.0, 0.8)
			if paid >= gate_price:
				_open(gate_index + 1)
		"buy":
			if not w.pay(o.cost):
				return false
			_hand_over(p, o)
		"power":
			power_begun = true
			Sfx.at(&"latch", o.at, 4.0, 0.6)
			radio.say("power")
			if phase == Phase.REST:                     # the noise brings them early
				rest_left = minf(rest_left, 4.0)
		"radio":
			_call_tug()
	return true


func _hand_over(p: Player, o: Dictionary) -> void:
	var s: BuyPoint = o.shop
	if o.has("gun"):
		var g: Arsenal.Slot = o.gun
		g.reserve = g.data.reserve
		p.arsenal.ammo_changed.emit()
	elif s.kind == "bandage":
		p.bandages += 1
	else:
		var d: WeaponData = load("res://data/weapons/%s.tres" % s.kind)
		p.arsenal.take(d.id, p.arsenal.magazine_of(d), d.reserve)
		if s.stock > 0:
			s.stock -= 1
			if sync:
				sync.to_all("stock", [map.shops.find(s), s.stock])
	s.refresh()
	Sfx.at(&"pickup", s.global_position + Vector3.UP, 4.0)
	if s.is_gun():
		Sfx.at(&"reload_rack", s.global_position + Vector3.UP, 2.0)


func _gate_text() -> String:
	return "%s\n\u200e%d$ / %d$" % [tr("GATE_PAY"), paid, gate_price]


func _open(i: int) -> void:
	if sync:
		sync.to_all("open", [i, i - 1])
	show_open(i, i - 1)
	radio.drop("ask")
	radio.say("gate" if i == gate_index + 1 else "poweron")


## One press or a held button, for everyone, every tick.
func _work_step(delta: float) -> void:
	for p: Player in _shaky.keys():
		_shaky[p] -= delta
		if _shaky[p] <= 0.0:
			_shaky.erase(p)
	for p in people:
		var i := p.input
		if p == player:
			p.offer = offer_for(p)
		if i.grab and (not p.alive or not is_instance_valid(p.near_drop)):
			i.grab = false
			use(p)
		_tend_step(p, delta)
		_patch_step(p, delta)


func _patch_step(p: Player, delta: float) -> void:
	if p.input.heal and p.alive and not p.busy and p.bandages > 0 and p.health < p.max_health and not patching.has(p):
		patching[p] = 0.0
		p._sound(&"latch", -6.0, 1.3)
	p.input.heal = false
	if not patching.has(p):
		return
	if not p.alive or p.busy:
		patching.erase(p)
		return
	patching[p] += delta
	if patching[p] >= SurvivalRules.PATCH:
		patching.erase(p)
		p.bandages -= 1
		p.heal(SurvivalRules.PATCH_HEAL)
		p._sound(&"confirm", -8.0)


# ------------------------------------------------------------ the wounded
func _on_struck(amount: float, by: Player, _head: bool, p: Player) -> void:
	if sync:
		sync.hurt(p, amount, by.global_position if by else p.struck_from)
	patching.erase(p)
	if tending.has(p):
		_stop_tending(p, true)


func _on_fallen(p: Player) -> void:
	if phase == Phase.OVER or not referee:       # a guest is told, see SiegeSync
		return
	if tending.has(p):
		_stop_tending(p, false)
	patching.erase(p)
	var w: Wallet = wallets[p]
	if standing().is_empty():
		_lose()
		return
	if p.global_position.z > 16.4:               # pulled to the edge, where a friend can reach
		p.global_position = Vector3(clampf(p.global_position.x, -33.0, 33.0), 0.05, 15.6)
		p.reset_physics_interpolation()
	bleed[p] = SurvivalRules.bleed_time(w.downs)
	bleed_full[p] = bleed[p]
	lift[p] = 0.0
	w.downs += 1
	_cry[p] = 1.0
	show_fallen(p)
	if sync:
		sync.fell(p)
	radio.say("you" if p == player else "down")


## The wounded call out by themselves now and then, and whenever the player on the ground presses the button.
func _shout(p: Player) -> void:
	if float(_cry.get(p, 0.0)) > 5.2 and p == player:
		return
	_cry[p] = randf_range(6.0, 8.5)
	var line := "SV_MEDIC%d" % randi_range(1, 2)
	if sync:
		sync.to_all("cry", [sync.id_of(p), line])
	show_cry(p, line)


func show_cry(p: Player, line: String) -> void:
	var who := p.look if p.look in ["faris", "ziad"] else "faris"
	var n := Sfx.voice_name("%s_%s" % [line, who])
	if n != &"":
		Sfx.at(n, p.global_position + Vector3.UP, 5.0, 1.0 if p.look == who else (1.22 if p.look == "keeper_b" else 0.93))
	bark.emit(line, name_of(p))


func _wounded_step(delta: float) -> void:
	for p: Player in bleed.keys():
		_cry[p] = float(_cry.get(p, 0.0)) - delta
		if _cry[p] <= 0.0:
			_shout(p)
		if tending.values().has(p):
			continue
		lift[p] = maxf(0.0, lift[p] - delta * 0.8)
		bleed[p] -= delta
		if bleed[p] <= 0.0:
			bleed.erase(p)
			lift.erase(p)
			show_lost(p)
			if sync:
				sync.to_all("lost", [sync.id_of(p)])
			radio.say("dead")


func _nearest_wounded(p: Player) -> Player:
	if tending.has(p):
		return tending[p]
	var best: Player = null
	var d := SurvivalRules.REACH
	for q: Player in bleed:
		var l := q.global_position.distance_to(p.global_position)
		if q != p and l < d and not tending.values().has(q):
			d = l
			best = q
	return best


## Someone is already on their way to q or helping, other than p.
func helped_by_other(q: Player, p: Player) -> bool:
	for a: Player in tending:
		if a != p and tending[a] == q:
			return true
	return false


func _tend_step(p: Player, delta: float) -> void:
	var held := p.input.use and p.alive and p.control and p.input.move.length() < 0.6
	if not tending.has(p):
		if not held or _shaky.has(p):
			return
		var q := _nearest_wounded(p)
		if q == null:
			return
		tending[p] = q
		_need[p] = SurvivalRules.TEND if p.bandages > 0 or q.bandages > 0 else SurvivalRules.TEND_BARE
		_tell_work(p, "tend", q, true)
		show_hold(p, q)
		return
	var who: Player = tending[p]
	if not held or not bleed.has(who) or who.global_position.distance_to(p.global_position) > SurvivalRules.REACH + 0.3:
		_stop_tending(p, false)
		return
	_lift_step(p, who, delta)


## Hands on someone: the pose and the words, on every phone.
func show_hold(p: Player, q: Player) -> void:
	p.tend(true, q.global_position)
	var who := p.look if p.look in ["faris", "ziad"] else "ziad"
	var n := Sfx.voice_name("SV_HOLD_" + who)
	if n != &"":
		Sfx.at(n, p.global_position + Vector3.UP, 2.0, 1.0 if p.look == who else (1.22 if p.look == "keeper_b" else 0.94), 4.0)
	bark.emit("SV_HOLD", name_of(p))


func _lift_step(p: Player, who: Player, delta: float) -> void:
	lift[who] += delta / float(_need[p])
	if lift[who] < 1.0:
		return
	var kit: bool = _need[p] < SurvivalRules.TEND_BARE
	if kit:
		if p.bandages > 0:
			p.bandages -= 1
		else:
			who.bandages = maxi(0, who.bandages - 1)
	tending.erase(p)
	p.tend(false)
	_tell_work(p, "tend", who, false, true)
	(wallets[p] as Wallet).revives += 1
	(wallets[p] as Wallet).earn(SurvivalRules.REVIVE)
	_raise(who)
	who.health = who.max_health * (SurvivalRules.RISE if kit else SurvivalRules.RISE_BARE)
	who.health_changed.emit(who.health, who.max_health)
	if sync:
		sync.rose(who, false)
	tended.emit(p, who, true)


## hit: an attack broke it off, and the hands need a moment.
func _stop_tending(p: Player, hit: bool) -> void:
	var q: Player = tending[p]
	tending.erase(p)
	p.tend(false)
	_tell_work(p, "tend", q, false)
	if lift.has(q):
		lift[q] = 0.0
	if hit:
		_shaky[p] = 0.7
	tended.emit(p, q, false)


## Lost people come back when the wave is over, with a pistol and what they had saved.
func _return(p: Player) -> void:
	out.erase(p)
	var by: Player = standing()[0]
	var spot := open_ground(by.global_position)
	p.revive(spot if spot != Vector3.INF else heart(), by.yaw, 3.0, false, 0.6)
	p.arsenal.reset_kit(["pistol"])
	if p == player:
		player.camera.current = true
	if sync and referee:
		sync.rose(p, true)
	raised.emit(p)


func _watch_ammo() -> void:
	var dry := 0
	var armed := 0
	for p in standing():
		var g := _long_gun(p)
		if g:
			armed += 1
			dry += int(g.reserve + g.rounds < g.data.reserve * 0.18)
	if armed > 0 and dry * 2 >= armed and phase == Phase.WAVE:
		radio.say("ammo")


# ------------------------------------------------------------ generator, tug, end
func _power_step(delta: float) -> void:
	if not power_begun or map.powered:
		return
	var near := standing().filter(func(p: Player) -> bool: return p.global_position.distance_to(Terminal.POWER) < SurvivalRules.POWER_RING)
	if near.is_empty():
		power = maxf(0.0, power - delta / SurvivalRules.POWER_TIME * 0.5)
		return
	var before := int(power * SurvivalRules.POWER_TIME)
	power += delta / SurvivalRules.POWER_TIME
	if int(power * SurvivalRules.POWER_TIME) > before:
		for p: Player in near:
			(wallets[p] as Wallet).earn(SurvivalRules.POWER_TICK)
	if power >= 1.0:
		power = 1.0
		for p: Player in near:
			(wallets[p] as Wallet).earn(SurvivalRules.POWER_BONUS)
		_powered_up()


## Doors nobody pays for open as soon as somebody walks up to them, from either side.
func _doors_step() -> void:
	for i in map.gates.size():
		var g := map.gates[i]
		if not g.free or g.is_open or not standing().any(func(p: Player) -> bool: return p.global_position.distance_to(g.global_position) < 5.5):
			continue
		var zone := i + 1 if map.is_open(i) else i
		if sync:
			sync.to_all("open", [zone, i])
		show_open(zone, i)
		radio.say("gate")


func heart() -> Vector3:
	return Terminal.RALLY[maxi(0, map.opened.find(true))]


## Each open zone lets more of them in.
func _more() -> float:
	return 0.9 + 0.12 * (map.open_zones - 1)


## Ammunition and bandages lie about in the side buildings and on the barge, renewed when it is quiet.
func _restock_spots() -> void:
	for i in Terminal.SUPPLIES.size():
		var s: Array = Terminal.SUPPLIES[i]
		if map.is_open(s[2]) and not is_instance_valid(_lying.get(i)):
			_lying[i] = _lay(s[0], s[1])


func can_start_power() -> bool:
	return map.open_zones >= 2


func _powered_up() -> void:
	map.power_on()
	if sync:
		sync.to_all("power")
	radio.say("poweron")


func _call_tug() -> void:
	calling = true
	tug_left = SurvivalRules.TUG_TIME
	radio.say("radio")
	if phase == Phase.REST:
		_start_wave(wave + 1)
	else:
		show_call()
		if sync:
			sync.to_all("call")


func _tug_step(delta: float) -> void:
	tug_left -= delta
	if queue.size() < 3:                                # no quiet until it is here
		var more := plan[wave].duplicate()              # the giants that came with the wave are enough
		more.erase("hulk")
		more.spitter = mini(2, more.spitter)
		queue.append_array(Waves.order(0, [more], 0.4))
	if tug_left < 13.0 and not _docking:
		_dock()
	if tug_left <= 0.0:
		queue.clear()
		_begin_boarding(SurvivalRules.TUG_WAITS)
		remaining_changed.emit(0)


func _dock() -> void:
	show_dock()
	if sync:
		sync.to_all("dock")


func _begin_boarding(stays: float) -> void:
	show_boarding(stays)
	if sync:
		sync.to_all("board", [stays])
	radio.say("boat")


func aboard(p: Player) -> bool:
	var d := p.global_position - harbor.zone.global_position
	return p.alive and Vector2(d.x, d.z).length() < 2.6


func _boarding_step(delta: float) -> void:
	boarding_left -= delta
	_trickle -= delta
	if _trickle <= 0.0 and alive.size() < mini(8, int(Settings.preset().alive)):
		_trickle = 1.7
		_spawn(&"sprinter" if randf() < 0.55 else &"drifter", 0.35)
	var up := standing()
	var on := up.filter(aboard)
	if on.size() == up.size() or (boarding_left <= 0.0 and not on.is_empty()):
		_leave(on)
	elif boarding_left <= 0.0:
		_lose()


func _leave(on: Array) -> void:
	phase = Phase.OVER
	home = on
	_tell_end("leave", on)
	harbor.zone.visible = false
	for p in people:
		p.control = false
		p.input = PlayerInput.new()
		if tending.has(p):
			_stop_tending(p, false)
	for i in on.size():
		var p: Player = on[i]
		p.reparent(harbor.tug)
		p.position = [Vector3(-3.5, -0.42, 0), Vector3(-2.3, -0.42, 0.35), Vector3(-3.0, -0.42, 1.0), Vector3(-3.0, -0.42, -0.9)][i]
		p.rotation = Vector3.ZERO
		p.set_physics_process(false)
		p._model.visible = true
		p._model.rotation.y = -0.6 + 0.25 * i
		p.celebrate()
		p.reset_physics_interpolation()
	_cine_t = 0.0
	_cine.current = true
	harbor.depart_tug()
	Sfx.play(&"ship_horn", 0.0, 1.05)
	Sfx.score({&"music_menu": 1.0})
	_finish(player in on, 4.5)


func _tell_end(how: String, on: Array, reason := "") -> void:
	if sync and referee:
		sync.to_all("fin", [how, on.map(func(p: Player) -> int: return sync.id_of(p)), reason])


func _lose() -> void:
	if phase != Phase.OVER:
		_tell_end("lose", [], _why())
	super()


func _why() -> String:
	return ""


## The end as a guest is told it.
func show_end(how: String, on: Array, reason: String) -> void:
	match how:
		"leave": _leave(on.filter(func(p: Player) -> bool: return p != null))
		_: _lose()


func _finish(won: bool, wait: float) -> void:
	if session:                                  # one result for the whole room, from the host
		if referee:
			var all := _stats(not home.is_empty())
			for i in people.size():
				all.crew[i].id = people[i].member.id
			all.best = false
			var r := {"siege": true, "winner": 0, "stats": all, "home": home.map(func(p: Player) -> int: return p.member.id)}
			get_tree().create_timer(wait, true, false, true).timeout.connect(func() -> void: session.publish_result(r))
		return
	var stats := _stats(won)
	stats.best = _is_best(won)
	Settings.wins += int(won)
	Settings.save_file()
	get_tree().create_timer(wait, true, false, true).timeout.connect(func() -> void: finished.emit(won, stats))


func _stats(won: bool) -> Dictionary:
	var rows: Array = []
	for p in people:
		rows.append((wallets[p] as Wallet).to_dict().merged({"name": name_of(p), "me": p == player, "alive": p.alive}))
	return {"survival": true, "crew": rows, "kills": kills, "time": time, "wave": wave + 1, "zones": map.open_zones, "crew_left": not won and people.any(func(p: Player) -> bool: return p.alive)}


func _is_best(_won: bool) -> bool:
	var best := wave + 1 > Settings.best_survival
	Settings.best_survival = maxi(Settings.best_survival, wave + 1)
	return best


## While the player is lost, the camera walks behind a friend.
func _cinematic() -> void:
	if phase == Phase.OVER:
		if harbor.tug.visible:
			super()
		return
	var up := standing()
	if up.is_empty():
		return
	var f: Player = up[0]
	var o := f.get_global_transform_interpolated().origin + Vector3.UP * 1.7
	var b := Basis(Vector3.UP, f.yaw)
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + b.z * 3.4, 1))
	var l := 3.2 if h.is_empty() else maxf(0.4, o.distance_to(h.position) - 0.25)
	var goal := o + b.z * l + Vector3.UP * 0.3
	_cine.global_position = goal if _cine.global_position.distance_to(goal) > 12.0 else _cine.global_position.lerp(goal, 0.12)
	_cine.look_at(o - b.z * 4.0)


# ------------------------------------------------------------ what is seen and heard, on the host and on guests alike
func show_wave(i: int, final: bool) -> void:
	if sync and referee:
		sync.to_all("wave", [i, final])
	wave = i
	phase = Phase.WAVE
	wave_started.emit(i, final)
	Sfx.play(&"wave_start", -3.0)
	_war_cry(mini(i, 5))
	Sfx.score({&"music_menu": 0.2, &"music_combat": minf(1.0, 0.5 + 0.07 * i)}, 3.0)


func show_rest(seconds: float) -> void:
	if sync and referee:
		sync.to_all("rest", [seconds])
	phase = Phase.REST
	rest_left = seconds
	Sfx.play(&"wave_clear", -4.0)
	wave_cleared.emit(rest_left)
	Sfx.score({&"music_menu": 0.7}, 3.5)


func show_open(zone: int, gate: int) -> void:
	map.open_zone(zone, gate)
	fx.add_shake(0.35)
	Sfx.play(&"drum_hit", -4.0)
	radio.hush(1.0)
	zone_opened.emit(zone)


func show_call() -> void:
	Sfx.play(&"ship_horn", -8.0, 0.8)
	wave_started.emit(wave, true)


func show_dock() -> void:
	_docking = true
	harbor.dock_tug()
	Sfx.play(&"ship_horn", 0.0)


func show_boarding(stays: float) -> void:
	phase = Phase.BOARDING
	boarding_left = stays
	harbor.zone.visible = true
	objective.emit("OBJ_BOARD")


func show_found(kind: String) -> void:
	Sfx.play(&"pickup", -4.0)
	toast.emit("PICK_AMMO" if kind == "ammo" else "BANDAGE")


func show_fallen(p: Player) -> void:
	p.collapse()
	Sfx.play(&"sting", -10.0)
	fallen.emit(p)


func show_lost(p: Player) -> void:
	bleed.erase(p)
	lift.erase(p)
	out[p] = true
	p.bleed_out()
	lost.emit(p)


## Someone begins or ends work that keeps both hands busy. well: it was finished, not broken off.
func _tell_work(p: Player, what: String, whom: Player, on: bool, well := false) -> void:
	if sync:
		sync.to_all("work", [sync.id_of(p), what, sync.id_of(whom), on, well])


func show_work(p: Player, what: String, whom: Player, on: bool, well: bool) -> void:
	if what != "tend":
		return
	if on and whom:
		tending[p] = whom
		show_hold(p, whom)
	else:
		tending.erase(p)
		p.tend(false)
		if whom and lift.has(whom) and not well:
			lift[whom] = 0.0
		tended.emit(p, whom, well)


## Which gate is opened with a zone, for phones that were told late.
func gate_of(zone: int) -> int:
	return maxi(0, zone - 1)


# ------------------------------------------------------------ a guest's phone
## Nothing is decided here: clocks run on between two messages, and pressing a button asks the host.
func _guest_step(delta: float) -> void:
	if phase in [Phase.OVER, Phase.INTRO]:
		return
	if not waiting:
		time += delta
		rest_left = maxf(0.0, rest_left - delta)
		tug_left = maxf(0.0, tug_left - delta)
		boarding_left = maxf(0.0, boarding_left - delta)
	for p: Player in bleed:
		if tending.values().has(p):
			lift[p] = minf(1.0, lift[p] + delta / SurvivalRules.TEND)
		else:
			bleed[p] = maxf(0.0, bleed[p] - delta)
	for p: Player in patching:
		patching[p] += delta
	player.offer = offer_for(player)
	var i := player.input
	if i.grab:
		i.grab = false
		var o := player.offer
		if not o.is_empty() and not o.hold:
			if o.ok:
				sync.ask_use(o)
			else:
				refused.emit(player, o.why)
				Sfx.play(&"denied", -7.0)
	if i.heal:
		i.heal = false
		if player.bandages > 0 and player.alive:
			sync.ask_heal()
	if phase != Phase.REST:
		_terror_step(delta)
	_update_target()


## What a mode adds to the numbers sent several times a second, and to the picture for a phone that was slow to load.
func extra_state() -> Array:
	return []


func take_extra(_a: Array) -> void:
	pass


func full_extra() -> Array:
	return []


func take_full_extra(_a: Array) -> void:
	pass


func shot_fired(by: Player, gun: WeaponData, from: Vector3, dirs: PackedVector3Array, point: Vector3) -> void:
	if sync:
		sync.fired(by, gun, from, dirs, point)


func _stood(who: Node3D, view: float) -> Vector3:
	return sync.look_back(who, view) if sync and view >= 0.0 else Vector3.ZERO


func _blast(at: Vector3, radius: float, by: Player) -> void:
	if not referee:
		return
	if sync:
		for i in harbor.barrels.size():
			if harbor.barrels[i].global_position.distance_to(at) < 0.2:
				sync.boom(i)
	super(at, radius, by)


func title_key() -> String:
	return "SURVIVAL"


func _process(delta: float) -> void:
	if out.has(player) and not _cine.current:
		_cine.current = true
	super(delta)


# ------------------------------------------------------------ for the screen and, later, the wire
## The mission right now: [text, where]. The part after two spaces changes without counting as a new mission.
func brief() -> Array:
	if phase == Phase.BOARDING:
		return ["%s  %d" % [tr("OBJ_BOARD"), ceili(boarding_left)], harbor.zone.global_position]
	if calling:
		return ["%s  %s" % [tr("M_TUG"), ArenaHud.clock(tug_left)], Vector3.INF]
	if not map.gates[0].is_open:
		return ["%s  \u200e%d$ / %d$" % [tr("M_GATE"), paid, gate_price], map.gates[0].global_position]
	if not map.powered:
		return ["%s  %d%%" % [tr("M_STAY"), int(power * 100)] if power_begun else tr("M_POWER"), Terminal.POWER]
	return [tr("M_RADIO"), Terminal.RADIO]


## The whole state in plain values: what a server would send, and what the tests compare.
func snapshot() -> Dictionary:
	var crew: Array = []
	for p in people:
		crew.append((wallets[p] as Wallet).to_dict().merged({"look": p.look, "health": p.health, "alive": p.alive, "bleed": bleed.get(p, 0.0), "out": out.has(p), "bandages": p.bandages,
			"guns": p.arsenal.slots.map(func(s: Arsenal.Slot) -> Array: return [String(s.data.id), s.rounds, s.reserve])}))
	return {"phase": phase, "wave": wave, "time": time, "zones": map.open_zones, "paid": paid, "power": power, "calling": calling, "tug": tug_left, "crew": crew}
