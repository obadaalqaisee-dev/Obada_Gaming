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
	var only := OS.get_cmdline_user_args()
	seed(only[1].to_int() if only.size() > 1 else 4)
	for t: String in ["units", "combat", "win", "lose", "ui", "balance"]:
		if (only.is_empty() and t != "balance") or (not only.is_empty() and only[0] == t):
			print("--- ", t)
			await call("test_" + t)
	print("RESULT passed=%d failed=%d" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func _match() -> Match:
	var m := Match.new()
	add_child(m)
	for i in 60:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(m.get_world_3d().navigation_map) > 1:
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
		check(Waves.order(i).size() == int(w.get("drifter", 0)) + int(w.get("sprinter", 0)) + int(w.get("hulk", 0)), "wave %d size" % i)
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


func _play(god: bool, limit: float) -> Dictionary:
	var m := await _match()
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
	if not out.done:
		for a in m.alive:
			print("stuck ", a.data.id, " at ", a.global_position, " state ", a.state)
	m.queue_free()
	await get_tree().process_frame
	return out


## Not part of the default run: how far an unassisted bot gets. -- balance <seed>
func test_balance() -> void:
	var o := await _play(false, 900.0)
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
	await _desktop_input(main, c)
	main._pause()
	check(get_tree().paused and main.menus.current() == "pause", "pause works")
	main.menus.restart.emit()
	await _wait(1.5)
	check(not get_tree().paused and main.game.kills == 0 and main.game.player.alive, "restart gives a fresh match")
	main.queue_free()
	await get_tree().process_frame


## Keyboard, mouse and gamepad as the operating system would deliver them.
func _desktop_input(main: Node, c: TouchControls) -> void:
	var p: Player = main.game.player
	var key := func(k: Key, down: bool) -> void:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
	c.visible_touch = false
	p.health = p.max_health
	await _wait(1.4)
	key.call(KEY_D, true)
	await _wait(0.3)
	check(p.input.move.x > 0.9 and not p.input.sprint, "WASD walks without Shift")
	key.call(KEY_SHIFT, true)
	await _wait(0.1)
	check(p.input.sprint, "Shift sprints")
	p._combat = 1.0
	await _wait(0.05)
	check(p._combat <= 0.0, "Shift runs straight after a fight")
	key.call(KEY_SHIFT, false)
	key.call(KEY_D, false)
	var y0 := p.input.look.x
	c.set_process(false)
	p.set_process(false)
	for d: float in [10.0, 100.0]:
		p.input.look = Vector2.ZERO
		c._look_by(Vector2(d, 0) * TouchControls.MOUSE)
		check(is_equal_approx(p.input.look.x, d * TouchControls.MOUSE * Settings.sensitivity), "mouse aim is linear")
	p.input.look = Vector2(y0, 0)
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
	main.menus.close()
