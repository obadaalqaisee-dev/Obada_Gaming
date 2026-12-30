extends Node
## How long the player waits, drawn for real: launch to first scene, to a match, back to the menu; and the longest
## single frame while waiting and while first looking around a map. For comparing versions on one machine.
## xvfb-run godot res://tests/launch.tscn -- <map>

var worst := 0.0
var _last := 0


func _process(_d: float) -> void:
	var now := Time.get_ticks_usec()
	worst = maxf(worst, (now - _last) / 1000.0)
	_last = now


func _mark(what: String, from: int) -> void:
	print("%-22s %6d ms   longest frame %5d ms" % [what, Time.get_ticks_msec() - from, worst])
	worst = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	Settings.persist = false
	Settings.quality = "medium"
	Settings.adaptive = false
	Settings.apply()
	_last = Time.get_ticks_usec()
	var t := 0
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	while main.opening == null:
		await get_tree().process_frame
	_mark("launch to opening", t)
	t = Time.get_ticks_msec()
	while main._busy:
		if main.opening:
			main.opening.finished.emit()
		await get_tree().process_frame
	_mark("opening to title", t)
	for i in 2:
		var c := RoomConfig.new()
		c.map = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "souk"
		Settings.room = c.to_dict()
		t = Time.get_ticks_msec()
		main._quick()
		while main._busy or not main.game is ArenaMatch:
			await get_tree().process_frame
		_mark("title to match %d" % i, t)
		t = Time.get_ticks_msec()
		for n in 40:
			main.game.player.yaw += TAU / 40.0
			await get_tree().process_frame
		_mark("first look around %d" % i, t)
		t = Time.get_ticks_msec()
		main._title()
		while main._busy:
			await get_tree().process_frame
		_mark("match to title %d" % i, t)
	print("texture memory %d MB" % (Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0))
	get_tree().quit()
