extends Node
## Finds stalls: godot --headless --fixed-fps 60 res://tests/perf.tscn
## Prints how long building each scene takes, then the slowest frames of a crowded night on this machine's CPU.
## Numbers are for comparing two versions of the game, not a phone's frame rate.

func _build(make: Callable, what: String) -> GameWorld:
	var t := Time.get_ticks_usec()
	var w: GameWorld = make.call()
	add_child(w)
	print("build %-14s %5d ms" % [what, (Time.get_ticks_usec() - t) / 1000])
	return w


func _drop(w: Node) -> void:
	w.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _ready() -> void:
	Settings.persist = false
	Settings.quality = "medium"
	Settings.apply()
	var night := func() -> GameWorld:
		var m := Match.new()
		m.coop = true
		m.story = "night"
		return m
	var room := func() -> GameWorld:
		var s := LocalSession.new()
		s.create_room(RoomConfig.new())
		s.start_match()
		return ArenaMatch.create(s)
	for i in 2:
		await _drop(_build(night, "night %d" % i))
		await _drop(_build(room, "room %d" % i))
	seed(3)
	var m: Match = _build(night, "played")
	for i in 5:
		await get_tree().physics_frame
	var bot := Autopilot.new()
	bot.match_ref = m
	bot.god = true
	m.add_child(bot)
	m.perk_offer.connect(func(ids: Array[String]) -> void: m.choose_perk(ids[0]))
	m.skip_intro = true
	m.wave = 2
	m.begin()
	m.rest_left = 0.2
	var all: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 60 * 40:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		all.append((now - last) / 1000.0)
		last = now
	var sum := 0.0
	for x in all:
		sum += x
	all.sort()
	print("frame ms: mean %.2f  p95 %.2f  p99 %.2f  worst %.1f %.1f %.1f  over 16ms: %d" % [sum / all.size(), all[int(all.size() * 0.95)], all[int(all.size() * 0.99)], all[-1], all[-2], all[-3], all.filter(func(x: float) -> bool: return x > 16.0).size()])
	get_tree().quit()
