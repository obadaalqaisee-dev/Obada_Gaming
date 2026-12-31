extends Node
## Stress and soak for survival: godot --headless --fixed-fps 60 res://tests/siege_perf.tscn [-- <waves> [guard]]
## guard: the defence of the generator instead of survival. errand: four whole missions one after another.
## Part one: a full crowd while a gate opens, someone buys and someone is bandaged. Part two: many waves in a row,
## counting objects and memory after each. Times are this machine's processor without drawing: they find stalls and
## leaks, and say nothing about a phone's frame rate.

var m: SurvivalMatch
var ms: Array[float] = []
var _last := 0


func _frames(n: int, each := Callable()) -> void:
	for i in n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - _last) / 1000.0)
		_last = now
		if each.is_valid():
			each.call(i)


func _report(what: String) -> void:
	var a := ms.duplicate()
	ms.clear()
	var sum := 0.0
	for x in a:
		sum += x
	a.sort()
	print("%-34s mean %.2f  p95 %.2f  p99 %.2f  worst %.1f %.1f %.1f ms" % [what, sum / a.size(), a[int(a.size() * 0.95)], a[int(a.size() * 0.99)], a[-1], a[-2], a[-3]])


func _ready() -> void:
	Settings.persist = false
	Settings.quality = "high"
	Settings.apply()
	Sfx.silent = true
	seed(3)
	if "errand" in OS.get_cmdline_user_args():
		await _errands()
		return
	var t := Time.get_ticks_usec()
	m = DefenseMatch.new() if "guard" in OS.get_cmdline_user_args() else SurvivalMatch.new()
	m.mates = 3
	add_child(m)
	print("build %d ms" % ((Time.get_ticks_usec() - t) / 1000))
	for i in 30:
		await get_tree().physics_frame
	m.add_brain(m.player, "rifle", true)
	m.begin()
	_last = Time.get_ticks_usec()
	await _frames(60 * 8)
	_report("quiet, between waves")
	var god := func(_i: int) -> void:
		for p in m.people:
			if p.alive and not m.bleed.has(p):
				p.health = p.max_health
		if m is DefenseMatch:
			(m as DefenseMatch).post.health = 900.0
	m._start_wave(9)
	await _frames(60 * 14, god)
	_report("crowd of %d" % m.alive.size())
	var at_once := func(i: int) -> void:
		god.call(i)
		if i == 30:
			m.people[2].shield = 0.0
			m.people[2]._dodge = 0.0
			m.people[2].hurt(9999.0, Vector3.ZERO)
		if i == 60:
			m.wallets[m.people[1]].earn(5000)
			m.people[1].global_position = m.map.shops[1].stand()
			m.paid = SurvivalRules.GATE
			m._open(1)
		if i > 60 and i < 90 and i % 10 == 0:
			m.use(m.people[1])
		if i == 100:
			m.player.global_position = m.people[2].global_position + Vector3(0.9, 0, 0)
		if i == 240 and m.map.open_zones < 3:
			m.map.power_on()
			m._open(2)
	await _frames(60 * 12, at_once)
	_report("gates, purchase, wound and crowd")
	# the soak: one wave after another, nothing may keep growing
	var waves := 12
	if not OS.get_cmdline_user_args().is_empty():
		waves = OS.get_cmdline_user_args()[0].to_int()
	var first := 0
	var last := 0
	m.power_begun = true
	for w in waves:
		for p: Player in m.bleed.keys():
			m._raise(p)
		var n := 0
		if m.phase == Match.Phase.REST:
			m.rest_left = 0.1
		m._start_wave((2 if m is DefenseMatch else 6) + w % (4 if m is DefenseMatch else 6))
		while m.phase == Match.Phase.WAVE and n < 150:
			await _frames(60, god)
			n += 1
			m.calling = false
		m.phase = Match.Phase.REST
		m.rest_left = 9999.0
		await _frames(60 * 5)
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		print("  wave %2d  %3d s  nodes %d  objects %d  orphans %d  memory %.1f MB" % [w + 1, n, nodes, Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
		if w == 2:
			first = nodes
		last = nodes
	_report("%d waves" % waves)
	var ok := waves < 4 or last < first * 1.05
	print("RESULT ", "no growth" if ok else "NODES GROW from %d to %d" % [first, last])
	get_tree().quit(0 if ok else 1)


func _errands() -> void:
	var nodes: Array[int] = []
	for i in 4:
		var x := MissionMatch.new()
		x.mates = 3
		add_child(x)
		for k in 30:
			await get_tree().physics_frame
		x.add_brain(x.player, "rifle", true)
		var over := [false]
		x.finished.connect(func(_w: bool, _s: Dictionary) -> void: over[0] = true)
		x.begin()
		_last = Time.get_ticks_usec()
		var n := 0
		while not over[0] and n < 60 * 500:
			await _frames(30)
			n += 30
			for p in x.people:
				if p.alive:
					p.health = p.max_health
		_report("mission %d, %d s, stage %d" % [i + 1, x.time, x.stage + 1])
		x.queue_free()
		for k in 10:
			await get_tree().process_frame
		nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		print("  after it: nodes %d  objects %d  memory %.1f MB" % [nodes[-1], Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	var ok := nodes[-1] <= nodes[0] + 5
	print("RESULT ", "no growth" if ok else "NODES GROW")
	get_tree().quit(0 if ok else 1)
