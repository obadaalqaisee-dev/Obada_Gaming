extends Node
## Two whole games, menus included, meeting over this machine's network. Run by tests/net_test.sh.

var main: Node
var role := ""


func check(ok: bool, what: String) -> void:
	print("%s ui %s: %s" % ["ok   " if ok else "FAIL ", role, what])


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Waits for something to become true, up to a limit.
func _until(f: Callable, limit := 20.0) -> bool:
	var t := 0.0
	while t < limit:
		if f.call():
			return true
		await _wait(0.1)
		t += 0.1
	return false


func _ready() -> void:
	Settings.persist = false
	Settings.play_intro = false
	Settings.launch_story = false
	Engine.max_fps = 60
	role = OS.get_cmdline_user_args()[0]
	if OS.get_environment("WRATH_DIAL") != "" and role == "guest":
		Net.dial = OS.get_environment("WRATH_DIAL").to_int()
	Settings.nick = "[b]Obada" if role == "host" else "صاحبي"
	Settings.hero = "faris"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _until(func() -> bool: return main.menus.current() == "title" and not main._busy)
	main.menus.friends()
	if role == "host":
		await _host()
	else:
		await _guest()
	print("UI DONE")
	get_tree().quit(0)


func _host() -> void:
	main.menus.open_shared.emit()
	check(main.menus.current() == "room" and main.session.is_online(), "opens a shared room")
	check(main.session.member(0).name_key == "bObada", "names are cleaned")
	check(await _until(func() -> bool: return main.session.humans() == 2), "a friend arrives")
	check(main.session.members.any(func(m: RoomMember) -> bool: return m.name_key == "صاحبي" and not m.bot), "and has a seat under his own name")
	check(await _until(func() -> bool: return main.session.members.any(func(m: RoomMember) -> bool: return m.peer > 1 and m.look == "ziad" and m.gun == "marksman" and m.team == 1)), "his own choices arrive")
	main.menus.start_room.emit()
	check(await _until(func() -> bool: return main.game is ArenaMatch and main.game.phase == ArenaMatch.Phase.LIVE), "the match starts for both")
	await _wait(2.5)
	main._pause()
	check(main.menus.current() == "pause" and not get_tree().paused, "the menu opens without stopping the match")
	main._resume()
	await _wait(1.0)
	main.game.rules.scores[0] = main.game.rules.limit
	main.game.rules._finish(true)
	check(await _until(func() -> bool: return main.menus.current() == "arena_result"), "the result comes")
	await _wait(1.5)
	main.menus.rooms.emit()
	check(await _until(func() -> bool: return main.menus.current() == "room" and main.session.humans() == 2 and not main._busy), "back to the lobby, friend included")
	await _wait(2.5)
	var c := RoomConfig.from_dict(main.session.config.to_dict())      # now together against the Ashen
	c.set_mode("mission")
	c.mates = 2
	c.skill = "normal"
	check(main.session.update_config(c) == OK and main.session.members.size() == 3 and main.session.members.all(func(m: RoomMember) -> bool: return m.team == 0), "a crew of three in one team")
	main.menus.room()
	await _wait(0.5)
	main.menus.start_room.emit()
	check(await _until(func() -> bool: return main.game is MissionMatch and main.game.began and not main.game.waiting and not main._busy, 30.0), "and into the mission")
	check(main.hud.siege == main.game and main.hud.crew.visible and Difficulty.level() == "normal", "with its own screen and the room's difficulty")
	await _wait(1.0)
	main._pause()
	check(main.menus.current() == "pause" and not get_tree().paused, "the menu does not stop it")
	main._resume()
	check(await _until(func() -> bool: return main.game.people.any(func(p: Player) -> bool: return p.member.look == "ziad" and p.has_node("Bot")), 25.0), "a bot takes the seat of the friend whose link broke")
	check(await _until(func() -> bool: return main.session.humans() == 2 and main.game.people.all(func(p: Player) -> bool: return p.member.look != "ziad" or p.puppet), 25.0), "and gives it back")
	await _wait(4.0)
	for p: Player in main.game.people:
		p.shield = 0.0
	for p: Player in main.game.people:
		p.hurt(9999.0, Vector3.ZERO)
	check(await _until(func() -> bool: return main.menus.current() == "result", 12.0), "the crew falls and the result is shown")
	await _wait(2.0)
	main.menus.to_menu.emit()
	check(await _until(func() -> bool: return main.menus.current() == "title" and not main.session.is_online()), "the host can leave")
	await _wait(1.0)


func _guest() -> void:
	check(await _until(func() -> bool: return not Net.rooms.is_empty()), "the room shows up in the list")
	if Net.rooms.is_empty():
		return
	main.menus._list_rooms()
	main.menus.join_shared.emit(Net.rooms[0].ip)
	check(await _until(func() -> bool: return main.menus.current() == "room"), "joins it")
	check(not main.session.is_authority() and main.session.update_config(RoomConfig.new()) != OK and main.session.start_match() != OK, "cannot change or start the host's room")
	main.session.set_profile("ziad", "marksman", 1)
	check(await _until(func() -> bool: return main.game is ArenaMatch and main.game.phase == ArenaMatch.Phase.LIVE, 30.0), "is taken into the match")
	var p: Player = main.game.player
	check(p.look == "ziad" and p.arsenal.current().data.id == &"marksman" and p.team == 1 and p.control, "as he chose")
	var from := p.global_position
	main.hud.controls.set_meta("bot", true)
	p.input.move = Vector2(0, 1)
	await _wait(1.2)
	p.input.move = Vector2.ZERO
	check(p.global_position.distance_to(from) > 1.5, "his own steps do not wait for the network")
	check(await _until(func() -> bool: return main.menus.current() == "arena_result", 25.0), "sees the result")
	check(main.session.result.won == false, "from his own side")
	check(await _until(func() -> bool: return main.menus.current() == "room"), "follows the host back to the lobby")
	check(await _until(func() -> bool: return main.game is MissionMatch and main.game.began and not main.game.waiting and main.hud.siege == main.game, 40.0), "and into the mission")
	if main.game is MissionMatch:
		var m: MissionMatch = main.game
		check(m.player.look == "ziad" and m.player.control and m.people.size() == 3 and not m.referee, "in his own seat, with the host deciding")
		var o := m.player.global_position
		m.player.input.move = Vector2(0, 1)
		await _wait(1.0)
		m.player.input.move = Vector2.ZERO
		check(m.player.global_position.distance_to(o) > 1.0, "and walks at once")
	Net._hang_up()                                # the Wi-Fi is gone
	Net.lost.emit("NET_HOST_LEFT")
	check(await _until(func() -> bool: return main.menus.current() == "notice" and not main._busy), "is told that the link broke")
	await _wait(1.0)
	main.menus.join_shared.emit(Net.last_host)
	check(await _until(func() -> bool: return main.game is MissionMatch and main.game.began and not main.game.waiting and main.game.player.look == "ziad", 25.0), "and goes back into the same match")
	check(await _until(func() -> bool: return main.menus.current() == "result", 25.0), "sees how it ended")
	check(await _until(func() -> bool: return main.menus.current() == "notice"), "is told when the host goes")
	check(main.game == null and not main.session.is_online(), "and lands safely at the menu")
