extends Node
## Application flow: loading, opening, title over a live scene, night or room match, pause, result, replay.

var game: GameWorld
var session: MatchSession                           ## LocalSession on one phone, LanSession with friends
var opening: Node                 ## Opening or Quarrel while one plays
var _warmed := {}                 ## enemies, and each map, prepared once behind the black screen
var _x: Button                    ## the only way past a scene
var _wait: LoadingScreen          ## pictures, bar and tips while files are read or a map is built
var _just_seen := false                             ## the launch already played the first scene
var _chapter := -1                                  ## story chapter being played, -1 outside the story
var _in_room := false                               ## what restart and result refer to
var _siege := false                                 ## the last fight was survival
var hud: Hud
var menus: Menus
var _fade: ColorRect
var _busy := false
var _held := false                ## browser: the fight had the pointer a frame ago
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
	_wait = LoadingScreen.new()
	_fade.add_child(_wait)
	_make_x()
	hud.pause_requested.connect(_pause)
	_use(LocalSession.new())
	menus.open_shared.connect(_open_shared)
	menus.join_shared.connect(_join_shared)
	menus.friends_closed.connect(func() -> void:
		Net.search(false)
		Settings.save_file())
	menus.play.connect(func() -> void: _start(false))
	menus.survive.connect(_survive)
	menus.story.connect(menus.chapters)
	menus.chapter.connect(func(n: int) -> void: _play_chapter(n, false))
	menus.next.connect(_next_chapter)
	menus.chosen.connect(_ending)
	menus.rooms.connect(_open_room)
	menus.quick.connect(_quick)
	menus.start_room.connect(func() -> void:
		if not _busy:
			Settings.save_file()
			session.start_match())
	menus.leave_room.connect(func() -> void:
		session.leave_room()
		Settings.save_file()
		_title())
	menus.watch_opening.connect(func() -> void: _opening(Opening.create))
	menus.watch_story.connect(func() -> void: _opening(_story()))
	menus.resume.connect(_resume)
	menus.restart.connect(func() -> void:
		if _busy:
			return
		if _chapter >= 0:
			_play_chapter(_chapter, true)
		elif _in_room:
			if session.can_start():
				session.start_match()
			else:                              # the rival left: wait for him in the room
				_open_room()
		elif _siege:
			_survive()
		else:
			_start(true))
	menus.to_menu.connect(_title)
	menus.perk_chosen.connect(func(id: String) -> void:
		menus.close()
		get_tree().paused = false
		(game as Match).choose_perk(id))
	await get_tree().process_frame
	await get_tree().process_frame
	Stock.start()
	while Stock.progress() < 1.0:
		_wait.value = Stock.progress()
		await get_tree().process_frame
	_wait.value = 1.0
	if "--autoplay" in _args:
		await _start(true)
	elif "--survival" in _args or "--defense" in _args or "--mission" in _args:      # developer shortcuts
		Settings.siege_mode = "defense" if "--defense" in _args else ("mission" if "--mission" in _args else "survival")
		await _survive()
	elif "--room" in _args:                    # developer shortcut: --room [--mode=domination]
		_quick()
	elif Settings.play_intro and "--no-intro" not in _args:
		await _opening(Opening.create, true)
	elif Settings.launch_story and "--no-intro" not in _args:      # the opening can be switched off, the story cannot
		await _opening(_story())
		_just_seen = true
	else:
		await _title()


## Menus sit on a still picture: no world is built, kept or drawn behind them.
func _no_game() -> void:
	_wait.visible = false
	if game:
		hud.release()
		game.queue_free()
		game = null
		await get_tree().process_frame
	get_viewport().disable_3d = true
	Sfx.score({&"music_menu": 1.0})


## seen_from_all_sides: false for scenes with their own cameras, which need less preparing.
func _new_game(next: GameWorld, seen_from_all_sides := true) -> void:
	get_viewport().disable_3d = false
	Settings.prepare(true)
	_wait.value = -1.0                          # the bar keeps moving: how long this takes is not known
	if game:
		hud.release()
		game.queue_free()
		game = null
		await get_tree().process_frame
	game = next
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	move_child(game, 0)
	if game is Match:
		_wire_night(game)
	hud.bind(game)
	var place: String = game.harbor.get_script().resource_path + str(game.harbor.arena)
	if not _warmed.has(place):
		await game.unveil()
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _warmed.has("people"):
		_warmed["people"] = true
		await game.warm_up(get_viewport().get_camera_3d().global_transform)
	if not _warmed.has(place):
		_warmed[place] = false
		Stock.keep(game)
	if seen_from_all_sides and not _warmed[place]:
		_warmed[place] = true
		await game.look_around()
	Settings.prepare(false)
	_wait.visible = false


func _wire_night(night: Match) -> void:
	night.perk_offer.connect(func(ids: Array[String]) -> void:
		if "--autoplay" in _args:
			night.choose_perk(ids[0])
			return
		hud.controls.reset()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().paused = true
		menus.perk(ids))
	night.finished.connect(_result)


func _fade_to(a: float, time: float) -> void:
	var t := create_tween()
	t.tween_property(_fade, "modulate:a", a, time)
	await t.finished


## Shown at launch, or from settings. Never between matches.
func _opening(scene: Callable, with_story := false) -> void:
	if _busy:
		return
	_busy = true
	get_tree().paused = false
	await _fade_to(1.0, 0.25)
	menus.close()
	hud.visible = false
	var stage := Match.new()
	await _new_game(stage, false)
	stage.set_meta("menu", true)
	stage.player.control = false
	await _play_scene(scene.call(stage), stage)
	if with_story:                              # the story follows the opening at every launch; a tap skips each
		await _play_scene(_story().call(stage), stage)
		_just_seen = true
	await _no_game()
	menus.title()
	await _fade_to(0.0, 1.0)
	_busy = false


## Scenes play to the end unless this is pressed: a tap elsewhere, a key or the back button does nothing.
func _make_x() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60                             # above the scenes' own black bars and text
	add_child(layer)
	_x = Button.new()
	_x.visible = false
	_x.focus_mode = Control.FOCUS_NONE
	_x.layout_direction = Control.LAYOUT_DIRECTION_LTR      # the same corner in both languages
	_x.add_theme_stylebox_override("normal", UIKit.box(Color(0.02, 0.03, 0.045, 0.62), 32, Color(1, 1, 1, 0.45), 2))
	_x.add_theme_stylebox_override("hover", UIKit.box(Color(0.10, 0.11, 0.13, 0.85), 32, UIKit.EMBER, 2))
	_x.add_theme_stylebox_override("pressed", UIKit.box(UIKit.EMBER, 32, UIKit.EMBER, 2))
	layer.add_child(_x)
	_x.draw.connect(func() -> void:
		var c := _x.size * 0.5
		for d: Vector2 in [Vector2(11, 11), Vector2(11, -11)]:
			_x.draw_line(c - d, c + d, UIKit.PALE, 4.5, true))
	_x.visibility_changed.connect(func() -> void:
		var s := UIKit.safe_insets(_x)
		_x.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_x.offset_left = -88.0 - s.z
		_x.offset_right = -24.0 - s.z
		_x.offset_top = 22.0 + s.y
		_x.offset_bottom = 86.0 + s.y)
	_x.pressed.connect(func() -> void:
		if opening:
			opening.skip())


## The owner's film when there is one, the acted scene until then.
func _story() -> Callable:
	return StoryVideo.create if StoryVideo.present() else Quarrel.create


func _play_scene(scene: Node, stage: GameWorld) -> void:
	opening = scene
	stage.player.control = false
	stage.add_child(scene)
	_fade.modulate.a = 0.0                     # scenes bring their own black
	_x.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await scene.finished
	_x.visible = false
	_fade.modulate.a = 1.0
	scene.queue_free()
	opening = null


func _title() -> void:
	if _busy:
		return
	_busy = true
	_in_room = false
	_chapter = -1
	if session.is_online():
		_use(LocalSession.new())
	elif session.status != MatchSession.Status.IDLE:
		session.leave_room()
	get_tree().paused = false
	await _fade_to(1.0, 0.25)
	menus.close()
	hud.visible = false
	await _no_game()
	menus.title()
	await _fade_to(0.0, 0.8)
	_busy = false


func _start(quick: bool) -> void:
	if _busy:
		return
	_busy = true
	_in_room = false
	_siege = false
	_chapter = -1
	get_tree().paused = false
	_wait.visible = true
	await _fade_to(1.0, 0.3)
	menus.close()
	var night := Match.new()
	night.coop = Settings.coop
	await _new_game(night)
	night.skip_intro = quick
	hud.visible = true
	for a in _args:
		if a.begins_with("--wave="):          # developer shortcut: --wave=4
			night.wave = a.get_slice("=", 1).to_int() - 2
			game.player.arsenal.give("shotgun")
	game.begin()
	if "--autoplay" in _args:
		var a := Autopilot.new()
		a.match_ref = night
		a.god = "--god" in _args
		hud.controls.set_meta("bot", true)
		game.add_child(a)
	await _fade_to(0.0, 0.6)
	_busy = false


func _siege_of(mode: String) -> SurvivalMatch:
	return {"survival": SurvivalMatch, "defense": DefenseMatch, "mission": MissionMatch}[mode].new()


## The crew against the waves.
func _survive() -> void:
	if _busy:
		return
	_busy = true
	_in_room = false
	_siege = true
	_chapter = -1
	get_tree().paused = false
	_wait.visible = true
	await _fade_to(1.0, 0.3)
	menus.close()
	Difficulty.room = ""
	var s := _siege_of(Settings.siege_mode)
	s.mates = Settings.mates
	await _new_game(s)
	hud.visible = true
	s.begin()
	if "--bot" in _args:                        # a bot plays the local seat, for captures and soak runs
		hud.controls.set_meta("bot", true)
		s.add_brain(s.player, "rifle", true)
	await _fade_to(0.0, 0.6)
	_busy = false


# ------------------------------------------------------------ story
## A chapter is a scene, then its fight. A retry goes straight to the fight.
func _play_chapter(n: int, retry: bool) -> void:
	if _busy or n > Settings.chapter:
		return
	if session.is_online():
		_use(LocalSession.new())
	var hero := Campaign.lead(Settings.hero)
	var scene := Callable() if retry or (n == 0 and _just_seen) else (_story() if n == 0 else Campaign.scene(n))
	_just_seen = false
	if Campaign.is_room(n):
		if scene.is_valid():
			_busy = true
			get_tree().paused = false
			await _fade_to(1.0, 0.3)
			menus.close()
			hud.visible = false
			var stage := Match.new()
			await _new_game(stage)
			await _play_scene(scene.call(stage), stage)
			_busy = false
		_chapter = n
		session.create_room(Campaign.room(n, hero))
		session.start_match()
		return
	_busy = true
	_chapter = n
	_in_room = false
	get_tree().paused = false
	await _fade_to(1.0, 0.3)
	menus.close()
	hud.visible = false
	var night := Match.new()
	night.coop = true
	night.story = Campaign.CHAPTERS[n].fight
	var picked: String = Settings.hero
	Settings.hero = hero
	await _new_game(night)
	Settings.hero = picked
	if scene.is_valid():
		await _play_scene(scene.call(night), night)
	night.skip_intro = true
	hud.visible = true
	night.begin()
	if Campaign.CHAPTERS[n].say != "":
		night.say.emit(Campaign.CHAPTERS[n].say, 6.0)
	if "--autoplay" in _args:
		var a := Autopilot.new()
		a.match_ref = night
		a.god = "--god" in _args
		hud.controls.set_meta("bot", true)
		night.add_child(a)
	await _fade_to(0.0, 0.6)
	_busy = false


func _unlock(n: int) -> void:
	Settings.chapter = maxi(Settings.chapter, n)
	Settings.save_file()


func _next_chapter() -> void:
	if _chapter >= 0 and _chapter + 1 < Campaign.CHAPTERS.size():
		_play_chapter(_chapter + 1, false)


## The caller has fallen: the question at the gate, on the ground where it happened.
func _last_gate() -> void:
	_busy = true
	await _fade_to(1.0, 0.6)
	menus.close()
	hud.visible = false
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	await _play_scene(LastGate.create(game), game)
	menus.choice()
	await _fade_to(0.0, 0.6)
	_busy = false


func _ending(how: String) -> void:
	if _busy:
		return
	_busy = true
	await _fade_to(1.0, 0.6)
	menus.close()
	await _play_scene(LastGate.create(game, how), game)
	_unlock(Campaign.CHAPTERS.size())
	_busy = false
	await _title()
	menus.credits()


# ------------------------------------------------------------ friends
## Puts a session behind the menus and the arena. Whatever ran before is closed first.
func _use(s: MatchSession) -> void:
	if session:
		for c: Array in [[session.started, _start_arena], [session.ended, _arena_result], [session.closed, _on_closed], [session.room_changed, _on_room_changed]]:
			if (c[0] as Signal).is_connected(c[1]):
				(c[0] as Signal).disconnect(c[1])
		session.retire()
	session = s
	menus.session = s
	Difficulty.shared = s.is_online()
	s.started.connect(_start_arena)
	s.ended.connect(_arena_result)
	s.closed.connect(_on_closed)
	s.room_changed.connect(_on_room_changed)


func _shared() -> LanSession:
	var s := LanSession.new()
	if Settings.nick == "":
		Settings.nick = "%s %d" % [tr(Heroes.name_key(Settings.hero)), randi_range(10, 99)]
	s.nick = Net.clean_name(Settings.nick)
	s.hero = Heroes.valid(Settings.hero)
	s.gun = Settings.primary
	Settings.save_file()
	return s


func _open_shared() -> void:
	if _busy:
		return
	_use(_shared())
	var c := RoomConfig.from_dict(Settings.room)
	c.hero = Heroes.valid(Settings.hero)
	c.gun = Settings.primary
	if session.create_room(c) == OK:
		menus.room()
	else:
		_use(LocalSession.new())
		menus.notice("NET_PORT", menus.friends)


func _join_shared(where: String) -> void:
	if _busy:
		return
	Net.search(false)
	_use(_shared())
	if session.join_room(where) == OK:
		menus.joining()
	else:
		_use(LocalSession.new())
		menus.notice("NET_CODE", menus.friends)


## The room changed on another phone. The lobby is redrawn, and guests follow the host back to it after a match.
func _on_room_changed() -> void:
	if not session.is_online() or _busy or session.status != MatchSession.Status.ROOM:
		return
	if _in_room and not session.is_authority():
		_to_lobby()
	elif menus.current() in ["room", "joining"]:
		menus.room()


func _on_closed(reason: String) -> void:
	if reason == "left" or not session.is_online():
		return
	while _busy:
		await get_tree().process_frame
	var was := _in_room
	_use(LocalSession.new())
	if was:
		await _title()
	menus.notice(reason, menus.title)


# ------------------------------------------------------------ rooms
func _open_room() -> void:
	if _busy:
		return
	_chapter = -1
	if session.is_online():                    # the host takes everyone back to the lobby
		if _in_room:
			session.update_config(session.config)
			_to_lobby()
		return
	var was_match := _in_room
	var c := session.config if was_match else RoomConfig.from_dict(Settings.room)
	c.hero = Heroes.valid(Settings.hero)
	c.gun = Settings.primary
	session.create_room(c)
	if was_match:                               # coming back from a finished match: bring the menu backdrop back
		_busy = true
		_in_room = false
		await _fade_to(1.0, 0.25)
		menus.close()
		hud.visible = false
		await _no_game()
		menus.room()
		await _fade_to(0.0, 0.5)
		_busy = false
	else:
		menus.room()


func _to_lobby() -> void:
	_busy = true
	_in_room = false
	await _fade_to(1.0, 0.25)
	menus.close()
	hud.visible = false
	await _no_game()
	menus.room()
	await _fade_to(0.0, 0.5)
	_busy = false
	if session.is_online() and session.status == MatchSession.Status.LIVE and not session.is_authority():
		_start_arena()                          # the host was quicker than this phone


## Straight into a match with the last room settings.
func _quick() -> void:
	if _busy:
		return
	if session.is_online():
		_use(LocalSession.new())
	_chapter = -1
	var c := RoomConfig.from_dict(Settings.room)
	for a in _args:
		if a.begins_with("--mode="):
			c.set_mode(a.get_slice("=", 1))
	c.hero = Heroes.valid(Settings.hero)
	c.gun = Settings.primary
	session.create_room(c)
	session.start_match()


func _start_arena() -> void:
	if session.is_online():
		if not session.is_authority() and _busy:   # still walking back to the lobby: _to_lobby starts it
			return
		if session.member(session.me) == null:
			return
	_busy = true
	_in_room = true
	get_tree().paused = false
	_wait.visible = true
	await _fade_to(1.0, 0.3)
	menus.close()
	var a: GameWorld
	Difficulty.room = session.config.skill if session.config.siege() else ""
	if session.config.siege():
		a = _siege_of(session.config.mode)
		(a as SurvivalMatch).session = session
	else:
		a = ArenaMatch.create(session)
	await _new_game(a)
	hud.visible = true
	a.begin()
	if _chapter >= 0:
		a.say.emit(Campaign.CHAPTERS[_chapter].say, 6.0)
	if "--bot" in _args:                        # lets a bot play the local seat, for captures and soak runs
		hud.controls.set_meta("bot", true)
		if a is SurvivalMatch:
			(a as SurvivalMatch).add_brain(a.player, "rifle", session.is_authority())
		else:
			(a as ArenaMatch).add_brain(a.player)
	await _fade_to(0.0, 0.6)
	_busy = false


func _arena_result(r: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.controls.reset()
	hud.visible = false
	if _chapter >= 0:                          # the crews' war has no winner; the story goes on either way
		_unlock(_chapter + 1)
	if r.has("siege"):                         # the same table on every phone, seen from its own seat
		var st: Dictionary = (r.stats as Dictionary).duplicate(true)
		for c: Dictionary in st.crew:
			c.me = c.id == session.me
		var won: bool = session.me in r.home
		st.crew_left = not won and not (r.home as Array).is_empty()
		Settings.wins += int(won)
		Settings.save_file()
		menus.survival_result(won, st)
		return
	menus.arena_result(r, _chapter >= 0)


func _pause() -> void:
	if get_tree().paused or _busy or game == null or not hud.visible or menus.current() != "" or game.in_intro():
		return
	if _in_room and game is ArenaMatch and (game as ArenaMatch).phase == ArenaMatch.Phase.OVER or game is Match and (game as Match).phase == Match.Phase.OVER:
		return
	if _in_room and not session.can_pause():    # a shared match goes on behind the menu
		hud.controls.reset()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		menus.pause()
		return
	if not _in_room and (not game.player.control or (game as Match).phase == Match.Phase.OVER):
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
	if _chapter >= 0 and won:
		if (game as Match).story == "finale":
			_last_gate()
			return
		_unlock(_chapter + 1)
	if stats.has("survival"):
		menus.survival_result(won, stats)
		return
	menus.result(won, stats, _chapter >= 0)


## On a PC the fight holds the pointer from its first frame and every menu gives it back.
func _process(_delta: float) -> void:
	if not Settings.desktop() or hud == null or hud.controls.visible_touch or hud.controls.get_meta("bot", false):
		return
	var fight := game != null and hud.visible and menus.current() == "" and opening == null and not get_tree().paused
	if Settings.web():                           # a browser gives the pointer only on a click, and Esc takes it back
		var held := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if fight and _held and not held:
			_pause()
		elif not fight and held:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			held = false
		_held = held
		return
	if fight and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and get_window().has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif not fight and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and Settings.desktop() and not Settings.web() and (e.keycode == KEY_F11 or (e.keycode == KEY_ENTER and e.alt_pressed)):
		Settings.toggle_fullscreen()
		if menus.current() == "settings":
			menus.settings(menus._back)
		return
	var press := (e is InputEventScreenTouch or e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton) and e.is_pressed()
	if opening:
		if press:                                # see _make_x
			get_viewport().set_input_as_handled()
		return
	if game and game.in_intro() and hud.visible and press:
		game.skip()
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
		"credits": menus.settings(menus.title)
		"chapters", "night", "survival": menus.title()
		"friends":
			menus.friends_closed.emit()
			menus.title()
		"joining": menus.leave_room.emit()
		"keypad": menus.friends()
		"room": menus.leave_room.emit()
		"": _pause()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PREDELETE:
			Ashen.clear_stock()
		NOTIFICATION_WM_GO_BACK_REQUEST: 
			if opening:
				pass
			elif menus and menus.current() == "title":
				if not Settings.web():
					get_tree().quit()
			elif menus:
				_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if not OS.has_feature("web") and hud and hud.visible and not hud.controls.get_meta("bot", false):
				_pause()
