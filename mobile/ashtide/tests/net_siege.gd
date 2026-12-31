extends Node
## One phone of a shared siege, without a screen. Run by tests/net_siege.sh, several at a time, in real time.
## args: host <guests> <mode> <skill> [god] | guest <n> [quit seconds]
## Every phone's own player is moved by a bot through the same input a thumb uses; the host's one leads.
## Each phone notes where people and the Ashen stand and what the numbers are, by this machine's clock, and the
## shell script compares the notes.

var s: LanSession
var m: SurvivalMatch
var role := ""
var god := false
var notes := {}
var told := {}
var worst := 0.0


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
	s = LanSession.new()
	s.nick = "Host" if x[0] == "host" else "Friend%s" % x[1]
	Settings.device = role
	s.started.connect(_play)
	s.ended.connect(_end)
	s.closed.connect(func(why: String) -> void:
		_say("CLOSED %s" % why)
		if role != "host":
			get_tree().quit(0))
	if x[0] == "host":
		god = x.size() > 4 and x[4] == "god"
		var c := RoomConfig.new()
		c.set_mode(x[2])
		c.skill = x[3]
		c.mates = 2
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
			_say("PULLED THE PLUG")
			OS.kill(OS.get_process_id())


func _play() -> void:
	Difficulty.room = s.config.skill
	m = {"survival": SurvivalMatch, "defense": DefenseMatch, "mission": MissionMatch}[s.config.mode].new()
	m.session = s
	add_child(m)
	for i in 20:
		await get_tree().physics_frame
	m.begin()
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


func _end(r: Dictionary) -> void:
	var guns := m.player.arsenal.slots.map(func(x: Arsenal.Slot) -> String: return String(x.data.id))
	_say("RESULT %s" % JSON.stringify({"mode": s.config.mode, "home": r.home, "crew": r.stats.crew, "wave": r.stats.wave, "time": int(r.stats.time), "seat": s.me, "won": s.me in r.home, "shots": m.player.shots, "hits": m.player.hits, "guns": guns}))
	_say("TOLD %s" % JSON.stringify(told))
	_say("NOTES %s" % JSON.stringify(notes))
	await get_tree().create_timer(1.5 if s.is_authority() else 0.2).timeout
	if s.is_authority():
		s.leave_room()
	get_tree().quit(0)
