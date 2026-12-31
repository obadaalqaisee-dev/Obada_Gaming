class_name LanSession
extends MatchSession
## A room shared by phones on the same Wi-Fi. The phone that opened it seats people, runs the match and
## keeps the score; the others see what it sends. Bots fill empty seats and take over for whoever drops out.

var hosting := false
var code := ""
var nick := "?"
var hero := "faris"
var gun := "rifle"
var _guests := {}                    ## host only: peer -> {nick, hero, gun, team}
var _news_t := 0.0
var _kept := {}                      ## host only: device -> seat it lost in this siege, free for it to take again


func _init() -> void:
	Net.told.connect(_on_told)
	Net.guest_left.connect(_on_guest_left)
	Net.connected.connect(_on_connected)
	Net.lost.connect(_on_lost)
	Net.news.connect(_on_news)


func is_authority() -> bool:
	return hosting


func is_online() -> bool:
	return true


# ------------------------------------------------------------ rooms
func create_room(c: RoomConfig) -> Error:
	if status == Status.LIVE:
		return ERR_BUSY
	if not hosting:
		var e := Net.host()
		if e != OK:
			return e
		hosting = true
		_guests.clear()
	code = Net.code()
	status = Status.ROOM
	return update_config(c)


## where: an address from the search, or the five-digit code.
func join_room(where: String) -> Error:
	if status != Status.IDLE:
		return ERR_BUSY
	return Net.seek([where] as Array[String] if "." in where else Net.decode(where))


func _on_connected() -> void:
	Net.tell(1, "hello", [Net.VERSION, nick, hero, gun, Settings.device])


func _on_lost(reason: String) -> void:
	_end("NET_CUT" if status == Status.LIVE and config.siege() and not hosting else reason)


func _end(reason: String) -> void:
	status = Status.IDLE
	members.clear()
	state = {}
	me = -1
	closed.emit(reason)


func leave_room() -> void:
	if hosting:
		Net.tell(0, "bye")
	Net.close_later()
	hosting = false
	_guests.clear()
	_end("left")


func update_config(c: RoomConfig) -> Error:
	if not hosting or status == Status.IDLE or status == Status.LIVE:
		return ERR_UNAVAILABLE
	c.sanitize()
	if c.mode_data().duel and _guests.size() > 1:     # a duel has no seat for a third
		return ERR_UNAVAILABLE
	if c.siege() and _guests.size() >= RoomConfig.CREW:
		return ERR_UNAVAILABLE
	config = c
	hero = config.hero
	gun = config.gun
	status = Status.ROOM
	_seat()
	_share()
	return OK


## Everyone sets their own character, gun and crew; the host only checks that they exist.
func set_profile(h: String, g: String, team: int) -> void:
	hero = Heroes.valid(h)
	gun = g if g in Arsenal.PRIMARIES else "rifle"
	if hosting:
		config.hero = hero
		config.gun = gun
		config.team = clampi(team, 0, 1)
		update_config(config)
	else:
		Net.tell(1, "profile", [hero, gun, clampi(team, 0, 1)])


func choose_team(team: int) -> Error:
	set_profile(hero, gun, team)
	return OK


## Somebody whose link broke in the middle of a siege knocks again: the bot gives the seat back.
func _come_back(from: int, d: Array) -> bool:
	if status != Status.LIVE or not config.siege() or d.size() != 5 or d[0] is not int or d[0] != Net.VERSION or d[4] is not String:
		return false
	var device := str(d[4]).left(24)
	for p: int in _guests.keys():                    # the old link may not have been missed yet
		if _guests[p].device == device:
			_on_guest_left(p)
			Net.kick(p)
	var m := member(int(_kept.get(device, -1)))
	if m == null or not m.bot:
		return false
	_kept.erase(device)
	m.peer = from
	m.bot = false
	_guests[from] = {"nick": m.name_key, "hero": m.look, "gun": m.gun, "team": m.team, "device": device}
	Net.tell(from, "start", [config.to_dict(), _pack()])
	Net.tell(0, "seats", [_pack()])
	seat_found.emit(m)
	return true


func _on_guest(from: int, d: Array) -> void:
	if _come_back(from, d):
		return
	if status == Status.LIVE or status == Status.IDLE:
		Net.tell(from, "no", ["NET_BUSY"])
		return
	if d.size() != 5 or not d.all(func(x: Variant) -> bool: return x is String or x is int) or int(d[0]) != Net.VERSION:
		Net.tell(from, "no", ["NET_VERSION"])
		return
	for p: int in _guests.keys():                    # the same phone again after a cut: its old seat is free
		if _guests[p].device == str(d[4]):
			_guests.erase(p)
			Net.kick(p)
	if config.mode_data().duel and not _guests.is_empty():
		Net.tell(from, "no", ["NET_FULL"])
		return
	if config.siege() and _guests.size() >= RoomConfig.CREW - 1:
		Net.tell(from, "no", ["NET_CREW"])
		return
	_guests[from] = {"nick": Net.clean_name(str(d[1])), "hero": Heroes.valid(str(d[2])), "gun": str(d[3]) if str(d[3]) in Arsenal.PRIMARIES else "rifle", "team": config.team, "device": str(d[4]).left(24)}
	if _people_in(config.team) > 4 and not config.siege():                 # friends sit together while there is room
		_guests[from].team = 1 - config.team
	_seat()
	_share()


func _people_in(t: int) -> int:
	var n := int(config.team == t)
	for g: Dictionary in _guests.values():
		n += int(g.team == t)
	return n


func _on_guest_left(peer: int) -> void:
	if not _guests.has(peer):
		return
	var device: String = _guests[peer].device
	_guests.erase(peer)
	if status == Status.LIVE:                        # his seat keeps playing, under a bot
		for m in members:
			if m.peer == peer:
				m.peer = 0
				m.bot = not config.mode_data().duel
				if config.siege():
					_kept[device] = m.id
				seat_lost.emit(m)
		Net.tell(0, "seats", [_pack()])
	else:
		_seat()
		_share()


## Humans first, then bots up to the size the host asked for. A duel seats the two people and nobody else.
func _seat() -> void:
	members.clear()
	var duel := config.mode_data().duel
	if duel:
		for g: Dictionary in _guests.values():
			g.team = 1 - config.team
	if config.siege():
		for g: Dictionary in _guests.values():
			g.team = 0
	for t in 2:
		var seats: Array[RoomMember] = []
		if t == config.team:
			seats.append(_human(1, nick, hero, gun, t))
		for p: int in _guests:
			var g: Dictionary = _guests[p]
			if g.team == t:
				seats.append(_human(p, g.nick, g.hero, g.gun, t))
		var size := 0 if duel else config.crew_size(t)
		var i := 0
		while seats.size() < size:
			var b := RoomMember.new()
			b.team = t
			b.name_key = RoomMember.NAMES[t][i % 4]
			b.look = RoomMember.LOOKS[t][i % 2]
			b.gun = RoomMember.BOT_GUNS[(seats.size() + t * 3) % RoomMember.BOT_GUNS.size()]
			seats.append(b)
			i += 1
		for m in seats:
			m.id = members.size()
			members.append(m)
	_find_me()


func _human(peer: int, n: String, h: String, g: String, t: int) -> RoomMember:
	var m := RoomMember.new()
	m.peer = peer
	m.bot = false
	m.name_key = n
	m.look = h
	m.gun = g
	m.team = t
	return m


func _find_me() -> void:
	me = -1
	for m in members:
		if m.peer == Net.me():
			me = m.id


func humans() -> int:
	return _guests.size() + 1 if hosting else members.filter(func(m: RoomMember) -> bool: return m.peer != 0).size()


func guests() -> Array:
	return _guests.keys()


func _pack() -> Array:
	return members.map(func(m: RoomMember) -> Dictionary: return m.to_dict())


func _share() -> void:
	Net.show_card({"v": Net.VERSION, "host": nick, "mode": config.mode, "map": config.map, "people": humans(), "open": status == Status.ROOM})
	Net.tell(0, "room", [config.to_dict(), _pack(), int(status), nick])
	room_changed.emit()


# ------------------------------------------------------------ match
func can_start() -> bool:
	return hosting and (not config.mode_data().duel or _guests.size() == 1)


func start_match() -> Error:
	if status == Status.IDLE or not can_start():
		return ERR_UNAVAILABLE
	if status != Status.LIVE:
		_seat()                                       # whoever left since the last match has made room
	for m in members:
		m.clear_tally()
	state = {}
	result = {}
	_kept.clear()
	status = Status.LIVE
	Net.show_card({"v": Net.VERSION, "host": nick, "mode": config.mode, "map": config.map, "people": humans(), "open": false})
	Net.tell(0, "start", [config.to_dict(), _pack()])
	room_changed.emit()
	started.emit()
	return OK


func publish_state(s: Dictionary) -> void:
	if status != Status.LIVE or not hosting:
		return
	state = s
	state_changed.emit(s)
	_news_t -= 0.1
	if _news_t <= 0.0:
		_news_t = 0.2
		Net.spread(_squeeze(s))


func publish_result(r: Dictionary) -> void:
	if status != Status.LIVE or not hosting:
		return
	status = Status.RESULT
	result = r
	Net.tell(0, "end", [r])
	Net.show_card({"v": Net.VERSION, "host": nick, "mode": config.mode, "map": config.map, "people": humans(), "open": true})
	ended.emit(r)


# ------------------------------------------------------------ what arrives
func _on_news(n: Array) -> void:
	if not hosting and status == Status.LIVE and not config.siege():
		state = _unfold(n)
		state_changed.emit(state)


## Only what changes travels, as bare numbers: names and looks were sent once with the room, and one
## small packet gets through a busy Wi-Fi where three do not.
func _squeeze(s: Dictionary) -> Array:
	var pts: Array = s.points.map(func(p: Dictionary) -> Array: return [p.owner, p.control, p.contested, p.pushing])
	var seats: Array = s.seats.map(func(m: Dictionary) -> Array: return [m.id, m.kills, m.deaths, m.assists, m.captures, m.alive, snappedf(m.health, 0.01), m.wait])
	return [s.scores, s.limit, snappedf(s.time, 0.1), s.phase, s.over, s.winner, pts, seats]


func _unfold(n: Array) -> Dictionary:
	if n.size() != 8:
		return state
	var seats: Array = []
	for x: Array in n[7]:
		var m := member(x[0])
		if m == null:
			continue
		m.kills = x[1]
		m.deaths = x[2]
		m.assists = x[3]
		m.captures = x[4]
		var d := m.to_dict()
		d.merge({"alive": x[5], "health": x[6], "wait": x[7]})
		seats.append(d)
	return {"scores": n[0], "limit": n[1], "time": n[2], "phase": n[3], "over": n[4], "winner": n[5], "seats": seats,
		"points": n[6].map(func(p: Array) -> Dictionary: return {"owner": p[0], "control": p[1], "contested": p[2], "pushing": p[3]})}


func _take_room(c: Dictionary, seats: Array) -> void:
	config = RoomConfig.from_dict(c)
	members.clear()
	for d: Variant in seats.slice(0, 8):
		if d is Dictionary:
			members.append(RoomMember.from_dict(d))
	_find_me()


func _on_told(from: int, kind: String, d: Array) -> void:
	if hosting:
		match kind:
			"hello":
				_on_guest(from, d)
			"profile":
				if _guests.has(from) and status != Status.LIVE and d.size() == 3 and d[0] is String and d[1] is String and d[2] is int:
					_guests[from].hero = Heroes.valid(d[0])
					_guests[from].gun = d[1] if d[1] in Arsenal.PRIMARIES else "rifle"
					var t := clampi(d[2], 0, 1)
					if t == _guests[from].team or _people_in(t) < 4:
						_guests[from].team = t
					_seat()
					_share()
		return
	match kind:
		"no":
			Net.close_later()
			_end(str(d[0]))
		"bye":
			Net.close_later()
			_end("NET_HOST_LEFT")
		"room":
			_take_room(d[0], d[1])
			code = ""
			status = Status.ROOM if int(d[2]) != Status.LIVE else Status.LIVE
			host_name = str(d[3])
			room_changed.emit()
		"seats":
			var tally := {}
			for m in members:
				tally[m.id] = m
			for x: Dictionary in d[0]:
				var m: RoomMember = tally.get(int(x.id))
				if m:
					m.bot = x.bot
					m.peer = x.peer
		"start":
			_take_room(d[0], d[1])
			state = {}
			result = {}
			status = Status.LIVE
			room_changed.emit()
			started.emit()
		"end":
			if status == Status.LIVE:
				status = Status.RESULT
				result = d[0]
				var mine := member(me)
				result.team = mine.team if mine else 0
				result.won = me in result.home if result.has("home") else result.winner == result.team
				ended.emit(result)


## Stops listening; the session is about to be replaced.
func retire() -> void:
	if status != Status.IDLE:
		leave_room()
	for s: Array in [[Net.told, _on_told], [Net.guest_left, _on_guest_left], [Net.connected, _on_connected], [Net.lost, _on_lost], [Net.news, _on_news]]:
		if (s[0] as Signal).is_connected(s[1]):
			(s[0] as Signal).disconnect(s[1])
