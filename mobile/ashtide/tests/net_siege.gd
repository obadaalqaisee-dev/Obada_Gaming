extends Node
## One phone of a shared siege, without a screen. Run by tests/net_siege.sh, several at a time, in real time.
## args: host <guests> <mode> <skill> [god|drill] | guest <n> [quit seconds [back]]
## back: the link is cut instead of the phone, and the guest knocks again five seconds later.
## drill: no fight; the host moves its guest from one job to the next and both check what they see.
## Every phone's own player is moved by a bot through the same input a thumb uses; the host's one leads.
## Each phone notes where people and the Ashen stand and what the numbers are, by this machine's clock, and the
## shell script compares the notes.

var s: LanSession
var m: SurvivalMatch
var role := ""
var god := false
var drill := false
var notes := {}
var told := {}
var cut := false


func _say(what: String) -> void:
	print("[%s] %s" % [role, what])


func _ready() -> void:
	Settings.persist = false
	Settings.quality = "medium"
	Settings.apply()
	Engine.max_fps = 60
	var x := OS.get_cmdline_user_args()
	if OS.get_environment("WRATH_DIAL") != "" and x[0] == "guest":
		Net.dial = OS.get_environment("WRATH_DIAL").to_int()
	role = x[0] + (x[1] if x[0] == "guest" else "")
	Settings.device = role
	_open(x)
	if x[0] == "host":
		god = x.size() > 4 and x[4] == "god"
		var c := RoomConfig.new()
		c.set_mode(x[2])
		c.skill = x[3]
		c.mates = 1 if x.size() > 4 and x[4] == "drill" else 2
		drill = c.mates == 1
		_say("OPEN %s" % error_string(s.create_room(c)))
		for i in 40:
			await get_tree().create_timer(0.5).timeout
			if s.guests().size() == int(x[1]):
				break
		await get_tree().create_timer(0.6).timeout
		_say("SEATS %s" % [s.members.map(func(r: RoomMember) -> String: return "%s%s" % [r.name_key, "" if r.bot else "*"])])
		s.start_match()
	else:
		s.hero = "ziad"
		await get_tree().create_timer(1.5).timeout
		_say("JOIN %s" % error_string(s.join_room("127.0.0.1")))
		if x.size() > 2:
			await get_tree().create_timer(float(x[2])).timeout
			if x.size() > 3:
				cut = true
				var cash: int = m.wallets[m.player].cash
				m.queue_free()
				s.retire()
				_say("CUT with %d$" % cash)
				await get_tree().create_timer(5.0).timeout
				_open(x)
				s.hero = "ziad"
				_say("AGAIN %s" % error_string(s.join_room("127.0.0.1")))
				await get_tree().create_timer(6.0).timeout
				cut = false
				_say("BACK %s" % JSON.stringify({"in": is_instance_valid(m) and m.began, "seat": s.me, "phase": m.phase, "cash": m.wallets[m.player].cash, "guns": m.player.arsenal.slots.size(), "bodies": m.alive.size()}))
				return
			_say("PULLED THE PLUG")
			OS.kill(OS.get_process_id())


func _open(x: PackedStringArray) -> void:
	s = LanSession.new()
	s.nick = "Host" if x[0] == "host" else "Friend%s" % x[1]
	s.started.connect(_play)
	s.ended.connect(_end)
	s.closed.connect(func(why: String) -> void:
		_say("CLOSED %s" % why)
		if role != "host" and not cut:
			get_tree().quit(0))


func _play() -> void:
	Difficulty.room = s.config.skill
	m = {"survival": SurvivalMatch, "defense": DefenseMatch, "mission": MissionMatch}[s.config.mode].new()
	m.session = s
	add_child(m)
	for i in 20:
		await get_tree().physics_frame
	m.begin()
	if s.members.size() == 2:
		if drill:
			await _drill_host()
		else:
			await _drill_guest()
		return
	m.add_brain(m.player, "rifle", s.is_authority())
	m.refused.connect(func(_p: Player, why: String) -> void: told["no " + why] = int(told.get("no " + why, 0)) + 1)
	m.order.connect(func(k: String, _w: String) -> void: told[k] = int(told.get(k, 0)) + 1)
	m.tended.connect(func(_a: Player, _b: Player, ok: bool) -> void: told["tended"] = int(told.get("tended", 0)) + int(ok))
	m.fallen.connect(func(_p: Player) -> void: told["fallen"] = int(told.get("fallen", 0)) + 1)
	m.zone_opened.connect(func(i: int) -> void: told["zone%d" % i] = 1)
	var last := -1
	while is_instance_valid(m) and m.phase != Match.Phase.OVER:
		await get_tree().process_frame
		if not is_instance_valid(m):
			return
		if god and s.is_authority():
			for p in m.people:
				if p.alive:
					p.health = maxf(p.health, 60.0)
			if m is DefenseMatch:
				(m as DefenseMatch).post.health = maxf((m as DefenseMatch).post.health, 600.0)
		var now := roundi(Time.get_unix_time_from_system() * 2.0)
		if now == last:
			continue
		last = now
		var ashen := {}
		for a in m.alive:
			ashen[str(a.get_meta("net", -1)) if s.is_authority() else str(m.sync._bodies.find_key(a))] = [snappedf(a.global_position.x, 0.01), snappedf(a.global_position.z, 0.01)]
		notes[str(now)] = {"p": m.people.map(func(p: Player) -> Array: return [snappedf(p.global_position.x, 0.01), snappedf(p.global_position.z, 0.01), int(p.alive)]), "a": ashen,
			"n": [m.phase, m.wave, m.paid, m.map.open_zones] + m.people.map(func(p: Player) -> int: return m.wallets[p].cash)}


# ------------------------------------------------------------ the drill
func check(ok: bool, what: String) -> void:
	print("%s drill %s: %s" % ["ok   " if ok else "FAIL ", role, what])


func _until(f: Callable, limit := 6.0) -> bool:
	var t := 0.0
	while t < limit:
		if f.call():
			return true
		await get_tree().physics_frame
		t += 1.0 / 60.0
	return false


## Puts the guest somewhere the way the host corrects a wrong place.
func _send(p: Player, at: Vector3) -> void:
	p.set_meta("seen", [NetTrack.clock(), at])
	Net.tell(p.member.peer, "place", [at, m.sync._epoch.get(p.member.id, 0)])
	await get_tree().create_timer(0.5).timeout


func _drill_host() -> void:
	var x := m as MissionMatch
	await _until(func() -> bool: return not m.waiting, 20.0)
	check(not m.waiting, "both phones are ready")
	m.rest_left = 9999.0
	var me := m.player
	var g := m.people[1]
	x._start_wave(0)
	x._lull = INF
	await _send(g, x.cans[0].global_position + Vector3(0.5, 0, 0))
	check(await _until(func() -> bool: return x.load_of(g) == x.cans[0]), "the guest picks up a can")
	await _send(g, Terminal.POWER + Vector3(1.9, 0, 0.9))
	check(await _until(func() -> bool: return x.poured == 1) and m.wallets[g].cash == MissionRules.START_CASH + MissionRules.CAN_PAY, "pours it in and is paid")
	me.global_position = Terminal.POWER + Vector3(3.2, 0.05, 1.6)
	g.hurt(9999.0, Vector3.ZERO)
	check(m.bleed.has(g), "the guest falls")
	await get_tree().create_timer(1.0).timeout
	me.global_position = g.global_position + Vector3(1.0, 0, 0)
	me.input.use = true
	check(await _until(func() -> bool: return g.alive, 8.0), "the host bandages the guest")
	me.input.use = false
	await get_tree().create_timer(0.6).timeout
	me.shield = 0.0
	me.hurt(9999.0, Vector3.ZERO)
	await _send(g, me.global_position + Vector3(1.0, 0, 0))
	check(await _until(func() -> bool: return m.tending.has(g), 4.0), "the guest kneels to help")
	check(await _until(func() -> bool: return me.alive, 9.0) and m.wallets[g].revives == 1, "and gets the host up")
	me.shield = INF
	g.shield = INF
	g.health = 40.0
	g.bandages = 2
	Net.tell(g.member.peer, "drill", ["heal"])
	await get_tree().create_timer(3.0).timeout
	check(g.health > 80.0 and g.bandages == 1, "the guest bandages himself (%d, %d left)" % [g.health, g.bandages])
	for c in x.cans:
		if not c.used:
			c.used = true
	x._go_to(MissionRules.SAFE)
	x._lull = INF
	m.map.power_on()
	m.sync.to_all("power")
	me.global_position = m.map.gates[0].global_position + Vector3(1.5, 0.05, 2.0)
	check(await _until(func() -> bool: return m.map.is_open(0), 3.0), "the free gate opens for someone near")
	await get_tree().create_timer(3.0).timeout
	var shop: BuyPoint = m.map.shops.filter(func(b: BuyPoint) -> bool: return b.kind == "shotgun")[0]
	await _send(g, shop.stand())
	check(await _until(func() -> bool: return g.arsenal.has(&"shotgun")), "the guest buys a gun with his own money (%d left)" % m.wallets[g].cash)
	m._spawn(&"drifter", 0.0)
	var a := m.alive[0]
	a.set_physics_process(false)
	a.health = 60.0
	a.global_position = Vector3(5.5, 0.05, -29.6)
	await _send(g, Vector3(9.5, 0, -29.6))
	Net.tell(g.member.peer, "drill", ["shoot"])
	check(await _until(func() -> bool: return m.alive.is_empty(), 8.0) and m.wallets[g].kills == 1, "and the gun really kills")
	x.crack = 0.6
	await _send(g, x.safe.global_position + Vector3(0.2, 0, 1.4))
	check(await _until(func() -> bool: return x.holder() == g, 14.0) and x.stage == MissionRules.ESCAPE, "the guest opens the safe and takes the case")
	x._lull = INF
	await _send(g, Vector3(6.0, 0, 15.4))
	Net.tell(g.member.peer, "drill", ["swim"])
	check(await _until(func() -> bool: return g.swimming, 5.0), "the host sees him in the water")
	check(await _until(func() -> bool: return not g.swimming and g.global_position.z < 17.0, 9.0), "and out again")
	m.tug_left = 1.0
	me.global_position = Harbor.BOARD
	await get_tree().create_timer(1.6).timeout
	check(m.phase == Match.Phase.BOARDING, "the tug waits for the case")
	await _send(g, Harbor.BOARD + Vector3(1.0, 0, 0))
	check(await _until(func() -> bool: return m.phase == Match.Phase.OVER, 5.0) and m.home.size() == 2, "and leaves with both")


func _drill_guest() -> void:
	var x := m as MissionMatch
	var p := m.player
	var want := [""]
	var seen := {}
	Net.told.connect(func(_f: int, kind: String, d: Array) -> void:
		if kind == "drill":
			want[0] = d[0])
	var t := 0.0
	var press := 0.0
	while is_instance_valid(m) and m.phase != Match.Phase.OVER:
		await get_tree().physics_frame
		if not is_instance_valid(m):
			break
		t += 1.0 / 60.0
		press -= 1.0 / 60.0
		var i := p.input
		var o := p.offer
		i.use = o.get("hold", false)
		if press <= 0.0 and o.get("kind", "") in ["lift", "pour", "buy"] and o.ok and not (o.kind == "buy" and p.arsenal.slots.size() > 1):
			press = 0.5
			i.grab = true
		seen["carried"] = seen.get("carried", false) or x.load_of(p) != null and p.speed_mult < 1.0
		seen["down"] = seen.get("down", false) or m.bleed.has(p) and not p.alive
		seen["up"] = seen.get("up", false) or seen.down and p.alive
		seen["helped host"] = seen.get("helped host", false) or p.busy and m.tending.has(p)
		seen["host down"] = seen.get("host down", false) or not m.people[0].alive
		seen["cracking"] = seen.get("cracking", false) or x.cracking == p and p.busy
		seen["case"] = seen.get("case", false) or x.holder() == p
		seen["swam"] = seen.get("swam", false) or p.swimming
		seen["enemy"] = seen.get("enemy", false) or not m.alive.is_empty()
		match want[0]:
			"heal":
				i.heal = true
				want[0] = ""
			"shoot":
				p.yaw = PI * 0.5
				p.pitch = -0.05
				i.fire = fmod(t, 1.0) < 0.5
				if seen.enemy and m.alive.is_empty():
					i.fire = false
					want[0] = ""
			"swim":
				p.yaw = 0.0 if seen.swam and p.in_water > 1.2 or seen.get("back", false) else PI
				seen["back"] = seen.get("back", false) or seen.swam and p.in_water > 1.2
				i.move = Vector2(0, 1)
				if seen.back and not p.swimming and p.global_position.z < 16.8:
					i.move = Vector2.ZERO
					want[0] = ""
	for k: String in seen:
		check(seen[k], "saw: " + k)
	check(p.arsenal.has(&"shotgun"), "the gun is in his hands on his own phone")


func _end(r: Dictionary) -> void:
	var guns := m.player.arsenal.slots.map(func(x: Arsenal.Slot) -> String: return String(x.data.id))
	_say("RESULT %s" % JSON.stringify({"mode": s.config.mode, "home": r.home, "crew": r.stats.crew, "wave": r.stats.wave, "time": int(r.stats.time), "seat": s.me, "won": s.me in r.home, "shots": m.player.shots, "hits": m.player.hits, "guns": guns}))
	_say("TOLD %s" % JSON.stringify(told))
	_say("NOTES %s" % JSON.stringify(notes))
	await get_tree().create_timer(1.5 if s.is_authority() else 0.2).timeout
	if s.is_authority():
		s.leave_room()
	get_tree().quit(0)
