class_name LocalSession
extends MatchSession
## A room on this device: one human seat, bots in the rest. No network code and no invites.


func is_authority() -> bool:
	return true


func can_pause() -> bool:
	return true


func create_room(c: RoomConfig) -> Error:
	if status == Status.LIVE:
		return ERR_BUSY
	status = Status.ROOM
	return update_config(c)


func update_config(c: RoomConfig) -> Error:
	if status == Status.IDLE or status == Status.LIVE:
		return ERR_UNAVAILABLE
	if c.siege():                                # those start from their own screen on one phone
		c.set_mode(RoomConfig.MODES[0])
	config = c.sanitize()
	status = Status.ROOM
	_seat()
	room_changed.emit()
	return OK


func set_profile(hero: String, gun: String, team: int) -> void:
	config.hero = hero
	config.gun = gun
	config.team = team
	update_config(config)


func choose_team(team: int) -> Error:
	config.team = team
	return update_config(config)


## Also restarts: a finished or abandoned match goes straight back to a clean one.
func start_match() -> Error:
	if status == Status.IDLE:
		return ERR_UNAVAILABLE
	for m in members:
		m.clear_tally()
	state = {}
	result = {}
	status = Status.LIVE
	room_changed.emit()
	started.emit()
	return OK


func leave_room() -> void:
	if status == Status.IDLE:
		return
	status = Status.IDLE
	members.clear()
	state = {}
	me = -1
	closed.emit("left")


func publish_state(s: Dictionary) -> void:
	if status != Status.LIVE:
		return
	state = s
	state_changed.emit(s)


func publish_result(r: Dictionary) -> void:
	if status != Status.LIVE:
		return
	status = Status.RESULT
	result = r
	ended.emit(r)


func _seat() -> void:
	members.clear()
	me = 0
	var human := RoomMember.new()
	human.name_key = Heroes.name_key(config.hero)
	human.look = config.hero
	human.gun = config.gun
	human.team = config.team
	human.bot = false
	members.append(human)
	for t in 2:
		for i in config.crew_size(t) - int(t == config.team):
			var b := RoomMember.new()
			b.id = members.size()
			b.team = t
			b.name_key = RoomMember.NAMES[t][i]
			b.look = RoomMember.LOOKS[t][i % 2]
			if t != config.team and i == 0:      # the friend you fell out with leads the other crew
				b.look = Heroes.rival(config.hero)
				b.name_key = Heroes.name_key(b.look)
			b.gun = RoomMember.BOT_GUNS[b.id % RoomMember.BOT_GUNS.size()]
			members.append(b)
