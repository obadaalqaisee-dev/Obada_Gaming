extends Node
## One phone of a shared room, without a screen. Run by tests/net_test.sh, several at a time, in real time.
## args: host <guests> <mode> <map> | guest <n> [quit seconds]
## Every phone's own player is moved by a bot through the same input a thumb uses.

var s: LanSession
var a: ArenaMatch
var log := {}
var role := ""
var gaps: Array[float] = []


func _say(what: String) -> void:
	print("[%s] %s" % [role, what])


func _ready() -> void:
	Settings.persist = false
	Engine.max_fps = 60
	var x := OS.get_cmdline_user_args()
	if OS.get_environment("WRATH_DIAL") != "" and x[0] == "guest":
		Net.dial = OS.get_environment("WRATH_DIAL").to_int()
	role = x[0] + (x[1] if x[0].begins_with("guest") else "")
	s = LanSession.new()
	s.nick = "Host" if x[0] == "host" else "Friend%s" % x[1]
	Settings.device = role
	s.started.connect(_play)
	s.room_changed.connect(func() -> void:
		if x[0] == "guestcode":
			_say("ENTERED"))
	s.closed.connect(func(why: String) -> void:
		_say("CLOSED %s" % why)
		if x[0].begins_with("guest"):
			get_tree().quit(0))
	if x[0] == "host":
		var c := RoomConfig.new()
		c.set_mode(x[2])
		c.map = x[3]
		c.hero = "faris"
		var e := s.create_room(c)
		_say("OPEN %s code '%s'" % [error_string(e), s.code])
		s.config.minutes = 3
		s.config.limit = int(x[4]) if x.size() > 4 else 12
		for i in 40:
			await get_tree().create_timer(0.5).timeout
			if s.guests().size() == int(x[1]):
				break
		await get_tree().create_timer(0.6).timeout
		_say("SEATS %s" % [s.members.map(func(m: RoomMember) -> String: return "%s/%d%s" % [m.name_key, m.team, "" if m.bot else "*"])])
		s.start_match()
	elif x[0] == "guestcode":                      # by the code, typed on an Arabic keyboard
		var c := ""
		for ch in Net.code():
			c += String.chr(0x660 + ch.to_int())
		if x.size() > 2:
			Net.patience = 6.0
		_say("JOIN %s %s" % [c, error_string(s.join_room(c))])
	else:
		s.hero = "ziad"
		s.gun = "smg"
		await get_tree().create_timer(0.6).timeout
		Net.search(true)
		for i in 20:
			await get_tree().create_timer(0.25).timeout
			if not Net.rooms.is_empty():
				break
		_say("FOUND %s" % [Net.rooms])
		var ip: String = Net.rooms[0].ip if not Net.rooms.is_empty() else "127.0.0.1"
		_say("JOIN %s" % error_string(s.join_room(ip)))
		if x.size() > 2:
			await get_tree().create_timer(float(x[2])).timeout
			_say("PULLED THE PLUG")
			OS.kill(OS.get_process_id())


func _play() -> void:
	a = ArenaMatch.create(s)
	add_child(a)
	a.begin()
	a.add_brain(a.player)
	s.ended.connect(_end)
	var dist := {}
	while is_instance_valid(a) and s.status == MatchSession.Status.LIVE:
		await get_tree().create_timer(0.5).timeout
		if not is_instance_valid(a):
			return
		if not s.is_authority():
			for b in a.boards:                         # the guest's own bot needs someone to think for his crew
				b.tick(a.time, a.brains)
		# where everyone is, by the shared clock of this machine, to compare phones afterwards
		if a.phase == ArenaMatch.Phase.LIVE:
			for p in a.people:
				if p.alive:
					dist["%d:%d" % [roundi(Time.get_unix_time_from_system() * 2.0), p.member.id]] = [snappedf(p.global_position.x, 0.01), snappedf(p.global_position.z, 0.01)]
	log.where = dist


func _end(r: Dictionary) -> void:
	await get_tree().create_timer(0.6).timeout
	var p := a.player
	_say("RESULT %s" % JSON.stringify({"scores": r.scores, "winner": r.winner, "won": r.won, "team": r.team, "seat": s.me, "shots": p.shots, "seats": r.seats.map(func(m: Dictionary) -> Array: return [m.id, m.name, m.team, m.kills, m.deaths])}))
	_say("WHERE %s" % JSON.stringify(log.get("where", {})))
	await get_tree().create_timer(1.5 if s.is_authority() else 0.2).timeout
	if s.is_authority():
		s.leave_room()
	get_tree().quit(0)
