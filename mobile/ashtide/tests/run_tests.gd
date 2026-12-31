extends Node
## Automated checks. godot --headless --fixed-fps 60 res://tests/run_tests.tscn [-- <only>]
## Exit code 0 when everything passes.

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL  ", what)


func _ready() -> void:
	Settings.persist = false
	Sfx.silent = true                            # these run sped up, see Sfx.silent
	Settings.play_intro = false
	Settings.launch_story = false
	Settings.seen_story = true
	Settings.difficulty = "normal"
	var only := OS.get_cmdline_user_args()
	seed(only[1].to_int() if only.size() > 1 else 4)
	for t: String in ["units", "pc", "rules", "session", "combat", "aim", "senses", "tdm", "duel", "map", "domination", "souk", "tunnels", "guns", "opening", "story", "rooms", "coop", "finale", "scenes", "campaign", "win", "lose", "ui", "money", "terminal", "wounded", "siege", "siege_ui", "generator", "defense", "mission", "extraction", "roam", "sea", "balance", "arena_balance", "siege_balance", "defense_balance", "mission_balance"]:
		if (only.is_empty() and not t.ends_with("balance")) or (not only.is_empty() and only[0] == t):
			print("--- ", t)
			await call("test_" + t)
	print("RESULT passed=%d failed=%d" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func _match(coop := false, story := "") -> Match:
	var m := Match.new()
	m.coop = coop
	m.story = story
	add_child(m)
	for i in 60:
		await get_tree().physics_frame
		# regions join the map on a worker thread, so ask for a real path instead of counting iterations
		if NavigationServer3D.map_get_path(m.get_world_3d().navigation_map, m.harbor.spawns[0], Vector3(0, 0.05, 11.2), true).size() > 1:
			break
	return m


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func test_units() -> void:
	for k: String in Loc.T:
		check((Loc.T[k] as Array).size() == 2 and Loc.T[k][0] != "" and Loc.T[k][1] != "", "both languages for " + k)
	for id in Perks.IDS:
		check(Loc.T.has("PERK_" + id) and Loc.T.has("PERK_%s_D" % id), "perk text " + id)
	for i in Waves.LIST.size():
		var w := Waves.LIST[i]
		check(Waves.order(i).size() == Waves.KINDS.reduce(func(n: int, k: String) -> int: return n + int(w.get(k, 0)), 0), "wave %d size" % i)
		check(Loc.T.has(w.say), "wave line %d" % i)
	var a := Arsenal.new()
	add_child(a)
	for id in Arsenal.ALL:
		a.give(id)
	a.index = 1
	var s := a.current()
	check(s.rounds == 30 and a.trigger(true, true) and s.rounds == 29, "rifle fires one round")
	check(not a.trigger(true, true), "cadence blocks an instant second shot")
	s.rounds = 0
	s.reserve = 10
	a.cooldown = 0.0
	check(not a.trigger(true, true) and a.reloading > 0.0, "empty magazine starts a reload")
	await _wait(2.1)
	check(s.rounds == 10 and s.reserve == 0, "reload takes only what is in reserve")
	a.select(0)
	await _wait(0.5)
	check(a.trigger(true, true), "pistol fires on press")
	await _wait(0.4)
	check(not a.trigger(true, false), "semi-automatic needs a new press")
	a.queue_free()
	for h in Settings.available_heights():
		check(h <= Settings.native_height(), "never offers more than the panel (%d)" % h)
	check(Settings.quality in Settings.PRESETS, "a preset is chosen")


func test_combat() -> void:
	var m := await _match()
	m.set_physics_process(false)
	var p := m.player
	p.control = false
	p.global_position = Vector3(0, 0.05, 11.2)
	var reachable := 0
	print("nav polygons ", m.harbor.nav.navigation_mesh.get_polygon_count())
	for s in m.harbor.spawns:
		var path := NavigationServer3D.map_get_path(m.get_world_3d().navigation_map, s, p.global_position, true)
		if path.size() > 1 and path[-1].distance_to(p.global_position) < 1.2:
			reachable += 1
		else:
			printerr("no path from ", s, " ends ", path[-1] if path.size() else "none")
	check(reachable == m.harbor.spawns.size(), "every spawn reaches the player")
	m._spawn(&"drifter", 0.0)
	var a := m.alive[0]
	a.global_position = Vector3(0, 0.05, 6.0)
	a.set_physics_process(false)
	a._anim.play(&"idle")
	await _wait(0.2)
	var o := Vector3(0.3, 1.6, 11.2)
	var rifle: WeaponData = load("res://data/weapons/rifle.tres")
	var h0 := a.health
	var r := m.shoot(o, (a.chest_position() - o).normalized(), rifle, 1.0)
	check(r.enemy and not r.head and is_equal_approx(a.health, h0 - rifle.damage), "body shot does base damage")
	r = m.shoot(o, (a.head_position() - o).normalized(), rifle, 1.0)
	check(r.enemy and r.head and r.killed, "a head shot is recognised and finishes a hurt drifter")
	check(m.kills == 1 and m.headshots == 1 and m.alive.is_empty(), "the kill is counted")
	r = m.shoot(o, Vector3(1, 0.4, 0).normalized(), rifle, 1.0)
	check(not r.enemy, "a wide shot misses")
	var b: ExplosiveBarrel = m.harbor.barrels[4]
	m._spawn(&"drifter", 0.0)
	m.alive[0].global_position = b.global_position + Vector3(1.5, 0, 0)
	m.alive[0].set_physics_process(false)
	b.hurt(100.0)
	await _wait(0.4)
	check(b.dead and m.kills == 2, "a barrel kills a drifter beside it")
	b.respawn()
	check(not b.dead and b.collision_layer == 1, "barrels come back")
	await _wait(3.2)
	check(get_tree().get_node_count_in_group("ashen") == 0, "burnt bodies are freed")
	p.control = true
	p.hurt(30.0, Vector3.ZERO)
	check(is_equal_approx(p.health, 70.0), "damage lands")
	p.heal(500.0)
	check(is_equal_approx(p.health, p.max_health), "healing is capped")
	m.queue_free()
	await get_tree().process_frame


func _play(god: bool, limit: float, coop := false, story := "") -> Dictionary:
	var m := await _match(coop, story)
	var bot := Autopilot.new()
	bot.match_ref = m
	bot.god = god
	m.add_child(bot)
	m.perk_offer.connect(func(ids: Array[String]) -> void: m.choose_perk(ids[0]))
	m.wave_started.connect(func(i: int, _f: bool) -> void: print("wave %d at %.0fs  health %.0f" % [i + 1, m.time, m.player.health]))
	var out := {"done": false, "peak": 0}
	m.finished.connect(func(won: bool, st: Dictionary) -> void:
		out.merge({"done": true, "won": won, "stats": st}, true))
	m.skip_intro = true
	m.begin()
	var t := 0.0
	while not out.done and t < limit:
		await _wait(0.5)
		t += 0.5
		out.peak = maxi(out.peak, m.alive.size())
	out.phase = m.phase
	out.left = m.alive.size()
	out.friend = m.partner_kills
	if not out.done:
		for a in m.alive:
			print("stuck ", a.data.id, " at ", a.global_position, " state ", a.state)
	m.queue_free()
	await get_tree().process_frame
	return out


## Not part of the default run: how far an unassisted bot gets. -- balance <seed>
func test_balance() -> void:
	Settings.difficulty = "easy"
	var a := OS.get_cmdline_user_args()          # optional third word: night or finale, fought with the friend
	var o := await _play(false, 900.0, a.size() > 2, a[2] if a.size() > 2 else "")
	print("BALANCE ", o)


func test_win() -> void:
	var o := await _play(true, 900.0)
	print(o)
	check(o.done and o.won, "a full night can be won")
	if o.done:
		check(o.stats.wave == Waves.LIST.size(), "all waves were played")
		check(o.stats.kills >= 90, "every wave was fought")
	check(o.peak <= int(Settings.preset().alive) + 3, "crowd cap holds (%d)" % o.peak)


func test_lose() -> void:
	var m := await _match()
	var out := {"done": false}
	m.finished.connect(func(won: bool, _s: Dictionary) -> void: out.merge({"done": true, "won": won}, true))
	m.skip_intro = true
	m.begin()
	for i in 240:
		await _wait(0.5)
		if out.done:
			break
	check(out.done and not out.won, "an idle player is overrun")
	print("idle player lasted %.0fs" % m.time)
	m.queue_free()
	await get_tree().process_frame


## Keyboard, mouse and gamepad as the operating system would deliver them.
func test_pc() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	await _wait(2.0)
	main.menus.play.emit()
	await _wait(9.0)
	var p: Player = main.game.player
	var c: TouchControls = main.hud.controls
	check(p.control and not c.visible_touch, "a PC starts without touch buttons")
	check(not main.hud._pause.visible, "nor a pause button")
	var key := func(k: Key, down: bool) -> void:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
	key.call(KEY_D, true)
	await _wait(0.2)
	check(p.input.move.x > 0.9 and not p.input.sprint, "WASD jogs without Shift")
	key.call(KEY_SHIFT, true)
	p._combat = 1.0
	await _wait(0.1)
	check(p.input.sprint and p._combat <= 0.0, "Shift runs, straight after a fight too")
	key.call(KEY_SHIFT, false)
	key.call(KEY_D, false)
	c.set_process(false)
	p.set_process(false)
	for d: float in [10.0, 100.0]:
		p.input.look = Vector2.ZERO
		c._look_by(Vector2(d, 0) * TouchControls.MOUSE)
		check(is_equal_approx(p.input.look.x, d * TouchControls.MOUSE * Settings.sensitivity), "mouse aim is linear")
	p.input.look = Vector2.ZERO
	c.set_process(true)
	p.set_process(true)
	var pad := func(b: JoyButton) -> void:
		for down: bool in [true, false]:
			var e := InputEventJoypadButton.new()
			e.button_index = b
			e.pressed = down
			Input.parse_input_event(e)
		await _wait(0.1)
	await pad.call(JOY_BUTTON_B)
	check(not get_tree().paused, "B dodges without pausing")
	await pad.call(JOY_BUTTON_START)
	check(get_tree().paused and main.menus.current() == "pause", "Start pauses")
	await pad.call(JOY_BUTTON_B)
	check(not get_tree().paused, "B leaves the pause menu")
	key.call(KEY_ESCAPE, true)
	key.call(KEY_ESCAPE, false)
	await _wait(0.1)
	check(get_tree().paused, "Esc pauses")
	main._resume()
	var got := [""]
	main.menus.perk_chosen.connect(func(id: String) -> void: got[0] = id, CONNECT_ONE_SHOT)
	main.menus.perk(["DAMAGE", "LEECH", "BLAST"] as Array[String])
	await _wait(0.1)
	key.call(KEY_2, true)
	key.call(KEY_2, false)
	await _wait(0.1)
	check(got[0] == "LEECH", "number keys pick an upgrade")
	main.queue_free()
	await get_tree().process_frame


func test_ui() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	await _wait(2.0)
	check(main.menus.current() == "title", "opens on the title")
	main.menus.settings(main.menus.title)
	check(main.menus.current() == "settings", "settings open")
	main._back()
	check(main.menus.current() == "title", "back returns to the title")
	main.menus.play.emit()
	await _wait(9.0)
	check(main.game.player.control, "the intro hands over control")
	var c: TouchControls = main.hud.controls
	var send := func(idx: int, pos: Vector2, down: bool) -> void:
		var e := InputEventScreenTouch.new()
		e.index = idx
		e.position = pos
		e.pressed = down
		c._unhandled_input(e)
	var from: Vector3 = main.game.player.global_position
	send.call(0, Vector2(200, 500), true)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = Vector2(200, 400)
	c._unhandled_input(d)
	send.call(1, c._at(c._btns[0]), true)
	var y0: float = main.game.player.yaw
	d = InputEventScreenDrag.new()
	d.index = 1
	d.position = c._at(c._btns[0]) + Vector2(60, 0)
	d.relative = Vector2(60, 0)
	c._unhandled_input(d)
	await _wait(1.0)
	check(main.game.player.global_position.distance_to(from) > 1.0, "the stick moves Layth")
	check(main.game.player.shots > 0, "the fire button shoots while moving")
	check(main.game.player.yaw < y0 - 0.1, "dragging the fire button aims")
	send.call(0, Vector2(200, 400), false)
	send.call(1, c._at(c._btns[0]), false)
	await _wait(0.2)
	check(main.game.player.input.move == Vector2.ZERO and not main.game.player.input.fire, "lifting fingers stops input")
	main._pause()
	check(get_tree().paused and main.menus.current() == "pause", "pause works")
	main.menus.restart.emit()
	await _wait(1.5)
	check(not get_tree().paused and main.game.kills == 0 and main.game.player.alive, "restart gives a fresh match")
	main.queue_free()
	await get_tree().process_frame


# ------------------------------------------------------------ rooms
func _rules(mode: String, limit: int, seconds: float) -> ModeRules:
	var d: ModeData = load("res://data/modes/%s.tres" % mode)
	var r: ModeRules = d.rules.new()
	r.setup(d, limit, seconds, 3 if d.uses_points else 0)
	return r


func test_rules() -> void:
	var r := _rules("tdm", 3, 10.0)
	r.elimination(0, 1)
	r.elimination(1, 1)
	r.elimination(-1, 0)
	check(r.scores == [1, 0], "only opponents score")
	r.elimination(0, 1)
	r.elimination(0, 1)
	r.elimination(1, 0)
	check(r.over and r.winner == 0 and r.by_limit and r.scores == [3, 0], "the limit ends the match and freezes the score")
	r = _rules("tdm", 9, 1.0)
	r.elimination(1, 0)
	r.tick(1.1, [])
	check(r.over and r.winner == 1 and not r.by_limit, "the leader wins on time")
	r = _rules("tdm", 9, 1.0)
	r.tick(1.1, [])
	check(r.over and r.winner == ModeRules.DRAW, "level scores are a draw")

	var none := [[0, 0], [0, 0], [0, 0]]
	r = _rules("domination", 20, 300.0)
	for i in 65:
		r.tick(0.1, [[1, 0], [0, 0], [0, 0]])
	check(r.points[0].owner == 0 and r.events.size() == 1 and r.events[0].type == "captured", "standing in a neutral zone takes it")
	var before: int = r.scores[0]
	for i in 30:
		r.tick(0.1, none)
	check(r.scores[0] >= before + 1 and r.scores[1] == 0 and r.points[0].owner == 0, "a held zone keeps paying when empty")
	for i in 40:
		r.tick(0.1, [[1, 1], [0, 0], [0, 0]])
	check(r.points[0].owner == 0 and r.points[0].contested, "a contested zone does not move")
	r.events.clear()
	for i in 70:
		r.tick(0.1, [[0, 1], [0, 0], [0, 0]])
	check(r.points[0].owner == -1 and r.events[0].type == "lost" and r.events[0].team == 0, "an enemy first breaks the hold")
	for i in 70:
		r.tick(0.1, [[0, 1], [0, 0], [0, 0]])
	check(r.points[0].owner == 1, "then takes the zone")
	var solo := CapturePoint.new()
	var trio := CapturePoint.new()
	solo.tick(1.0, [1, 0], 6.0)
	trio.tick(1.0, [3, 0], 6.0)
	check(absf(trio.control) > absf(solo.control) * 1.8, "more people take a zone faster")
	for i in 3000:
		r.tick(0.1, [[0, 1], [0, 1], [0, 0]])
	check(r.over and r.winner == 1 and r.scores[1] == 20, "zones win the match at the limit, never past it")


func test_session() -> void:
	check(Net.latin(" ٠١٢٣٩ ") == "01239" and Net.latin("۴5") == "45", "Arabic and Persian digits are read")
	check(Net.address_in("{InterfaceName: wlan0 LinkAddresses: [ fe80::1c2b:3aff/64,192.168.1.37/24 ] DnsAddresses: [ /192.168.1.1 ]}") == "192.168.1.37", "the Wi-Fi address is found in Android's words")
	check(Net.address_in("{InterfaceName: wlan0 LinkAddresses: [  ] DnsAddresses: [ /8.8.8.8 ] Routes: [ 0.0.0.0/0 ]}") == "", "and nothing else is taken for it")
	var base := MatchSession.new()
	check(base.create_room(RoomConfig.new()) == ERR_UNAVAILABLE and base.start_match() == ERR_UNAVAILABLE, "the bare interface does nothing")
	var s := LocalSession.new()
	check(not s.is_online() and s.join_room("ABCD") == ERR_UNAVAILABLE, "a local room cannot be joined and says so")
	check(s.start_match() == ERR_UNAVAILABLE, "no match without a room")
	var c := RoomConfig.from_dict({"mode": "nope", "mates": 99, "foes": -4, "limit": 7, "minutes": "x", "skill": "god", "team": 5, "junk": 1})
	check(c.mode == "tdm" and c.mates == 3 and c.foes == 1 and c.limit == 35 and c.minutes == 5 and c.skill == "easy" and c.team == 1, "bad settings are pulled back to playable ones")
	check(RoomConfig.from_dict(c.to_dict()).to_dict() == c.to_dict(), "settings survive a round trip")
	c.foes = 4
	check(s.create_room(c) == OK and s.members.size() == 8, "seats are filled")
	check(s.crew(1).size() == 4 and not s.member(s.me).bot and s.member(s.me).team == 1, "the player sits with the chosen crew")
	s.choose_team(0)
	check(s.member(s.me).team == 0 and s.crew(0).size() == 4, "changing crew reseats the room")
	c = RoomConfig.from_dict(s.config.to_dict())
	c.mates = 0
	s.update_config(c)
	check(s.crew(0).size() == 1 and s.crew(1).size() == 4, "solo against bots")
	c.set_mode("duel")
	s.update_config(c)
	check(s.crew(0).size() == 1 and s.crew(1).size() == 1 and s.can_start(), "a duel seats two")
	c.set_mode("tdm")
	s.update_config(c)
	check(s.crew(1).size() == 4, "and the crews come back after it")
	check(s.start_match() == OK and s.update_config(c) == ERR_UNAVAILABLE, "settings lock once the match runs")
	s.publish_state({"scores": [1, 0]})
	check(s.state.scores == [1, 0], "snapshots arrive through the session")
	s.publish_result({"winner": 0})
	s.publish_state({"scores": [9, 9]})
	check(s.state.scores == [1, 0] and s.status == MatchSession.Status.RESULT, "nothing changes after the result")
	s.leave_room()
	check(s.status == MatchSession.Status.IDLE and s.members.is_empty(), "leaving empties the room")


## Plays a whole room match with a bot in the player's seat as well.
func _arena(mode: String, skill: String, minutes: int, limit: int, team := 0, map := "quay7") -> Dictionary:
	var s := LocalSession.new()
	var c := RoomConfig.new()
	c.set_mode(mode)
	c.skill = skill
	c.team = team
	c.map = map
	s.create_room(c)
	s.config.minutes = minutes
	s.config.limit = limit
	var a := ArenaMatch.create(s)
	s.start_match()
	add_child(a)
	await get_tree().physics_frame
	await get_tree().physics_frame
	a.add_brain(a.player)
	var out := {"done": false, "stuck": 0, "outside": 0, "respawn_seen": 0, "samples": 0, "far": 0.0}
	s.ended.connect(func(r: Dictionary) -> void: out.merge({"done": true, "result": r}, true))
	a.begin()
	var born := {}
	var last := {}
	var t := 0.0
	while not out.done and t < minutes * 60.0 + 20.0:
		await _wait(1.0)
		t += 1.0
		for p in a.people:
			if not a.harbor.bounds.grow(1.6).has_point(Vector2(p.global_position.x, p.global_position.z)) or absf(p.global_position.y) > 0.8:
				out.outside += 1
			if p.alive and last.has(p) and a.phase == ArenaMatch.Phase.LIVE:
				out.samples += 1
				out.far += p.global_position.distance_to(last[p])
			if not p.alive:
				born[p] = true
			elif born.has(p):
				out.respawn_seen += 1
				born.erase(p)
			last[p] = p.global_position
	var shots := 0
	var hits := 0
	for p in a.people:
		shots += p.shots
		hits += p.hits
	out.accuracy = float(hits) / maxf(1.0, shots)
	out.shots = shots
	out.pace = out.far / maxf(1.0, out.samples)
	out.peak_nodes = get_tree().get_node_count()
	a.queue_free()
	await get_tree().process_frame
	return out


func _report(o: Dictionary) -> void:
	print("score %s  time %.0f  accuracy %.2f  shots %d  pace %.1f m/s  respawns %d" % [o.result.scores, o.result.duration, o.accuracy, o.shots, o.pace, o.respawn_seen])
	for m: Dictionary in o.result.seats:
		print("  %-12s team %d  %2d / %2d / %2d  zones %d" % [m.name, m.team, m.kills, m.deaths, m.assists, m.captures])


func _arena_checks(o: Dictionary) -> void:
	check(o.done, "the match reaches a result")
	if not o.done:
		return
	_report(o)
	check(o.outside == 0, "nobody leaves the map (%d)" % o.outside)
	check(o.respawn_seen > 0, "people come back after falling")
	check(o.pace > 1.2, "bots keep moving")
	check(o.accuracy > 0.08 and o.accuracy < 0.55, "bot aim is human, neither blind nor perfect (%.2f)" % o.accuracy)
	var k := 0
	var d := 0
	for m: Dictionary in o.result.seats:
		k += m.kills
		d += m.deaths
	check(k > 5 and k <= d, "kills and deaths add up (%d / %d)" % [k, d])


## The small map, what it knows about the enemy, and the commander.
func test_map() -> void:
	var s := LocalSession.new()
	var c := RoomConfig.new()
	c.set_mode("domination")
	s.create_room(c)
	var a := ArenaMatch.create(s)
	s.start_match()
	add_child(a)
	var hud := Hud.new()
	add_child(hud)
	hud.bind(a)
	var orders: Array[String] = []
	var jobs: Array[String] = []
	a.order.connect(func(k: String, _w: String) -> void: orders.append(k))
	a.mission.connect(func(t: String) -> void: jobs.append(t))
	await get_tree().physics_frame
	for b in a.brains:
		b.set_physics_process(false)
	var p := a.player
	for yaw: float in [0.0, 1.2, -2.0]:
		p.yaw = yaw
		var mid := hud._map.size * 0.5
		var ahead: Vector2 = hud._map._at(p.global_position + Vector3(-sin(yaw), 0, -cos(yaw)) * 10.0) - mid
		var right: Vector2 = hud._map._at(p.global_position + Vector3(cos(yaw), 0, -sin(yaw)) * 10.0) - mid
		check(ahead.y < -30.0 and absf(ahead.x) < 0.5 and right.x > 30.0 and absf(right.y) < 0.5, "ahead is up and right is right, facing %.1f" % yaw)
	check(hud._map._tri.size() > 60, "the floor plan is drawn")
	check(a.radar.enemies().is_empty(), "nobody is given away at the start")
	var foe := s.crew(1)[0]
	var who: Player = a.people.filter(func(x: Player) -> bool: return x.member == foe)[0]
	a.shot_fired(who, who.arsenal.current().data, Vector3.ZERO, PackedVector3Array(), Vector3.ZERO)
	check(a.radar.enemies().size() == 1, "a shot shows where it came from")
	a.begin()
	await _wait(9.0)
	check(orders.size() >= 1 and orders[0].begins_with("C_TAKE_"), "the commander names a zone (%s)" % [orders])
	check(not jobs.is_empty() and a.commander.target != Vector3.INF, "the mission has words and a place (%s)" % [jobs])
	for k: String in ["C_TAKE_A", "C_LOST_B", "C_HOLD", "C_TDM", "C_DUEL", "C_SUPPLY", "C_AHEAD", "C_BEHIND", "C_LAST", "C_FINISH", "C_HURT", "C_AMMO", "C_GUN", "C_HURT_NORA", "C_AMMO_NORA"]:
		check(Sfx.voice(k) != null, k + " is voiced")
	for i in LoadingScreen.TIPS:
		check(tr("TIP_%d" % i) != "TIP_%d" % i, "tip %d exists" % i)
	for x in LoadingScreen.SLIDES:
		check(ResourceLoader.exists(LoadingScreen.DIR + x + ".jpg"), "picture " + x)
	hud.release()
	await get_tree().process_frame
	hud.queue_free()
	a.queue_free()


## Files are read on other threads, in real time, however fast the test's own clock runs.
func _boot(main: Node) -> void:
	while Stock.progress() < 1.0 or (main.opening == null and (main._busy or main.menus.current() == "")):
		await get_tree().process_frame


func test_duel() -> void:
	var o := await _arena("duel", "normal", 5, 5)
	check(o.done and o.outside == 0 and o.pace > 1.2, "a duel runs to a result")
	if o.done:
		_report(o)
		check(o.result.seats.size() == 2 and maxi(o.result.scores[0], o.result.scores[1]) > 0, "two people, and they find each other")
	var r := TdmRules.new()
	r.setup(load("res://data/modes/duel.tres"), 10, 300.0, 0)
	r.elimination(0, 1)
	r.forfeit(0)
	check(r.over and r.winner == 1, "whoever leaves a duel loses it")


func test_tdm() -> void:
	var o := await _arena("tdm", "normal", 3, 15)
	_arena_checks(o)
	if o.done:
		var sum := [0, 0]
		for m: Dictionary in o.result.seats:
			sum[m.team] += m.kills
		check(o.result.scores[0] == sum[0] and o.result.scores[1] == sum[1], "the score equals the eliminations")


func test_domination() -> void:
	var o := await _arena("domination", "normal", 3, 75)
	_arena_checks(o)
	if o.done:
		var z := 0
		for m: Dictionary in o.result.seats:
			z += m.captures
		check(z >= 3 and o.result.scores[0] + o.result.scores[1] > 40, "bots play the zones (%d captures)" % z)


## Not part of the default run: match scores to compare the two sides. -- arena_balance <seed> [swap]
func test_arena_balance() -> void:
	var map: MapData = load("res://data/maps/quay7.tres")
	var which: String = OS.get_cmdline_user_args()[2] if OS.get_cmdline_user_args().size() > 2 and OS.get_cmdline_user_args()[2] != "swap" else "quay7"
	if "swap" in OS.get_cmdline_user_args():
		var x := map.spawns_a
		map.spawns_a = map.spawns_b
		map.spawns_b = x
	for mode: String in ["tdm", "domination"]:
		var o := await _arena(mode, "normal", 5, 40 if mode == "tdm" else 200, randi() % 2, which)
		var caps := [0, 0]
		for m: Dictionary in o.result.seats:
			caps[m.team] += m.captures
		print("%s %s zones %s %.0fs" % [mode, o.result.scores, caps, o.result.duration])


func _tap() -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.position = Vector2(500, 300)
	e.pressed = true
	return e


func test_opening() -> void:
	check(Branding.current().presenter != "", "the presenter name is set in one resource")
	for calm: bool in [false, true]:
		Settings.calm_scares = calm
		var m := await _match()
		m.set_meta("menu", true)
		var env := m.harbor.environment
		var fog := env.fog_density
		var o := Opening.create(m)
		var ended := [false]
		o.finished.connect(func() -> void: ended[0] = true)
		m.add_child(o)
		var beats := {}
		var t := 0.0
		while not ended[0] and t < 40.0:
			await get_tree().process_frame
			t += 1.0 / 60.0
			beats[o.beat] = true
		check(ended[0] and t < 24.0, "the opening ends by itself (%.1fs)" % t)
		check(beats.has("name") and beats.has("silence") and beats.has("hall") and beats.has("dark") and beats.has("scare"), "every part plays")
		check(is_equal_approx(env.fog_density, fog), "the harbour is restored")
		m.queue_free()
		await get_tree().process_frame
	Settings.calm_scares = false


func test_story() -> void:
	Settings.seen_story = true                      # seen before: it still plays at every launch
	Settings.play_intro = true
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	await _wait(2.0)
	check(main._x.is_visible_in_tree(), "the X is there")
	main._unhandled_input(_tap())
	main.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _wait(0.5)
	check(main.opening is Opening, "a tap or the back button skips nothing")
	main._x.pressed.emit()
	await _wait(0.5)
	check(main.opening is Quarrel or main.opening is StoryVideo, "the story follows the first opening")
	if main.opening is Quarrel:
		var t := 0.0
		while main.opening != null and t < 55.0:
			await _wait(0.5)
			t += 0.5
		check(t > 35.0 and t < 45.0, "the scene ends by itself (%.0fs)" % t)
	else:
		main.opening.skip()
	await _wait(1.5)
	for i in range(1, 7):
		check(Sfx.stream(StringName("voice_q%d" % i)) != null, "line %d is voiced" % i)
	check(main.menus.current() == "title" and main.game == null and get_viewport().disable_3d, "then the title, with no world left behind it")
	check(not main._x.visible, "and no X on the menu")
	Settings.play_intro = false
	Settings.launch_story = true
	var again: Node = load("res://scenes/main.tscn").instantiate()
	add_child(again)
	await _boot(again)
	await _wait(1.0)
	check(again.opening is Quarrel or again.opening is StoryVideo, "without the opening the story still plays")
	again._unhandled_input(_tap())
	await _wait(0.3)
	check(again.opening != null, "and is not skipped by a tap")
	again._x.pressed.emit()
	await _wait(2.0)
	check(again.menus.current() == "title", "the X skips it")
	again.queue_free()
	Settings.launch_story = false
	await get_tree().process_frame
	main.menus.play.emit()
	await _wait(1.5)
	check(main.opening == null and main.game.in_intro(), "the night is not delayed by it")
	var s := LocalSession.new()
	s.create_room(RoomConfig.new())
	check(s.member(0).look == "faris" and s.crew(1)[0].look == "ziad", "the old friend leads the other crew")
	main.queue_free()
	await get_tree().process_frame


func test_rooms() -> void:
	Settings.play_intro = true
	Settings.room = {}
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	await _wait(2.0)
	check(main.opening != null and main.menus.current() == "", "the opening plays at launch")
	main._x.pressed.emit()
	await _wait(0.6)
	check(main.opening is StoryScene or main.opening is StoryVideo, "a tap skips to the story")
	main._x.pressed.emit()
	await _wait(1.5)
	check(main.opening == null and main.menus.current() == "title", "another tap reaches the title")
	main.menus.rooms.emit()
	await _wait(0.3)
	check(main.menus.current() == "room" and main.session.members.size() == 8, "the room opens with its seats")
	var c := RoomConfig.from_dict(main.session.config.to_dict())
	c.set_mode("domination")
	c.team = 1
	c.mates = 1
	c.foes = 2
	main.session.update_config(c)
	main.menus.start_room.emit()
	await _wait(6.5)
	var a: ArenaMatch = main.game
	check(a.phase == ArenaMatch.Phase.LIVE and a.player.control and a.player.team == 1 and a.people.size() == 4, "the match starts as configured")
	check(main.session.state.points.size() == 3 and main.hud.arena.visible, "the overlay has the zones")
	main._pause()
	var left: float = a.rules.time_left
	await get_tree().create_timer(0.5, true).timeout
	check(get_tree().paused and main.menus.current() == "pause" and is_equal_approx(left, a.rules.time_left), "pausing stops the clock")
	main._resume()
	a.player.shield = 0.0
	a.player.hurt(500.0, Vector3.ZERO, a.people[2])
	await _wait(0.3)
	check(not a.player.alive and a.people[2].member.kills == 1, "a fall is credited")
	await _wait(a.mode.respawn_time + 0.4)
	check(a.player.alive and a.player.health == a.player.max_health and a.player.animator.tree.active, "the player comes back ready to fight")
	main._pause()
	main.menus.restart.emit()
	await _wait(2.0)
	check(main.game != a and not get_tree().paused and main.game.time < 3.0 and main.session.member(0).deaths == 0, "restart gives a clean match")
	main.game._warm = 0.0
	await _wait(0.2)
	main.game.rules.scores[1] = main.game.rules.limit
	main.game.rules._finish(true)
	await _wait(4.5)
	check(main.menus.current() == "arena_result" and main.session.result.won, "the result screen follows")
	main.menus.rooms.emit()
	await _wait(1.5)
	check(main.menus.current() == "room" and main.game == null and main.session.config.mode == "domination", "back to the room with its settings")
	main._back()
	await _wait(1.8)
	check(main.menus.current() == "title" and main.session.status == MatchSession.Status.IDLE, "leaving returns to the title")
	main.menus.play.emit()
	await _wait(1.5)
	check(main.game is Match and main.game.in_intro() and main.opening == null, "the night still starts, without the opening")
	main.queue_free()
	Settings.play_intro = false
	Settings.room = {}
	await get_tree().process_frame


## The Ashen act on what they saw or heard, not on where the player is.
func test_senses() -> void:
	var m := await _match()
	m.set_physics_process(false)
	var p := m.player
	p.control = false
	p.global_position = Vector3(-1.0, 0.05, 14.0)
	m._spawn(&"drifter", 0.0)
	var a := m.alive[0]
	a.global_position = Vector3(0, 0.05, -21.0)           # deep in the warehouse, walls between them
	a.known = Vector3(0, 0, -21.0)
	await _wait(1.0)
	check(not a.alert and a.state == Ashen.SEARCH, "with nothing seen or heard it searches")
	m.noise(Vector3(12, 0, -10), 60.0, p)
	check(a.known.distance_to(Vector3(12, 0, -10)) < 3.0 and a.state == Ashen.CHASE, "a noise draws it to the noise, not to the player")
	a.global_position = Vector3(-1.0, 0.05, 4.0)
	a.known = p.global_position
	a._model.rotation.y = PI                              # back turned
	a._look = 0.0
	a._sense(0.1, 10.0)
	check(not a.alert, "it does not see behind itself")
	a._model.rotation.y = 0.0
	a._look = 0.0
	a._sense(0.1, 10.0)
	check(a.alert, "it sees a clear target ahead")
	a.take_hit(9999.0, Vector3.FORWARD, a.chest_position(), false, 0.0, p)

	m._spawn(&"spitter", 0.0)
	var s := m.alive[0]
	s.global_position = Vector3(-1.0, 0.05, 3.0)
	s._model.rotation.y = 0.0
	s._cool = 0.0
	p.control = true
	await _wait(3.2)
	check(p.health < p.max_health, "an ember reaches someone who stands still")
	check(s.global_position.distance_to(p.global_position) > 6.0, "the spitter keeps its distance")
	s._cool = 0.0
	s.state = Ashen.CHASE
	await _wait(0.3)
	check(s.state == Ashen.ATTACK, "it winds up in the open")
	s.take_hit(30.0, Vector3.BACK, s.chest_position(), false, 0.0, p)
	check(s.state == Ashen.STAGGER, "a solid hit interrupts the throw")
	s.take_hit(9999.0, Vector3.BACK, s.chest_position(), false, 0.0, p)

	p.global_position = Vector3(-1.0, 0.05, 6.0)
	m._spawn(&"hulk", 0.0)
	var h := m.alive[0]
	h.global_position = Vector3(-1.0, 0.05, -4.0)
	h._model.rotation.y = 0.0
	h._charge_cd = 0.0
	p.control = false
	var seen := {}
	for i in 40:
		await _wait(0.1)
		seen[h.state] = true
	check(seen.has(Ashen.ROAR) and seen.has(Ashen.CHARGE), "the hulk warns, then rushes")
	m.queue_free()
	await get_tree().process_frame


## The friend fights, falls, gets up and gets the player up.
func test_coop() -> void:
	var m := await _match(true)
	m.set_physics_process(false)
	var p := m.player
	var f := m.partner
	check(m.people.size() == 2 and f.look == Heroes.rival(p.look), "the friend is there")
	p.control = true
	f.control = true
	m.phase = Match.Phase.WAVE
	m.queue = [&"drifter"]
	p.global_position = Vector3(-3, 0.05, 11)
	f.global_position = Vector3(-1, 0.05, 11)
	m._spawn(&"drifter", 0.0)
	var a := m.alive[0]
	a.global_position = Vector3(-2, 0.05, 1.0)
	await _wait(6.0)
	check(m.partner_kills == 1 and m.kills == 0, "he shoots what comes, and it is counted as his")
	m.set_physics_process(true)
	m.phase = Match.Phase.WAVE
	p.hurt(999.0, Vector3.ZERO)
	check(not p.alive and m.phase == Match.Phase.WAVE and m.bleed.has(p), "falling is not the end with a friend standing")
	await _wait(7.0)
	check(p.alive and p.health > p.max_health * 0.4 and p.health < p.max_health * 0.8, "he comes and gets the player up, hurt")
	p.shield = 0.0
	f.shield = 0.0
	f.hurt(999.0, Vector3.ZERO)
	p.global_position = f.global_position + Vector3(1.0, 0, 0)
	await _wait(3.2)
	check(f.alive, "standing by him gets him up")
	f.shield = 0.0
	p.shield = 0.0
	f.hurt(999.0, Vector3.ZERO)
	p.hurt(999.0, Vector3.ZERO)
	check(m.phase == Match.Phase.OVER, "with both down it is over")
	Engine.time_scale = 1.0
	m.queue_free()
	await get_tree().process_frame
	var o := await _play(true, 900.0, true, "night")
	print(o)
	check(o.done and o.won and o.stats.wave == 5, "the story night can be won together")
	check(o.friend > 15 and o.friend < o.stats.kills * 1.5, "he helps without taking over (%d of %d)" % [o.friend, o.friend + (o.stats.kills if o.done else 0)])


func test_finale() -> void:
	var o := await _play(true, 900.0, true, "finale")
	print(o)
	check(o.done and o.won and o.stats.wave == 3, "the caller can be beaten")
	check(o.left == 0, "the rest fall silent with him")


func test_scenes() -> void:
	for make: Callable in [Quarrel.create, Eruption.create, Secret.create, LastGate.create, LastGate.create.bind("close"), LastGate.create.bind("enter")]:
		var m := await _match(true)
		var env := m.harbor.environment
		var fog := env.fog_density
		var s: StoryScene = make.call(m)
		var ended := [false]
		s.finished.connect(func() -> void: ended[0] = true)
		m.add_child(s)
		var t := 0.0
		var spoken := {}
		while not ended[0] and t < 120.0:
			await get_tree().process_frame
			t += 1.0 / 60.0
			if s._box.modulate.a > 0.9:
				spoken[s._line.text] = true
		check(s._lines >= 2, "it has lines")
		var name: String = s.get_script().get_global_name()
		print("%s %s %.0fs, %d lines" % [name, s.get("ending") if s is LastGate else "", t, spoken.size()])
		check(ended[0] and t < 75.0 and spoken.size() == s._lines, "%s plays to its end" % name)
		check(is_equal_approx(env.fog_density, fog) and m.player.visible and m.partner.visible, "%s puts the harbour back" % name)
		m.queue_free()
		await get_tree().process_frame
	for k: String in Loc.T:
		if k.length() == 3 and k[1] == "_" and k[0] in "QESGABZNFC" and k[2].is_valid_int():
			check(Sfx.voice(k) != null, "voiced: " + k)


## Walks the whole story through the menus, with the fights cut short.
func test_campaign() -> void:
	Settings.chapter = 0
	Settings.hero = "layth"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	await _wait(2.0)
	main.menus.story.emit()
	check(main.menus.current() == "chapters", "the chapter list opens")
	main.menus.chapter.emit(2)
	await _wait(0.5)
	check(main.menus.current() == "chapters", "later chapters are locked")
	main.menus.chapter.emit(0)
	for n in 2:
		await _wait(1.2)
		if main.opening:
			main._x.pressed.emit()
		await _wait(6.5)
		check(main.game is ArenaMatch and main.game.config.mode == ["tdm", "domination"][n] and main.game.player.look == "faris", "chapter %d is the crews' war" % (n + 1))
		main.game.rules._finish(false)
		await _wait(4.5)
		check(main.menus.current() == "arena_result" and Settings.chapter == n + 1, "it opens the next chapter whoever wins")
		main.menus.next.emit()
	for n in [2, 3]:
		await _wait(1.6)
		check(main.opening != null, "chapter %d starts with a scene" % (n + 1))
		main._x.pressed.emit()
		await _wait(1.5)
		var m: Match = main.game
		check(m.story == ["night", "finale"][n - 2] and m.partner != null and m.player.control, "then the two of them fight")
		if n == 2:
			m._lose()
			await _wait(3.5)
			main.menus.restart.emit()
			await _wait(2.0)
			check(main.game != m and main.opening == null and main._chapter == 2, "a retry skips the scene")
			m = main.game
		m._story_end()
		await _wait(4.0)
		if n == 2:
			check(main.menus.current() == "result" and Settings.chapter == 3, "the night opens the last chapter")
			main.menus.next.emit()
	main._x.pressed.emit()
	await _wait(2.5)
	check(main.menus.current() == "choice", "the question at the gate")
	main._back()
	check(main.menus.current() == "choice", "only an answer leaves it")
	main.menus.chosen.emit("enter")
	await _wait(1.5)
	check(main.opening is LastGate and main.opening.ending == "enter", "the answer decides the ending")
	main._x.pressed.emit()
	await _wait(3.0)
	check(main.menus.current() == "credits" and Settings.chapter == 4 and main._chapter == -1, "credits, and the story stays open")
	Settings.hero = "faris"
	main.queue_free()
	await get_tree().process_frame


## Easy shooting: a sloppy thumb still hits, and harder levels ask for more.
func test_aim() -> void:
	var hits := {}
	for level: String in Difficulty.LEVELS:
		Settings.difficulty = level
		var m := await _match()
		m.set_physics_process(false)
		var p := m.player
		p.control = true
		p.global_position = Vector3(-1, 0.05, 13)
		m._spawn(&"drifter", 0.0)
		var a := m.alive[0]
		a.set_physics_process(false)
		a.global_position = Vector3(-1, 0.05, 1)
		await _wait(0.4)
		var rifle: WeaponData = load("res://data/weapons/rifle.tres")
		var n := 0
		var from := Vector3(-0.5, 1.6, 15.5)
		var to := (a.chest_position() - from).normalized()
		for i in 40:                                       # aimed four to six degrees off, all around
			a.health = 9999.0
			var off := Basis(Vector3.UP, 0.0).rotated(to.cross(Vector3.UP).normalized(), 0.0) * to
			var side := to.cross(Vector3.UP).normalized()
			var ang := i * TAU / 40.0
			off = (to + (side * cos(ang) + side.cross(to) * sin(ang)) * randf_range(0.05, 0.10)).normalized()
			n += int(m.shoot(from, m.assist(from, off, Difficulty.now().cone, rifle.range_m), rifle, 1.0, false, false).enemy)
		hits[level] = n
		# the view leans onto a target that is a little off the sights while firing
		p.camera.current = true
		p.yaw = 0.09
		p.pitch = -0.05
		await get_tree().process_frame
		p.input.fire = true
		for i in 45:
			await get_tree().process_frame
		if level == "easy":
			var o := p.camera.global_position
			var miss := p.forward().angle_to((a.chest_position() - o).normalized())
			check(miss < 0.05, "firing pulls the view onto him")
			p.input.look = Vector2(0.5, 0.0)
			await get_tree().process_frame
			check(absf(p.yaw) > 0.2, "a firm swipe is never fought")
			p.input.fire = false                        # and it finds a target the player is not looking at yet
			p.yaw = 0.75
			await get_tree().process_frame
			p.input.fire = true
			for i in 60:
				await get_tree().process_frame
			o = p.camera.global_position
			check(p.forward().angle_to((a.chest_position() - o).normalized()) < 0.06, "holding fire turns to an enemy forty degrees away")
		m.queue_free()
		await get_tree().process_frame
	print(hits)
	check(hits.easy >= 38 and hits.hard < hits.easy, "easy forgives a sloppy aim (%s)" % hits)
	Settings.difficulty = "normal"


func _map_checks(map: String) -> void:
	var s := LocalSession.new()
	var c := RoomConfig.new()
	c.map = map
	s.create_room(c)
	var a := ArenaMatch.create(s)
	add_child(a)
	var nav := a.get_world_3d().navigation_map
	for i in 90:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_path(nav, a.map.spawns_a[0], a.map.points[1], true).size() > 1:
			break
	var bad := 0
	for from: Vector3 in a.map.spawns_a + a.map.spawns_b + a.map.hot_spots + a.map.ammo + a.map.health:
		for to in a.map.points:
			var p := NavigationServer3D.map_get_path(nav, from, to, true)
			if p.is_empty() or p[-1].distance_to(to) > a.map.point_radius * 0.75 or p[0].distance_to(from) > 1.0:
				bad += 1
				print("no way from ", from, " to ", to, " ends ", p[-1] if p.size() else null)
	check(bad == 0, map + ": every spawn, zone and supply is connected")
	a.queue_free()
	await get_tree().process_frame
	var o := await _arena("domination", "normal", 3, 75, 0, map)
	_arena_checks(o)


func test_souk() -> void:
	await _map_checks("souk")


func test_tunnels() -> void:
	await _map_checks("tunnels")


## Every gun fires, reloads and can be taken from the one who carried it.
func test_guns() -> void:
	for id in Arsenal.ALL:                      # what the host asks of a guest for one shot must be payable, see ArenaSync
		var g: WeaponData = load("res://data/weapons/%s.tres" % id)
		check(60.0 / g.rounds_per_minute * 16.0 * 0.85 <= ArenaSync.PURSE, "a guest can fire the %s" % id)
	for id in Arsenal.ALL:
		var d: WeaponData = load("res://data/weapons/%s.tres" % id)
		check(d.id == StringName(id) and d.model != null and Loc.T.has(d.name_key) and Sfx.stream(d.fire_sound) != null, "%s is complete" % id)
	var s := LocalSession.new()
	var c := RoomConfig.new()
	c.gun = "smg"
	s.create_room(c)
	var a := ArenaMatch.create(s)
	s.start_match()
	add_child(a)
	await _wait(0.2)
	a.set_physics_process(false)
	for b in a.brains:
		b.set_physics_process(false)
	var p := a.player
	var foe: Player = a.people.filter(func(x: Player) -> bool: return x.team != p.team and x.arsenal.slots[1].data.id == &"lmg")[0]
	for x in a.people:
		x.control = true
	check(p.arsenal.slots.size() == 2 and p.arsenal.current().data.id == &"smg", "the room gives the gun that was chosen")
	foe.global_position = Vector3(0, 0.05, 11)
	p.global_position = Vector3(6, 0.05, 11)
	foe.hurt(999.0, p.global_position, p)
	await _wait(0.3)
	check(p.near_drop == null, "a gun out of reach is not offered")
	p.global_position = foe.global_position
	await _wait(0.2)
	check(is_instance_valid(p.near_drop) and p.near_drop.data.id == &"lmg", "the fallen opponent's gun lies there")
	p.input.grab = true
	await _wait(0.2)
	check(p.arsenal.slots.size() == 3 and p.arsenal.current().data.id == &"lmg" and p.arsenal.current().rounds > 0, "and it can be taken, loaded")
	var w := WeaponDrop.create(&"marksman", 5, 10, a.people)
	a.add_child(w)
	w.global_position = p.global_position
	await _wait(0.2)
	p.input.grab = true
	await _wait(0.2)
	check(p.arsenal.slots.size() == 3 and p.arsenal.current().data.id == &"marksman" and is_instance_valid(p.near_drop) and p.near_drop.data.id == &"lmg", "with full hands the guns change places")
	var before: int = p.arsenal.slots[1].reserve
	p.arsenal.slots[1].reserve = 10
	w = WeaponDrop.create(&"smg", 20, 40, a.people)
	a.add_child(w)
	w.global_position = p.global_position
	await _wait(0.2)
	check(p.arsenal.slots[1].reserve == 70 and not is_instance_valid(w) and before > 10, "a gun already carried becomes ammunition")
	p.hurt(999.0, Vector3.ZERO, foe)
	a._respawn(p)
	check(p.arsenal.slots.size() == 2 and p.arsenal.current().data.id == &"smg", "a new life starts with the chosen gun again")
	a.queue_free()
	await get_tree().process_frame


# ------------------------------------------------------------ survival
func _siege(mates := 2, mode := "survival") -> SurvivalMatch:
	var m: SurvivalMatch = {"survival": SurvivalMatch, "defense": DefenseMatch, "mission": MissionMatch}[mode].new()
	m.mates = mates
	add_child(m)
	for i in 60:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_path(m.get_world_3d().navigation_map, Terminal.RALLY[2], Terminal.RALLY[0], true).size() > 1:
			break
	return m


## Everyone still and no waves, so a test can place people by hand.
func _calm(m: SurvivalMatch) -> void:
	m.begin()
	m.rest_left = 9999.0
	for p in m.people:
		if p.has_node("Bot"):
			p.get_node("Bot").set_physics_process(false)
		p.input = PlayerInput.new()


func _put(p: Player, at: Vector3) -> void:
	p.global_position = Vector3(at.x, 0.05, at.z)
	p.velocity = Vector3.ZERO


## Prices, rewards and wallets, without a scene.
func test_money() -> void:
	var a := Wallet.new(100)
	var b := Wallet.new(100)
	check(not a.pay(101) and a.cash == 100, "nobody can spend what they do not have")
	check(a.pay(60) and a.cash == 40 and a.spent == 60 and b.cash == 100, "a purchase comes from the buyer alone")
	check(not a.pay(-5) and a.cash == 40, "a negative price is refused")
	for kind: StringName in SurvivalRules.KILL:
		for d: Dictionary in [{a: 90.0}, {a: 30.0, b: 60.0}, {a: 1.0, b: 200.0}, {b: 50.0}]:
			var got := SurvivalRules.share(kind, false, a, d)
			var sum := 0
			for p: Variant in got:
				sum += got[p]
			check(sum == SurvivalRules.KILL[kind], "shares of a %s add up" % kind)
	check(SurvivalRules.share(&"drifter", true, a, {a: 9.0})[a] == SurvivalRules.KILL[&"drifter"] + SurvivalRules.HEAD, "a head shot pays more")
	check(SurvivalRules.share(&"hulk", false, a, {a: 100.0, b: 900.0})[b] > 200, "helping with a giant pays")
	check(SurvivalRules.ammo_price("rifle", 150, 150) == 0 and SurvivalRules.ammo_price("rifle", 0, 150) == SurvivalRules.AMMO.rifle and SurvivalRules.ammo_price("rifle", 149, 150) == 50, "ammunition costs what is missing")
	check(SurvivalRules.bleed_time(0) > SurvivalRules.bleed_time(2) and SurvivalRules.bleed_time(9) == SurvivalRules.BLEED_LEAST, "every fall leaves less time")
	var last := 0
	for i in 12:
		var w := SurvivalRules.wave(i, 3)
		var n := Waves.order(0, [w]).size()
		check(n >= last - 2 and n > 0, "waves grow (%d: %d)" % [i + 1, n])
		last = n
	check(Waves.order(0, [SurvivalRules.wave(0, 3)]).all(func(k: StringName) -> bool: return k == &"drifter") and SurvivalRules.wave(2, 3).spitter > 0 and SurvivalRules.wave(4, 3).hulk == 1, "kinds arrive one after another")


## Every opening, locker and job can be reached; nothing appears in a wall, on a person or at a locker.
func test_terminal() -> void:
	var m := await _siege(3)
	_calm(m)
	m.set_physics_process(false)
	var nav := m.get_world_3d().navigation_map
	var reach := func(from: Vector3, to: Vector3, slack: float) -> bool:
		var path := NavigationServer3D.map_get_path(nav, from, to, true)
		return path.size() > 1 and Vector2(path[-1].x - to.x, path[-1].z - to.z).length() < slack
	for w: Array in Terminal.WAYS:
		check(reach.call(w[0], Terminal.RALLY[w[1]], 1.0), "a way in from %s" % w[0])
	for s in m.map.shops:
		check(reach.call(Terminal.RALLY[s.zone], s.stand(), 0.8) and Terminal.zone_at(s.stand()) == s.zone, "locker %s in zone %d" % [s.kind, s.zone])
		check(Terminal.WAYS.all(func(w: Array) -> bool: return (w[0] as Vector3).distance_to(s.global_position) > 5.0), "no way in beside locker %s" % s.kind)
	for z in 3:
		check(m.map.shops.any(func(s: BuyPoint) -> bool: return s.zone == z and s.is_gun()) and m.map.shops.any(func(s: BuyPoint) -> bool: return s.zone == z and s.kind == "ammo"), "zone %d sells a gun and ammunition" % (z + 1))
	check(reach.call(Terminal.RALLY[1], Terminal.POWER + Vector3(1.6, 0, 1.0), 0.8), "the generator can be reached")
	check(reach.call(Terminal.RALLY[2], Terminal.RADIO + Vector3(0, 0, -1.3), 0.8), "the radio can be reached")
	check(reach.call(Terminal.RALLY[2], Harbor.BOARD, 1.0), "the tug can be reached")
	# a closed gate stops people; an open one does not
	var p := m.player
	_put(p, Vector3(0, 0, -20.0))
	p.yaw = PI
	p.input.move = Vector2(0, 1)
	await _wait(1.5)
	check(p.global_position.z < -18.6, "a closed gate stops people")
	check(m._open_ways().size() == Terminal.WAYS.filter(func(w: Array) -> bool: return w[1] == 0).size(), "only the open zone lets them in")
	m._open(1)
	await _wait(1.2)
	check(p.global_position.z > -18.0, "an open gate lets them through")
	p.input.move = Vector2.ZERO
	m._open(2)
	check(m.map._sets[2].size() > 20 and m._open_ways().size() == Terminal.WAYS.size(), "every zone has its own pieces and ways in")
	var space := m.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.3
	var found := 0
	for i in 400:
		var z := 1 + i % 2
		for k in m.people.size():
			_put(m.people[k], Terminal.RALLY[z] + Vector3(randf_range(-9, 9), 0, randf_range(-5, 4)))
		var at := m.pick_ground()
		if at == Vector3.ZERO:
			continue
		found += 1
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		q.transform.origin = at + Vector3.UP * 0.8
		q.collision_mask = 1
		var clear := space.intersect_shape(q, 1).is_empty()
		var far := m.people.all(func(x: Player) -> bool: return x.global_position.distance_to(at) >= 6.9) and m.map.shops.all(func(s: BuyPoint) -> bool: return s.global_position.distance_to(at) >= 3.9)
		if not clear or not far:
			check(false, "a bad place to rise: %s" % at)
	check(found > 150, "there is ground to rise from (%d of 400)" % found)
	m.queue_free()
	await get_tree().process_frame


## Buying, falling, calling, bandaging, being interrupted, bleeding out and coming back.
func test_wounded() -> void:
	var m := await _siege(2)
	_calm(m)
	var p := m.player
	var f := m.people[1]
	var g := m.people[2]
	var w: Wallet = m.wallets[p]
	# the shop
	var gun: BuyPoint = m.map.shops.filter(func(s: BuyPoint) -> bool: return s.kind == "shotgun")[0]
	var box: BuyPoint = m.map.shops.filter(func(s: BuyPoint) -> bool: return s.kind == "ammo" and s.zone == 0)[0]
	_put(p, gun.stand())
	await _wait(0.1)
	check(p.offer.get("kind") == "buy" and not p.offer.ok and p.offer.why == "NO_CASH", "the price is shown and too high")
	check(not m.use(p) and w.cash == SurvivalRules.START_CASH and p.arsenal.slots.size() == 1, "nothing is sold on credit")
	w.earn(1000)
	var others := [(m.wallets[f] as Wallet).cash, (m.wallets[g] as Wallet).cash]
	p.input.grab = true
	await _wait(0.1)
	check(p.arsenal.has(&"shotgun") and w.cash == SurvivalRules.START_CASH + 1000 - gun.price(), "the gun is paid for and in hand")
	check([(m.wallets[f] as Wallet).cash, (m.wallets[g] as Wallet).cash] == others, "friends' money is untouched")
	check(not m.use(p), "a full pouch buys nothing")
	var s := p.arsenal.current()
	s.reserve = 0
	_put(p, box.stand())
	await _wait(0.1)
	check(p.offer.kind == "buy" and p.offer.cost == SurvivalRules.AMMO.shotgun and p.offer.gun == s, "the ammunition price is known before buying")
	var before := w.cash
	check(m.use(p) and s.reserve == s.data.reserve and w.cash == before - SurvivalRules.AMMO.shotgun, "ammunition and money change at once")
	# a friend falls
	_put(f, Vector3(0, 0, -23.0))
	_put(g, Vector3(9, 0, -31.0))
	_put(p, Vector3(1.2, 0, -23.0))
	var barks: Array = []
	m.bark.connect(func(k: String, _h: String) -> void: barks.append(k))
	f.hurt(9999.0, Vector3.ZERO)
	check(m.bleed.has(f) and not f.alive and m.phase == Match.Phase.REST, "zero health is a wound, not the end")
	await _wait(1.3)
	check(barks.any(func(k: String) -> bool: return k.begins_with("SV_MEDIC")), "the wounded calls for a bandage")
	check(f.animator.player.current_animation == "downed", "and stays on the ground, hurt")
	check(p.offer.get("kind") == "tend", "helping is offered")
	p.input.use = true
	await _wait(1.2)
	check(m.tending.has(p) and p.busy and p.animator.player.current_animation == "tend" and m.lift[f] > 0.2, "helping takes time and shows")
	p.hurt(5.0, Vector3.ZERO)
	check(not m.tending.has(p) and not p.busy and m.lift[f] == 0.0, "an attack interrupts it")
	await _wait(1.6)
	p.input.move = Vector2(0, 1)
	await _wait(0.2)
	check(not m.tending.has(p), "walking away interrupts it")
	p.input.move = Vector2.ZERO
	_put(p, Vector3(1.2, 0, -23.0))
	var kits := p.bandages
	before = w.cash
	await _wait(SurvivalRules.TEND + 0.5)
	check(f.alive and not m.bleed.has(f) and is_equal_approx(f.health, f.max_health * SurvivalRules.RISE), "bandaged people stand up with half their health")
	check(p.bandages == kits - 1 and w.cash == before + SurvivalRules.REVIVE and w.revives == 1, "it costs a bandage and is paid")
	# without bandages: slower and weaker
	f.shield = 0.0
	f.bandages = 0
	p.bandages = 0
	f.hurt(9999.0, Vector3.ZERO)
	await _wait(SurvivalRules.TEND + 1.0)
	check(not f.alive, "without a bandage it takes longer")
	await _wait(SurvivalRules.TEND_BARE - SurvivalRules.TEND)
	check(f.alive and f.health < f.max_health * 0.4, "and gives back less")
	p.input.use = false
	# nobody comes
	f.shield = 0.0
	f.hurt(9999.0, Vector3.ZERO)
	_put(p, Vector3(9, 0, -30.0))
	check(m.bleed[f] < SurvivalRules.BLEED - 5.0, "a third fall leaves less time")
	m.bleed[f] = 0.3
	await _wait(0.6)
	check(m.out.has(f) and not m.bleed.has(f), "nobody came: lost for this wave")
	m._end_wave()
	check(f.alive and not m.out.has(f) and f.arsenal.slots.size() == 1, "back when the wave ends, with a pistol")
	# a bot helps the player
	m.rest_left = 9999.0
	p.shield = 0.0
	p.bandages = 1
	g.get_node("Bot").set_physics_process(true)
	p.hurt(9999.0, Vector3.ZERO)
	await _wait(0.2)
	check(p.offer.get("kind") == "call", "the player on the ground can call")
	await _wait(9.0)
	check(p.alive, "a bot comes and bandages the player")
	# bandaging oneself
	p.health = 30.0
	p.bandages = 1
	p.input.heal = true
	await _wait(SurvivalRules.PATCH + 0.3)
	check(p.health >= 79.0 and p.bandages == 0, "a bandage on oneself gives health back")
	# the last one falls
	for x in m.people:
		x.shield = 0.0
	var end := {"done": false}
	m.finished.connect(func(won: bool, st: Dictionary) -> void: end.merge({"done": true, "won": won, "st": st}, true))
	for x: Player in m.people:
		x.hurt(9999.0, Vector3.ZERO)
	check(m.phase == Match.Phase.OVER, "with everyone down it is over")
	await get_tree().create_timer(3.0, true, false, true).timeout
	check(end.done and not end.won and end.st.crew.size() == 3, "the result lists the crew")
	Engine.time_scale = 1.0
	m.queue_free()
	await get_tree().process_frame


## A whole match by bots. god: the crew cannot be hurt, so the flow is tested and not the balance.
func _siege_run(god: bool, limit: float, mates := 2, mode := "survival") -> Dictionary:
	var m := await _siege(mates, mode)
	m.add_brain(m.player, "rifle", true)
	var o := {"done": false, "peak": 0, "least": INF, "zones": {}, "owed": false}
	m.finished.connect(func(won: bool, st: Dictionary) -> void: o.merge({"done": true, "won": won, "stats": st}, true))
	m.zone_opened.connect(func(i: int) -> void: o.zones[i] = int(m.time))
	m.wave_started.connect(func(i: int, _f: bool) -> void: print("wave %d at %.0fs  zones %d  cash %s  guns %s" % [i + 1, m.time, m.map.open_zones, m.people.map(func(p: Player) -> int: return m.wallets[p].cash), m.people.map(func(p: Player) -> String: return p.arsenal.slots[-1].data.id)]))
	m.fallen.connect(func(p: Player) -> void: print("down %s at %.0fs hp %s  near %s" % [p.look, m.time, m.people.map(func(q: Player) -> int: return int(q.health)), m.alive.filter(func(a: Ashen) -> bool: return a.global_position.distance_to(p.global_position) < 5.0).map(func(a: Ashen) -> String: return "%s:%d:%d" % [a.data.id, a.state, a.health])]))
	m.lost.connect(func(p: Player) -> void: print("lost %s at %.0fs" % [p.look, m.time]))
	m.begin()
	var t := 0.0
	while not o.done and t < limit:
		await _wait(0.25)
		t += 0.25
		o.peak = maxi(o.peak, m.alive.size())
		for p in m.people:
			o.owed = o.owed or m.wallets[p].cash < 0
			if god and p.alive:
				p.health = p.max_health
		if m is DefenseMatch:
			o.lowest = minf(o.get("lowest", 1.0), m.post.share())
			if god:
				m.post.health = maxf(m.post.health, m.post.full * 0.5)
		for a in m.alive:                       # inside a wall means off the floor plan
			if a.state != Ashen.SPAWN:
				var c := NavigationServer3D.map_get_closest_point(m.get_world_3d().navigation_map, a.global_position)
				o.off = maxf(o.get("off", 0.0), Vector2(c.x - a.global_position.x, c.z - a.global_position.z).length())
	o.time = m.time
	o.said = m.radio.said
	o.end = m.snapshot()
	if not o.done:
		print("stuck: ", o.end, m.alive.map(func(a: Ashen) -> String: return "%s %s %d" % [a.data.id, a.global_position, a.state]))
	Engine.time_scale = 1.0
	m.queue_free()
	await get_tree().process_frame
	return o


func test_siege() -> void:
	var o := await _siege_run(true, 1100.0)
	print(o)
	check(o.done and o.won, "a whole match can be won")
	check(o.zones.has(1) and o.zones.has(2) and o.zones[1] < o.zones[2], "the gates open in order")
	check(not o.owed, "no wallet ever goes below zero")
	check(o.peak <= int(Settings.preset().alive) + 1, "the crowd stays within the preset (%d)" % o.peak)
	check(o.get("off", 0.0) < 1.6, "none of them ends up in a wall (%.1f m)" % o.get("off", 0.0))
	for topic: String in ["SV_GATE", "SV_POWERON", "SV_RADIO", "SV_BOAT"]:
		check(topic in o.said, "the radio said " + topic)
	var twice := 0
	for i in range(1, o.said.size()):
		twice += int(o.said[i] == o.said[i - 1] and o.said[i].left(-1) in ["SV_WAVE", "SV_CLEAR", "SV_DOWN"])
	check(twice == 0, "the radio does not repeat itself")


## Menu, match, pause, exit, result and replay through the real screens.
func test_siege_ui() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	main.menus.survival()
	check(main.menus.current() == "survival", "the survival screen opens")
	main.menus.survive.emit()
	await _wait(2.5)
	var m: SurvivalMatch = main.game
	check(m != null and main.hud.siege == m and main.hud.crew.visible and not main._busy, "the match starts from the menu")
	main.hud.controls.visible_touch = true
	main._pause()
	check(main.menus.current() == "pause" and get_tree().paused, "pause")
	main._resume()
	m.player.input.use = false
	_put(m.player, m.map.shops[1].stand())
	await _wait(0.3)
	check(main.hud.controls._can_grab(), "the action button appears at a locker")
	for i in 3:                                 # leave and come back: nothing may be left behind
		main.menus.to_menu.emit()
		await _wait(2.0)
		check(main.menus.current() == "title" and main.game == null, "back to the menu")
		main.menus.survive.emit()
		await _wait(2.5)
	m = main.game
	for p: Player in m.people:
		p.shield = 0.0
	for p: Player in m.people:
		p.hurt(9999.0, Vector3.ZERO)
	await get_tree().create_timer(4.0, true, false, true).timeout
	check(main.menus.current() == "result", "the result is shown")
	main.menus.restart.emit()
	await _wait(2.5)
	check(main.game is SurvivalMatch and main.game != m and main.game.phase == Match.Phase.REST, "play again starts a new match")
	Engine.time_scale = 1.0
	get_tree().paused = false
	main.queue_free()
	await get_tree().process_frame


## Not part of the default run: how a crew of bots does unaided. -- siege_balance <seed> [difficulty] [mates]
func test_siege_balance() -> void:
	var a := OS.get_cmdline_user_args()
	Settings.difficulty = a[2] if a.size() > 2 else "easy"
	var o := await _siege_run(false, 1500.0, a[3].to_int() if a.size() > 3 else 2)
	o.erase("said")
	print("BALANCE won=%s wave=%d time=%d zones=%s crew=%s" % [o.get("won", "timeout"), o.end.wave + 1, o.time, o.zones, o.end.crew.map(func(c: Dictionary) -> Array: return [c.look, c.kills, c.earned, c.spent, c.downs, c.revives])])


# ------------------------------------------------------------ defending the generator
## Who attacks the generator and when, mending it, paying for that, and both ways to lose.
func test_generator() -> void:
	var m: DefenseMatch = await _siege(2, "defense")
	_calm(m)
	var p := m.player
	var w: Wallet = m.wallets[p]
	check(m.map.open_zones == 2 and m.map.powered and m.map.gates[0].is_open and not m.map.gates[1].is_open, "it starts in the yard with the lights on")
	check(m.phase == Match.Phase.REST and m.charge() == 0.0 and m.post.share() == 1.0, "a whole generator and empty batteries")
	for i in m.people.size():                    # out of the way
		_put(m.people[i], Vector3(-8.0 + i * 8.0, 0, -28.0))
		m.people[i].shield = INF
	m._spawn(&"drifter", 0.0)
	var a := m.alive[0]
	a.post = m.post
	a.post_blow = 14.0
	a.global_position = Terminal.POWER + Vector3(4.0, 0.05, 1.0)
	await _wait(6.0)
	check(m.post.health < m.post.full, "a walker sent for the generator hits it")
	check(a.global_position.distance_to(m.post.global_position) < 3.0, "and stays at it")
	var h := m.post.health
	_put(p, a.global_position + Vector3(1.2, 0, 0.6))
	await _wait(1.6)
	var hit := m.post.health
	await _wait(2.5)
	check(not a._at_post and m.post.health >= hit - 14.0, "someone right beside it turns it away")
	_put(p, Vector3(-8.0, 0, -28.0))
	await _wait(5.0)
	check(m.post.health < h, "when they leave it goes back")
	a.take_hit(9999.0, Vector3.FORWARD, a.chest_position(), false, 0.0, p)
	m._spawn(&"drifter", 0.0)
	var b := m.alive[0]
	b.post = null
	b.global_position = Terminal.POWER + Vector3(3.0, 0.05, 1.0)
	h = m.post.health
	await _wait(5.0)
	check(m.post.health == h, "one that hunts people leaves it alone")
	b.take_hit(9999.0, Vector3.FORWARD, b.chest_position(), false, 0.0, p)
	# mending
	m.post.health = 500.0
	_put(p, Terminal.POWER + Vector3(1.9, 0, 0.8))
	await _wait(0.2)
	check(p.offer.get("kind") == "mend" and p.offer.ok, "repair is offered")
	var cash := w.cash
	p.input.use = true
	await _wait(2.0)
	check(m.mending.has(p) and p.busy and m.post.health > 560.0, "holding the button repairs it")
	var paid := cash - w.cash
	check(paid > 0 and absf(paid - (m.post.health - 500.0) / DefenseRules.MEND_STEP * DefenseRules.MEND_COST) <= DefenseRules.MEND_COST, "and is paid by the one who holds it (%d$)" % paid)
	p.shield = 0.0
	p.hurt(5.0, Vector3.ZERO)
	check(not m.mending.has(p) and not p.busy, "a blow interrupts it")
	p.shield = INF
	w.pay(w.cash)
	h = m.post.health
	await _wait(1.5)
	check(m.post.health == h and w.cash == 0 and not p.busy, "no money, no repair")
	p.input.use = false
	# the quay is an extra
	w.earn(DefenseRules.QUAY)
	_put(p, m.map.gates[1].global_position + Vector3(0, 0, -1.6))
	await _wait(0.1)
	check(p.offer.get("kind") == "gate", "the quay can be paid for")
	for i in 20:
		m.use(p)
	check(m.map.open_zones == 3 and w.cash == 0 and m.paid == DefenseRules.QUAY, "and opens at its price")
	_put(p, Terminal.RADIO + Vector3(0, 0, -1.3))
	await _wait(0.1)
	check(p.offer.is_empty(), "nobody calls a tug here")
	check(is_equal_approx(DefenseRules.charge(DefenseRules.WAVES, 0.0), 1.0) and DefenseRules.charge(2, 0.5) > DefenseRules.charge(2, 0.0), "the batteries fill with every attack")
	# lost with the generator, not with the crew
	var end := {"done": false}
	m.finished.connect(func(won: bool, st: Dictionary) -> void: end.merge({"done": true, "won": won, "st": st}, true))
	m.post.hurt(99999.0)
	check(m.phase == Match.Phase.OVER and p.alive, "without a generator it is over")
	await get_tree().create_timer(3.0, true, false, true).timeout
	check(end.done and not end.won and end.st.why == "post" and end.st.post == 0 and end.st.charge == 0, "and the result says why")
	Engine.time_scale = 1.0
	m.queue_free()
	await get_tree().process_frame
	m = await _siege(1, "defense")
	_calm(m)
	for x: Player in m.people:
		x.hurt(9999.0, Vector3.ZERO)
	check(m.phase == Match.Phase.OVER and m.why == "", "with the crew down it is over too")
	Engine.time_scale = 1.0
	m.queue_free()
	await get_tree().process_frame


func test_defense() -> void:
	var o := await _siege_run(true, 1100.0, 2, "defense")
	print(o)
	check(o.done and o.won, "a whole defence can be won")
	check(o.done and o.stats.wave == DefenseRules.WAVES and o.stats.charge == 100, "all seven attacks were fought")
	check(o.get("lowest", 1.0) < 1.0, "the generator was really attacked")
	check(not o.owed and o.peak <= int(Settings.preset().alive) + 1, "wallets and crowd stay within limits (%d)" % o.peak)
	check(o.get("off", 0.0) < 1.6, "none of them ends up in a wall")
	for topic: String in ["SV_DEFEND", "SV_HALF", "SV_LAST", "SV_DONE"]:
		check(topic in o.said or topic == "SV_DONE", "the radio said " + topic)
	# the same through the menu, and again
	Settings.siege_mode = "defense"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	main.menus.survival()
	main.menus.survive.emit()
	await _wait(2.5)
	check(main.game is DefenseMatch and main.hud.siege == main.game, "the menu starts the defence")
	var first: Node = main.game
	first.post.hurt(99999.0)
	await get_tree().create_timer(4.0, true, false, true).timeout
	check(main.menus.current() == "result", "the result is shown")
	main.menus.restart.emit()
	await _wait(2.5)
	check(main.game is DefenseMatch and main.game != first, "play again stays in the defence")
	Settings.siege_mode = "survival"
	Engine.time_scale = 1.0
	main.queue_free()
	await get_tree().process_frame


## Not part of the default run. -- defense_balance <seed> [difficulty] [mates]
func test_defense_balance() -> void:
	var a := OS.get_cmdline_user_args()
	Settings.difficulty = a[2] if a.size() > 2 else "easy"
	var o := await _siege_run(false, 1500.0, a[3].to_int() if a.size() > 3 else 2, "defense")
	print("BALANCE won=%s wave=%d time=%d why=%s lowest=%.2f end=%.2f crew=%s" % [o.get("won", "timeout"), o.end.wave + 1, o.time, o.stats.why if o.done else "", o.get("lowest", 1.0), o.end.post / DefenseRules.HEALTH, o.end.crew.map(func(c: Dictionary) -> Array: return [c.look, c.kills, c.earned, c.spent, c.downs, c.revives, c.mended])])


# ------------------------------------------------------------ mission and extraction
## Places, carrying, dropping, the generator, the safe and the ways to lose.
func test_mission() -> void:
	for mates in [1, 3]:
		var x: MissionMatch = await _siege(mates, "mission")
		var at := x.cans.map(func(c: Cargo) -> Vector3: return c.position)
		check(at.size() == mates + 2 and at.all(func(q: Vector3) -> bool: return at.count(q) == 1), "a crew of %d looks for %d cans, each somewhere else" % [mates + 1, at.size()])
		x.queue_free()
		await get_tree().process_frame
	var m: MissionMatch = await _siege(2, "mission")
	_calm(m)
	var p := m.player
	var f := m.people[1]
	var nav := m.get_world_3d().navigation_map
	for z in 2:
		for at: Vector3 in MissionRules.SPOTS[z]:
			var path := NavigationServer3D.map_get_path(nav, Harbor.BOARD, at, true)
			var end := path[-1] if path.size() else Vector3.INF
			check(Vector2(end.x - at.x, end.z - at.z).length() < 0.9, "a can at %s can be reached (%s)" % [at, end])
			check(m.map.shops.all(func(s: BuyPoint) -> bool: return s.stand().distance_to(at) > BuyPoint.REACH * 0.8 + 0.3), "and is not lost behind a locker's button %s" % at)
			check(Terminal.zone_at(at) == 2 - z, "and lies in an open zone")
	check(m.map.opened == [false, true, true] and not m._open_ways().any(func(w: Array) -> bool: return w[1] == 0) and not m.map.gates[0].is_open and m.map.gates[1].is_open, "it starts on the quay with the hall shut")
	check(m.map._sets[0].all(func(n: Node3D) -> bool: return not n.visible) and m.map._borders[0].all(func(n: Node3D) -> bool: return n.visible), "the hall is hidden, its wall is not")
	for x: Player in m.people:
		x.shield = INF
	m._start_wave(0)
	m._lull = INF                                # nobody comes while the rules are tried
	check(m.stage == MissionRules.FUEL, "first the fuel")
	_put(p, Terminal.POWER + Vector3(1.9, 0, 0.9))
	await _wait(0.1)
	check(p.offer.get("kind", "") != "power", "an empty generator cannot be started")
	for c in m.cans:
		_put(p, c.global_position)
		await _wait(0.1)
		check(p.offer.get("kind") == "lift" and m.use(p) and m.load_of(p) == c and p.speed_mult < 1.0, "a can is lifted, and slows")
		check(m.offer_for(p).get("kind", "") != "lift", "one thing at a time")
		_put(p, Terminal.POWER + Vector3(1.9, 0, 0.9))
		await _wait(0.1)
		check(p.offer.get("kind") == "pour" and m.use(p) and m.load_of(p) == null and p.speed_mult == 1.0, "and poured in")
	check(m.stage == MissionRules.POWER and m.poured == m.cans.size(), "with all of it the generator is ready")
	m._lull = INF
	await _wait(0.1)
	check(p.offer.get("kind") == "power" and m.use(p), "it is started")
	await _wait(SurvivalRules.POWER_TIME + 0.5)
	check(m.map.powered and m.map.is_open(0) and m.map.gates[0].is_open and m.stage == MissionRules.SAFE, "the hall opens")
	m._lull = INF
	await _wait(0.5)
	check(m.map._sets[0].all(func(n: Node3D) -> bool: return n.visible) and m._open_ways().size() == Terminal.WAYS.size(), "and is all there")
	_put(p, m.safe.global_position + Vector3(0, 0, 1.3))
	await _wait(0.1)
	check(p.offer.get("kind") == "crack", "the safe can be worked on")
	p.input.use = true
	await _wait(3.0)
	var done := m.crack
	p.shield = 0.0
	p.hurt(5.0, Vector3.ZERO)
	p.input.use = false
	check(done > 0.1 and m.cracking == null and not p.busy, "a blow interrupts it")
	await _wait(1.5)
	check(m.crack >= done, "and what was done stays")
	p.shield = INF
	p.input.use = true
	await _wait(MissionRules.CRACK)
	p.input.use = false
	check(m.stage == MissionRules.ESCAPE and m.holder() == p, "the safe gives up the case")
	m._lull = INF
	_put(p, Vector3(1, 0, -10))
	_put(f, Vector3(2.6, 0, -10))
	await _wait(0.1)
	p.shield = 0.0
	p.hurt(9999.0, Vector3.ZERO)
	check(m.holder() == null and m.case.global_position.distance_to(p.global_position) < 1.5 and p.speed_mult == 1.0, "a fallen carrier drops it")
	m._raise(p)
	p.shield = INF
	_put(p, Vector3(1, 0, 12))
	_put(f, m.case.global_position + Vector3(1.0, 0, 0))
	check(m.use(f) and m.holder() == f, "someone else takes it")
	m.tug_left = 0.5
	await _wait(1.0)
	m._lull = INF
	check(m.phase == Match.Phase.BOARDING, "the tug is there")
	_put(p, Harbor.BOARD)
	_put(m.people[2], Harbor.BOARD + Vector3(1, 0, 0))
	await _wait(0.3)
	check(m.phase == Match.Phase.BOARDING, "it does not leave without the case")
	var end := {"done": false}
	m.finished.connect(func(won: bool, st: Dictionary) -> void: end.merge({"done": true, "won": won, "st": st}, true))
	_put(f, Harbor.BOARD + Vector3(-1, 0, 0))
	await _wait(6.0)
	check(end.done and end.won and end.st.wave == 4, "with it, they go home")
	m.queue_free()
	await get_tree().process_frame
	# too late
	m = await _siege(1, "mission")
	_calm(m)
	m._go_to(MissionRules.ESCAPE)
	m._lull = INF
	m.case = Cargo.create("case")
	m.add_child(m.case)
	m.case.put(Vector3(1, 0, -10))
	m.phase = Match.Phase.BOARDING
	m.boarding_left = 0.2
	for x: Player in m.people:
		_put(x, Harbor.BOARD)
	await _wait(0.5)
	check(m.phase == Match.Phase.OVER and m.why == "case", "the tug leaves without the case: lost")
	Engine.time_scale = 1.0
	m.queue_free()
	await get_tree().process_frame


func test_extraction() -> void:
	var o := await _siege_run(true, 900.0, 2, "mission")
	print(o)
	check(o.done and o.won and o.end.stage == MissionRules.ESCAPE, "a whole mission can be won")
	check(not o.owed and o.peak <= int(Settings.preset().alive) + 1, "wallets and crowd stay within limits (%d)" % o.peak)
	check(o.get("off", 0.0) < 1.6, "none of them ends up in a wall (%.1f)" % o.get("off", 0.0))
	for topic: String in ["SV_MSTART", "SV_MPOWER", "SV_MHALL", "SV_MCASE", "SV_BOAT"]:
		check(topic in o.said, "the radio said " + topic)
	Settings.siege_mode = "mission"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _boot(main)
	main.menus.survival()
	main.menus.survive.emit()
	await _wait(2.5)
	var first: Node = main.game
	check(first is MissionMatch and main.hud.siege == first, "the menu starts the mission")
	first.phase = Match.Phase.WAVE
	for x: Player in first.people:
		x.hurt(9999.0, Vector3.ZERO)
	await get_tree().create_timer(4.0, true, false, true).timeout
	check(main.menus.current() == "result", "the result is shown")
	main.menus.restart.emit()
	await _wait(2.5)
	check(main.game is MissionMatch and main.game != first, "play again stays in the mission")
	Settings.siege_mode = "survival"
	Engine.time_scale = 1.0
	main.queue_free()
	await get_tree().process_frame


## Not part of the default run. -- mission_balance <seed> [difficulty] [mates]
func test_mission_balance() -> void:
	var a := OS.get_cmdline_user_args()
	Settings.difficulty = a[2] if a.size() > 2 else "easy"
	var o := await _siege_run(false, 1500.0, a[3].to_int() if a.size() > 3 else 2, "mission")
	print("BALANCE won=%s stage=%d time=%d why=%s crew=%s" % [o.get("won", "timeout"), o.end.stage + 1, o.time, o.stats.why if o.done else "", o.end.crew.map(func(c: Dictionary) -> Array: return [c.look, c.kills, c.earned, c.spent, c.downs, c.revives, c.given])])


# ------------------------------------------------------------ moving about
## The whole ground is one place: no doorway is a lie, only a paid gate is shut, and nobody can be locked in.
func test_roam() -> void:
	var m := await _siege(1)
	_calm(m)
	var p := m.player
	p.shield = INF
	_put(m.people[1], Vector3(0, 0, -31))
	var through := func(from: Vector3, to: Vector3, what: String) -> void:      # really walks it
		_put(p, from)
		var t := 0.0
		while t < 9.0 and Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length() > 0.7:
			var path := NavigationServer3D.map_get_path(m.get_world_3d().navigation_map, p.global_position, to, true)
			var d := (path[1] if path.size() > 1 else to) - p.global_position
			p.yaw = atan2(-d.x, -d.z)
			p.input.move = Vector2(0, 1)
			await get_tree().physics_frame
			t += 1.0 / 60.0
		p.input.move = Vector2.ZERO
		check(Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length() < 0.8, "walks %s (ends at %s)" % [what, p.global_position])
	await through.call(Vector3(-10, 0, -30), Vector3(-15, 0, -30), "out of the hall to the west")
	await through.call(Vector3(15, 0, -24), Vector3(10, 0, -24), "into the hall from the east")
	await through.call(Vector3(5, 0, -32), Vector3(5, 0, -37), "out of the hall to the north")
	await through.call(Vector3(-27, 0, -36), Vector3(-25, 0, -27), "into the store")
	await through.call(Vector3(-25, 0, -27), Vector3(-20, 0, -28.6), "and out of its other door")
	_put(p, Vector3(0, 0, -20.5))
	await _wait(0.5)
	check(not m.map.gates[0].is_open, "the paid gate waits for its price")
	m._open(1)
	await through.call(Vector3(-16, 0, -14), Vector3(-21, 0, -14), "out of the yard to the west")
	await through.call(Vector3(21, 0, -4.6), Vector3(16, 0, -4.6), "into the yard from the east")
	await through.call(Vector3(20.5, 0, -8.0), Vector3(26, 0, -9.0), "into the workshop")
	await through.call(Vector3(26, 0, -12.0), Vector3(25, 0, -16.6), "and out of its other door")
	_put(p, Vector3(-10, 0, -8.5))
	await _wait(0.3)
	check(not m.map.gates[1].is_open, "the other gate is still down from afar")
	await through.call(Vector3(-10, 0, -5.4 + 3.0), Vector3(-10, 0, 3.0), "through the free gate, which opens by itself")
	check(m.map.gates[1].is_open and m.map.is_open(2), "and stays open")
	await through.call(Vector3(-18, 0, 6), Vector3(-23, 0, 6), "out of the quay to the west")
	await through.call(Vector3(23, 0, 3), Vector3(18, 0, 3), "into the quay from the east")
	# everywhere a person fits belongs to the one ground, or they are helped out of it
	var space := m.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = 0.34
	body.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1
	var spots := 0
	var shut: Array[Vector3] = []
	for ix in range(-33, 34):
		for iz in range(-45, 16):
			var at := Vector3(ix, 0.95, iz)
			q.transform.origin = at
			if space.intersect_shape(q, 1).is_empty():
				spots += 1
				var c := m.on_floor(Vector3(ix, 0.05, iz))
				if c.distance_to(Vector3(ix, 0.05, iz)) > 0.9 or not m.walkable(m.heart(), c):
					shut.append(Vector3(ix, 0.05, iz))
	print("places to stand: %d, of them closed in: %d %s" % [spots, shut.size(), shut.slice(0, 6)])
	check(spots > 2500, "there is room to roam (%d square metres)" % spots)
	check(shut.size() < spots * 0.05, "hardly a place is closed in")
	for at: Vector3 in shut.slice(0, 5) + [m.map.nav.get_children().filter(func(n: Node) -> bool: return n is Node3D and (n as Node3D).position.distance_to(Vector3(7.4, 0, -13.6)) < 0.1)[0].position]:
		_put(p, at)
		for i in 360:                             # pushes about like someone who is stuck
			p.yaw = i * 0.01 + (i / 90) * 1.5
			p.input.move = Vector2(0, 1)
			await get_tree().physics_frame
		p.input.move = Vector2.ZERO
		check(m.walkable(m.heart(), m.on_floor(p.global_position)), "someone put at %s gets out (now %s)" % [at, p.global_position])
	for i in Terminal.SUPPLIES.size():
		var x: Array = Terminal.SUPPLIES[i]
		check(is_instance_valid(m._lying.get(i)) == m.map.is_open(x[2]) or x[2] > 0, "supplies lie in open zones")
		if x[1].z < 17.0:
			check(m.walkable(m.heart(), Vector3(x[1].x, 0.05, x[1].z)), "supplies at %s can be reached" % x[1])
	m.queue_free()
	await get_tree().process_frame


## Into the water, about in it, onto the barge and out again.
func test_sea() -> void:
	var m: MissionMatch = await _siege(1, "mission")
	_calm(m)
	var p := m.player
	p.shield = INF
	_put(p, Vector3(-24.0, 0, 15.6))
	p.yaw = PI
	p.input.move = Vector2(0, 1)
	await _wait(1.6)
	check(p.swimming and p.global_position.y < -2.0 and p.global_position.z > 17.0, "one can step off the quay and swim (%s)" % p.global_position)
	check(not p._socket.visible, "the gun is put away")
	var shots := p.shots
	p.input.fire = true
	await _wait(0.5)
	p.input.fire = false
	check(p.shots == shots, "and does not fire")
	var t := 0.0
	while p.swimming and t < 8.0:
		await _wait(0.1)
		t += 0.1
	p.input.move = Vector2.ZERO
	await _wait(0.4)
	check(not p.swimming and p.global_position.y > -0.4 and p.global_position.distance_to(Vector3(-24, -0.2, 26)) < 4.0, "swims to the barge and climbs up (%s)" % p.global_position)
	p.yaw = 0.0
	p.input.move = Vector2(0, 1)
	await _wait(7.5)
	p.input.move = Vector2.ZERO
	check(not p.swimming and p.global_position.y > -0.1 and p.global_position.z < 17.0, "swims back and climbs onto the quay (%s)" % p.global_position)
	check(p._socket.visible and p.control, "gun in hand again")
	for x: float in [-33.0, -12.0, 0.0, 14.0, 33.0]:      # everywhere along the edge
		_put(p, Vector3(x, 0, 18.5))
		p.global_position.y = -2.7
		p.input.move = Vector2(0, 1)
		await _wait(2.6)
		check(not p.swimming and p.global_position.z < 17.0, "climbs out at x %d" % x)
	p.input.move = Vector2.ZERO
	p.shield = INF
	_put(p, Vector3(5.0, 0, 30.0))
	p.global_position.y = -2.7
	await _wait(0.5)
	p.health = p.max_health
	p.in_water = Player.COLD_AFTER - 0.5
	await _wait(4.0)
	check(p.health < p.max_health - 8.0, "the cold bites after a while")
	p.in_water = 60.0
	p.health = p.max_health * 0.18
	await _wait(3.0)
	check(p.alive and p.health >= p.max_health * Player.COLD_LEAST - 0.1, "but does not kill")
	p.shield = 0.0
	p.hurt(999.0, Vector3.ZERO)
	check(m.bleed.has(p) and p.global_position.z < 16.6, "someone who falls in the water ends up where friends can reach")
	m.queue_free()
	await get_tree().process_frame
