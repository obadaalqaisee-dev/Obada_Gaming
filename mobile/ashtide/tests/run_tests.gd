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
	Settings.play_intro = false
	Settings.seen_story = true
	Settings.difficulty = "normal"
	var only := OS.get_cmdline_user_args()
	seed(only[1].to_int() if only.size() > 1 else 4)
	for t: String in ["units", "rules", "session", "combat", "aim", "senses", "tdm", "duel", "map", "domination", "souk", "tunnels", "guns", "opening", "story", "rooms", "coop", "finale", "scenes", "campaign", "win", "lose", "ui", "balance", "arena_balance"]:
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
	main._unhandled_input(_tap())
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
	Settings.play_intro = false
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
	main._unhandled_input(_tap())
	await _wait(0.6)
	check(main.opening is StoryScene or main.opening is StoryVideo, "a tap skips to the story")
	main._unhandled_input(_tap())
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
			main._unhandled_input(_tap())
		await _wait(6.5)
		check(main.game is ArenaMatch and main.game.config.mode == ["tdm", "domination"][n] and main.game.player.look == "faris", "chapter %d is the crews' war" % (n + 1))
		main.game.rules._finish(false)
		await _wait(4.5)
		check(main.menus.current() == "arena_result" and Settings.chapter == n + 1, "it opens the next chapter whoever wins")
		main.menus.next.emit()
	for n in [2, 3]:
		await _wait(1.6)
		check(main.opening != null, "chapter %d starts with a scene" % (n + 1))
		main._unhandled_input(_tap())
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
	main._unhandled_input(_tap())
	await _wait(2.5)
	check(main.menus.current() == "choice", "the question at the gate")
	main._back()
	check(main.menus.current() == "choice", "only an answer leaves it")
	main.menus.chosen.emit("enter")
	await _wait(1.5)
	check(main.opening is LastGate and main.opening.ending == "enter", "the answer decides the ending")
	main._unhandled_input(_tap())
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
