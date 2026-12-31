class_name SiegeSync
extends ArenaSync
## Keeps survival, defence and the mission the same on every phone in the room. Child of a SurvivalMatch.
##
## The host runs the whole match: the Ashen, money, gates, wounds, the generator, what is carried and how it ends.
## A guest moves and shoots at once on their own screen; pressing a button only asks. The host looks at that person's
## place, money and state with the same offer_for() it uses for bots, and answers with what happened.
## Three kinds of messages: events (in order, never lost), the bodies' places 15 times a second, and numbers 6 times.

const USE := 64                          ## one more bit of the flags: the button is held down
const HERD := 1.0 / 15.0
const NEWS := 1.0 / 6.0
const ANIMS: Array[StringName] = [&"walk_a", &"walk_b", &"run", &"idle", &"attack_a", &"attack_b", &"slam", &"spit", &"roar", &"stagger", &"hit_l", &"hit_r", &"rise"]
const NONE := 31

var m: SurvivalMatch
var _next := 0
var _bodies := {}                        ## number -> Ashen
var _drops_out := {}                     ## number -> Pickup
var _herd_t := 0.0
var _news_t := 0.0
var _ask_t := 0.0


func _init() -> void:
	tells_ready = false                    # when the map is on the screen, not before: see SurvivalMatch.begin


func _ready() -> void:
	m = world as SurvivalMatch
	super()
	Net.news.connect(_on_news)
	if host:
		m.session.seat_found.connect(_on_seat_found)
		m.order.connect(func(key: String, _who: String) -> void: Net.tell(0, "s_say", [key]))


func _exit_tree() -> void:
	super()
	Net.news.disconnect(_on_news)


func _playing() -> bool:
	return m.phase in [Match.Phase.REST, Match.Phase.WAVE, Match.Phase.BOARDING]


func _tracked() -> Array:
	return m.people + m.alive


func _flags(p: Player) -> int:
	return super(p) | (USE if p.input.use and p.input.move.length() < 0.6 else 0)


func _physics_process(delta: float) -> void:
	super(delta)
	if not host:
		return
	for p in m.people:                         # what a guest holds down, as if their thumb were here
		if p.puppet:
			p.input.use = p.alive and p.track.flags() & USE != 0
			p.input.move = Vector2(0, 1) if p.velocity.length() > 2.2 else Vector2.ZERO
	_herd_t -= delta
	if _herd_t <= 0.0:
		_herd_t = HERD
		_send_herd()
	_news_t -= delta
	if _news_t <= 0.0:
		_news_t = NEWS
		Net.spread(_numbers())


# ------------------------------------------------------------ the Ashen
func _number_of(a: Ashen) -> int:
	return a.get_meta("net", -1)


## The clock is sent negative, which tells this packet from the people's.
func _send_herd() -> void:
	var d := PackedFloat32Array([-NetTrack.clock()])
	for a in m.alive:
		var now := ANIMS.find(a._anim.current_animation) if a._anim.is_playing() else -1
		var o := a.global_position
		d.append_array([_number_of(a), o.x, o.z, a._model.rotation.y, now if now >= 0 else NONE, a._anim.get_playing_speed() if now >= 0 else 1.0, maxf(0.0, a.health)])
	Net.stream(0, d)


func _on_stream(from: int, d: PackedFloat32Array) -> void:
	if host or d.is_empty() or d[0] >= 0.0:
		super(from, d)
		return
	if (d.size() - 1) % 7 != 0:
		return
	for x in d:
		if not is_finite(x):
			return
	for i in range(1, d.size(), 7):
		var a: Variant = _bodies.get(int(d[i]))
		if is_instance_valid(a):
			(a as Ashen).told(-d[0], Vector3(d[i + 1], 0.0, d[i + 2]), d[i + 3], int(d[i + 4]), d[i + 5], d[i + 6])


func _birth(a: Ashen, rise: bool) -> Array:
	return [_number_of(a), m._data.keys().find(a.data.id), a.look_index, a.global_position, rise, a.health, a.full_health, a.post != null]


func spawned(a: Ashen, rise: bool) -> void:
	_next += 1
	a.set_meta("net", _next)
	Net.tell(0, "s_born", _birth(a, rise))


func slain(a: Ashen, head: bool, dir: Vector3) -> void:
	_past.erase(a)
	Net.tell(0, "s_slain", [_number_of(a), head, dir])


func moved(a: Ashen) -> void:
	Net.tell(0, "s_moved", [_number_of(a), a.global_position])


func ember(from: Vector3, velocity: Vector3, burn: float) -> void:
	Net.tell(0, "s_ember", [from, velocity, burn])


func _born(d: Array) -> void:
	if _bodies.has(int(d[0])):
		return
	var kind: StringName = m._data.keys()[clampi(int(d[1]), 0, m._data.size() - 1)]
	var a := Ashen.create(m._data[kind])
	a.puppet = true
	a.look_index = int(d[2])
	a.target = m.player
	a.prey = m.people
	a.fx = m.fx
	a.others = m.alive
	m.add_child(a)
	a.health = d[5]
	a.full_health = d[6]
	a.killed.connect(m._on_killed)
	m.alive.append(a)
	_bodies[int(d[0])] = a
	a.appear(d[3], d[4])
	if a.data.boss:
		m.boss_spawned.emit(a)


# ------------------------------------------------------------ numbers
func _numbers() -> Array:
	var crew: Array = []
	for p in m.people:
		var w: Wallet = m.wallets[p]
		crew.append([w.cash, w.kills, w.revives, w.downs, p.bandages, snappedf(m.bleed.get(p, -1.0), 0.1), snappedf(m.bleed_full.get(p, 1.0), 0.1), snappedf(m.lift.get(p, 0.0), 0.01), snappedf(m.patching.get(p, -1.0), 0.01)])
	return [m.phase, m.wave, snappedf(m.rest_left, 0.1), m.queue.size() + m.alive.size(), snappedf(m.time, 0.1), m.paid, snappedf(m.power, 0.001), m.power_begun, m.calling, snappedf(m.tug_left, 0.1), snappedf(m.boarding_left, 0.1), m.waiting, crew, m.extra_state()]


func _on_news(n: Array) -> void:
	if host or n.size() != 14 or m.phase == Match.Phase.OVER or not m.began:
		return
	m.phase = n[0]
	m.wave = n[1]
	m.rest_left = n[2]
	m.remaining_changed.emit(n[3])
	m.time = n[4]
	if m.paid != int(n[5]):
		m.paid = n[5]
		m.map.gates[m.gate_index].write(m._gate_text())
	m.power = n[6]
	m.power_begun = n[7]
	m.calling = n[8]
	m.tug_left = n[9]
	m.boarding_left = n[10]
	m.waiting = n[11]
	m.harbor.zone.visible = m.phase == Match.Phase.BOARDING
	for i in mini(m.people.size(), (n[12] as Array).size()):
		var p := m.people[i]
		var c: Array = n[12][i]
		(m.wallets[p] as Wallet).mirror(c[0], c[1], c[2], c[3])
		p.bandages = c[4]
		if m.bleed.has(p) and float(c[5]) >= 0.0:
			m.bleed[p] = c[5]
			m.bleed_full[p] = c[6]
			m.lift[p] = c[7]
		if float(c[8]) >= 0.0:
			m.patching[p] = c[8]
		else:
			m.patching.erase(p)
	m.take_extra(n[13])


# ------------------------------------------------------------ the host tells
func to_all(kind: String, data: Array = []) -> void:
	if host:
		Net.tell(0, "s_" + kind, data)


func to_one(p: Player, kind: String, data: Array = []) -> void:
	if host and p.member.peer > 1:
		Net.tell(p.member.peer, "s_" + kind, data)


func id_of(p: Player) -> int:
	return p.member.id if p else -1


func fell(p: Player) -> void:
	p.track.clear()
	to_all("down", [id_of(p), p.global_position, m.bleed.get(p, 0.0)])


## Somebody stands again: where they fell (up), or beside a friend after the wave (back).
func rose(p: Player, fresh: bool) -> void:
	_epoch[p.member.id] = int(_epoch.get(p.member.id, 0)) + 1
	p.track.clear()
	p.set_meta("seen", [NetTrack.clock(), p.global_position])
	(_past.get(p, []) as Array).clear()
	to_all("back" if fresh else "up", [id_of(p), p.global_position, p.yaw, p.health, _epoch[p.member.id]])


func dropped_item(p: Pickup) -> void:
	_next += 1
	var id := _next
	_drops_out[id] = p
	p.tree_exiting.connect(func() -> void:
		_drops_out.erase(id)
		to_all("item_gone", [id]))
	to_all("item", [id, p.kind, p.global_position])


## Everything a phone needs that was not there from the start, for one that was slow to load.
func _send_everything(peer: int) -> void:
	Net.tell(peer, "s_all", [m.map.opened, m.map.powered, m.map.shops.map(func(s: BuyPoint) -> int: return s.stock), m.alive.map(func(a: Ashen) -> Array: return _birth(a, false)),
		_drops_out.keys().map(func(k: int) -> Array: return [k, _drops_out[k].kind, _drops_out[k].global_position]), m.full_extra(), [m.phase, m.wave, m._docking],
		m.people.map(func(p: Player) -> Array: return [p.global_position, p.yaw, p.health, p.alive, m.out.has(p), int(_epoch.get(p.member.id, 0)), p.arsenal.slots.map(func(x: Arsenal.Slot) -> Array: return [String(x.data.id), x.rounds, x.reserve]), m.bleed.get(p, 0.0)])])


# ------------------------------------------------------------ the guest asks
func ask_use(o: Dictionary) -> void:
	if NetTrack.clock() - _ask_t < 0.25:
		return
	_ask_t = NetTrack.clock()
	_send_me_now()
	var s := m.player.arsenal.current()
	Net.tell(1, "s_use", [o.kind, m.map.shops.find(o.shop) if o.has("shop") else -1, _gun_index(m.player), m.player.arsenal.slots.map(func(x: Arsenal.Slot) -> Array: return [String(x.data.id), x.rounds, x.reserve])])


func ask_heal() -> void:
	Net.tell(1, "s_heal")


func im_ready() -> void:
	if not host:
		Net.tell(1, "ready")


func _send_me_now() -> void:
	if m.player.alive:
		_send_me()


## The guest's own count of ammunition is believed only as far as the shots seen here allow.
func _believe(p: Player, slots: Variant) -> void:
	if slots is not Array:
		return
	for x: Variant in (slots as Array).slice(0, 4):
		if x is not Array or x.size() != 3 or x[0] is not String or x[1] is not int or x[2] is not int:
			continue
		for s in p.arsenal.slots:
			if String(s.data.id) == x[0] and not s.data.infinite_reserve and x[1] >= 0 and x[2] >= 0:
				var all := s.rounds + s.reserve
				if int(x[1]) + int(x[2]) <= all + s.data.magazine and int(x[2]) <= s.data.reserve:
					s.rounds = mini(x[1], s.data.magazine)
					s.reserve = x[2]


func _guest_uses(from: int, d: Array) -> void:
	var p := _by_peer(from)
	if p == null or not _playing() or d.size() != 4 or d[0] is not String or d[1] is not int or d[2] is not int:
		return
	if p.alive and p.track.has_any():
		p.global_position = p.track.newest()       # where they are now, not a tenth of a second ago
	if int(d[2]) >= 0 and int(d[2]) < Arsenal.ALL.size() and p.arsenal.has(StringName(Arsenal.ALL[d[2]])):
		p.arsenal.hold(StringName(Arsenal.ALL[d[2]]))
	_believe(p, d[3])
	var o := m.offer_for(p)
	if o.get("kind", "") != d[0] or (o.has("shop") and m.map.shops.find(o.shop) != int(d[1])):
		return
	if m.use(p) and o.kind == "buy":
		var g: Arsenal.Slot = o.get("gun")
		to_one(p, "sold", [d[1], String(g.data.id) if g else "", _gun_before(o, d[2])])


func _gun_before(_o: Dictionary, held: int) -> int:
	return held


func _spend_round(p: Player, gun: WeaponData) -> bool:
	for s in p.arsenal.slots:
		if s.data.id != gun.id:
			continue
		if s.data.infinite_reserve:
			return true
		if s.rounds + s.reserve <= 0:
			return false
		if s.rounds <= 0:                          # they have changed magazines since
			var take := mini(s.data.magazine, s.reserve)
			s.reserve -= take
			s.rounds = take
		s.rounds -= 1
		return true
	return false


# ------------------------------------------------------------ what arrives
func _on_told(from: int, kind: String, d: Array) -> void:
	if not kind.begins_with("s_"):
		if kind == "ready" and host:
			_send_everything(from)
		if kind in ["ready", "shot", "hurt", "hit", "bang", "place", "boom", "barrel"]:
			super(from, kind, d)
		return
	if host:
		match kind:
			"s_use": _guest_uses(from, d)
			"s_heal":
				var p := _by_peer(from)
				if p and p.alive:
					p.input.heal = true
		return
	if m.phase == Match.Phase.OVER and kind not in ["s_say", "s_fin"]:
		return
	var p: Player = player(int(d[0])) if d.size() > 0 and d[0] is int else null
	match kind:
		"s_say":
			var key: String = d[0]
			if key.begins_with("SV_DOWN") and m.bleed.has(m.player):
				key = "SV_YOU"                       # the same call, meant for the one on the ground
			elif key == "SV_YOU" and not m.bleed.has(m.player):
				key = "SV_DOWN1"
			m.order.emit(key, "NORA")
		"s_born": _born(d)
		"s_slain":
			var a: Variant = _bodies.get(int(d[0]))
			_bodies.erase(int(d[0]))
			if is_instance_valid(a):
				(a as Ashen)._die(d[2], d[1])
		"s_moved":
			var a: Variant = _bodies.get(int(d[0]))
			if is_instance_valid(a):
				(a as Ashen).appear(d[1], false)
		"s_ember":
			var e := EmberShot.new()
			e.fx = m.fx
			e.victims = m.people                     # it lands on them here too; only the host takes health
			e.burn = d[2]
			m.add_child(e)
			e.global_position = d[0]
			e.velocity = d[1]
			e.reset_physics_interpolation()
		"s_wave": m.show_wave(d[0], d[1])
		"s_rest": m.show_rest(d[0])
		"s_stage": (m as MissionMatch).show_stage(d[0])
		"s_open": m.show_open(d[0], d[1])
		"s_power": m.map.power_on()
		"s_call": m.show_call()
		"s_dock": m.show_dock()
		"s_board": m.show_boarding(d[0])
		"s_stock":
			m.map.shops[d[0]].stock = d[1]
			m.map.shops[d[0]].refresh()
		"s_sold": _bought(d)
		"s_no": m.refused.emit(m.player, d[0])
		"s_got":
			if d[0] == "ammo":
				m.player.arsenal.refill(0.3)
			m.show_found(d[0])
		"s_item":
			var x := Pickup.create(d[1], null)
			x.life = INF
			m.add_child(x)
			x.global_position = d[2]
			_drops_out[int(d[0])] = x
		"s_item_gone":
			var x: Variant = _drops_out.get(int(d[0]))
			_drops_out.erase(int(d[0]))
			if is_instance_valid(x):
				(x as Node).queue_free()
		"s_down":
			if p and p.alive:
				if p.local:
					p.global_position = d[1]
				p.track.clear()
				p.health = 0.0
				m.bleed[p] = d[2]
				m.bleed_full[p] = d[2]
				m.lift[p] = 0.0
				p.health_changed.emit(0.0, p.max_health)
				p.fall()
				m.show_fallen(p)
		"s_up", "s_back":
			if p:
				if p.local:
					_my_epoch = d[4]
				p.track.clear()
				m.bleed.erase(p)
				m.lift.erase(p)
				m.out.erase(p)
				p.revive(d[1], d[2], 1.8, false, 0.5)
				p.health = d[3]
				p.health_changed.emit(p.health, p.max_health)
				if kind == "s_back":
					p.arsenal.reset_kit(["pistol"])
				if p.local:
					p.camera.current = true
				m.raised.emit(p)
		"s_lost":
			if p:
				m.show_lost(p)
		"s_work":                                    # [who, what, whom, on, done well]
			if p:
				m.show_work(p, d[1], player(int(d[2])), d[3], d[4])
		"s_cry":
			if p:
				m.show_cry(p, d[1])
		"s_cargo":
			(m as MissionMatch).show_cargo(int(d[0]), player(int(d[1])), d[2], d[3])
		"s_safe": (m as MissionMatch).safe.open()
		"s_all": _take_everything(d)
		"s_seat":
			if p:
				m.seat_changed.emit(p, d[1])
		"s_fin": m.show_end(d[0], (d[1] as Array).map(func(i: int) -> Player: return player(i)), d[2])


func _bought(d: Array) -> void:
	var a := m.player.arsenal
	var s: BuyPoint = m.map.shops[d[0]]
	if d[1] != "":
		for x in a.slots:
			if String(x.data.id) == d[1]:
				x.reserve = x.data.reserve
		a.ammo_changed.emit()
	elif s.is_gun():
		var held := StringName(Arsenal.ALL[clampi(d[2], 0, Arsenal.ALL.size() - 1)])
		if a.has(held):
			a.hold(held)                             # it replaces the same gun here as at the host's
		var g: WeaponData = load("res://data/weapons/%s.tres" % s.kind)
		a.take(g.id, a.magazine_of(g), g.reserve)
	Sfx.play(&"pickup", -3.0)
	if s.is_gun():
		Sfx.play(&"reload_rack", -5.0)


func _take_everything(d: Array) -> void:
	for z in 3:
		if d[0][z] and not m.map.opened[z]:
			m.map.open_zone(z, m.gate_of(z))
	if d[1] and not m.map.powered:
		m.map.power_on()
	for i in m.map.shops.size():
		m.map.shops[i].stock = d[2][i]
		m.map.shops[i].refresh()
	for b: Array in d[3]:
		_born(b)
	for x: Array in d[4]:
		if not _drops_out.has(int(x[0])):
			_on_told(1, "s_item", x)
	m.take_full_extra(d[5])
	if d[6][0] == Match.Phase.WAVE and m is not MissionMatch:
		m.show_wave(d[6][1], false)
	if d[6][2]:
		m.show_dock()
	for i in mini(m.people.size(), (d[7] as Array).size()):       # everyone as they are now, for whoever comes back in the middle
		var p := m.people[i]
		var c: Array = d[7][i]
		p.health = c[2]
		if p.local:
			_my_epoch = c[5]
			p.global_position = c[0]
			p.yaw = c[1]
			p.reset_physics_interpolation()
			p.health_changed.emit(p.health, p.max_health)
			if (c[6] as Array).size() > 1:
				p.arsenal.reset_kit((c[6] as Array).map(func(x: Array) -> String: return x[0]))
				for x: Array in c[6]:
					for s in p.arsenal.slots:
						if String(s.data.id) == x[0]:
							s.rounds = x[1]
							s.reserve = x[2]
				p.arsenal.ammo_changed.emit()
		if not c[3] and p.alive:
			_on_told(1, "s_down", [id_of(p), c[0], c[7]])
			if c[4]:
				m.show_lost(p)


## The bot steps aside for the person who is back.
func _on_seat_found(r: RoomMember) -> void:
	for p in m.people:
		if p.member != r:
			continue
		if p.has_node("Bot"):
			var b := p.get_node("Bot")
			p.remove_child(b)
			b.queue_free()
		p.input = PlayerInput.new()
		p.puppet = true
		p.track.clear()
		_epoch[r.id] = int(_epoch.get(r.id, 0)) + 1
		p.set_meta("seen", [NetTrack.clock(), p.global_position])
		_seat_note(p, false)


func _seat_note(p: Player, gone: bool) -> void:
	to_all("seat", [id_of(p), gone])
	m.seat_changed.emit(p, gone)


func _on_seat_lost(r: RoomMember) -> void:
	if not host:
		return
	for p in m.people:
		if p.member == r and p.puppet:
			p.puppet = false
			p.velocity = Vector3.ZERO
			p.input = PlayerInput.new()
			m.add_brain(p, SurvivalMatch.WISHES[r.id % 3])
			_seat_note(p, true)
