extends Node
## Application flow: loading, title over a live scene, match, pause, result, replay.

var game: Match
var hud: Hud
var menus: Menus
var _fade: ColorRect
var _busy := false
var _args: PackedStringArray


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_args = OS.get_cmdline_user_args()
	var ui := CanvasLayer.new()
	add_child(ui)
	hud = Hud.new()
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.visible = false
	ui.add_child(hud)
	menus = Menus.new()
	ui.add_child(menus)
	_fade = ColorRect.new()
	_fade.color = Color(0.008, 0.012, 0.02)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_fade)
	var l := UIKit.label("LOADING", 26, UIKit.DIM)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fade.add_child(l)
	hud.pause_requested.connect(_pause)
	menus.play.connect(func() -> void: _start(false))
	menus.resume.connect(_resume)
	menus.restart.connect(func() -> void: _start(true))
	menus.to_menu.connect(_title)
	menus.perk_chosen.connect(func(id: String) -> void:
		menus.close()
		get_tree().paused = false
		game.choose_perk(id))
	await get_tree().process_frame
	await get_tree().process_frame
	if "--autoplay" in _args:
		await _start(true)
	else:
		await _title()


func _new_game() -> void:
	if game:
		game.queue_free()
		game = null
		await get_tree().process_frame
	game = Match.new()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	move_child(game, 0)
	game.perk_offer.connect(func(ids: Array[String]) -> void:
		if "--autoplay" in _args:
			game.choose_perk(ids[0])
			return
		hud.controls.reset()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().paused = true
		menus.perk(ids))
	game.finished.connect(_result)
	hud.bind(game)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _fade_to(a: float, time: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "modulate:a", a, time)
	await t.finished


func _title() -> void:
	if _busy:
		return
	_busy = true
	get_tree().paused = false
	await _fade_to(1.0, 0.25)
	menus.close()
	hud.visible = false
	await _new_game()
	game.set_meta("menu", true)
	game.menu_mode()
	menus.title()
	await _fade_to(0.0, 0.8)
	_busy = false


func _start(quick: bool) -> void:
	if _busy:
		return
	_busy = true
	get_tree().paused = false
	await _fade_to(1.0, 0.3)
	menus.close()
	await _new_game()
	game.skip_intro = quick
	hud.visible = true
	for a in _args:
		if a.begins_with("--wave="):          # developer shortcut: --wave=4
			game.wave = a.get_slice("=", 1).to_int() - 2
			game.player.arsenal.give("shotgun")
	game.begin()
	if "--autoplay" in _args:
		var a := Autopilot.new()
		a.match_ref = game
		a.god = "--god" in _args
		hud.controls.set_meta("bot", true)
		game.add_child(a)
	await _fade_to(0.0, 0.6)
	_busy = false


func _pause() -> void:
	if get_tree().paused or _busy or game == null or not game.player.control:
		return
	hud.controls.reset()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menus.pause()


func _resume() -> void:
	menus.close()
	hud.controls.reset()
	get_tree().paused = false


func _result(won: bool, stats: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.visible = false
	menus.result(won, stats)


func _unhandled_input(e: InputEvent) -> void:
	if game and game.in_intro() and hud.visible and (e is InputEventScreenTouch or e is InputEventKey or e is InputEventMouseButton) and e.is_pressed():
		game.skip()
	if e is InputEventKey and e.pressed and not e.echo and Settings.desktop() and (e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):
		Settings.toggle_fullscreen()
		if menus.current() == "settings":
			menus.settings(menus._back)
		return
	if e is InputEventJoypadButton:
		if not e.pressed:
			return
		if e.button_index == JOY_BUTTON_START and menus.current() in ["", "pause"]:
			_back()
		elif e.button_index == JOY_BUTTON_B and menus.current() != "":      # in play, B dodges
			_back()
	elif e.is_action_pressed(&"ui_cancel"):
		_back()


func _back() -> void:
	match menus.current():
		"pause": _resume()
		"settings": 
			Settings.save_file()
			menus._back.call()
		"": _pause()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST: 
			if menus and menus.current() == "title":
				get_tree().quit()
			elif menus:
				_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not OS.has_feature("web") and hud and hud.visible and "--autoplay" not in _args:
				_pause()
