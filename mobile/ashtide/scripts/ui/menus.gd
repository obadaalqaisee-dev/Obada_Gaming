class_name Menus
extends Control
## Title, settings, pause, perk choice and results. One screen is shown at a time.

signal play
signal survive                   ## start a survival match with Settings.mates
signal story                     ## open the chapter list
signal chapter(n: int)
signal chosen(how: String)       ## "close" or "enter"
signal next
signal open_shared                ## open a room for friends
signal join_shared(where: String)
signal friends_closed
signal rooms
signal quick
signal watch_opening
signal watch_story
signal start_room
signal leave_room
signal resume
signal restart
signal to_menu
signal perk_chosen(id: String)
signal language_changed

var session: MatchSession       ## set by main; the room and arena screens read it
var _screen: Control
var _back: Callable
var _name := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UIKit.theme()


func close() -> void:
	_name = ""
	if _screen:
		_screen.queue_free()
		_screen = null


func current() -> String:
	return _name


func _open(n: String, dim: float) -> Control:
	close()
	_name = n
	layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.rtl() else Control.LAYOUT_DIRECTION_LTR
	_screen = Control.new()
	_screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_screen.mouse_filter = MOUSE_FILTER_STOP
	add_child(_screen)
	if dim > 0.0 and get_viewport().disable_3d:       # nothing runs behind: the soft cover instead
		_screen.add_child(backdrop(0.62, true))
	elif dim > 0.0:
		var r := ColorRect.new()
		r.color = Color(0.01, 0.015, 0.025, dim)
		r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		r.mouse_filter = MOUSE_FILTER_IGNORE
		_screen.add_child(r)
	_screen.modulate.a = 0.0
	create_tween().tween_property(_screen, "modulate:a", 1.0, 0.25)
	return _screen


## The cover, filling the screen, darkened by dim. soft is the blurred one, for behind text.
func backdrop(dim: float, soft := false) -> Control:
	var c := Control.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	var t := TextureRect.new()
	t.texture = load("res://assets/textures/%s" % ("cover_soft.jpg" if soft else "splash.png"))
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	t.mouse_filter = MOUSE_FILTER_IGNORE
	c.add_child(t)
	var d := ColorRect.new()
	d.color = Color(0.01, 0.015, 0.025, dim)
	d.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	d.mouse_filter = MOUSE_FILTER_IGNORE
	c.add_child(d)
	return c


func _center(s: Control) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cc.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.add_child(v)
	return v


func _focus(b: Button) -> void:
	if not DisplayServer.is_touchscreen_available():
		b.grab_focus.call_deferred()


# ------------------------------------------------------------ title
func title() -> void:
	var s := _open("title", 0.0)
	var art := TextureRect.new()                 # cover art against the edge away from the text
	art.texture = load("res://assets/textures/cover.jpg")
	art.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = MOUSE_FILTER_IGNORE
	var h := maxf(size.y, 720.0)
	var w := h * art.texture.get_width() / art.texture.get_height()
	art.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var back := ColorRect.new()
	back.color = Color(0.01, 0.015, 0.025)
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	back.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(back)
	s.add_child(art)
	art.set_anchors_preset(PRESET_TOP_LEFT)
	# a laptop screen is shorter than a phone's: slide the picture out from under the text so both faces show
	var tight := clampf((2.05 - size.x / h) / 0.27, 0.0, 1.0)
	var slide := size.x * 0.135 * tight
	art.position = Vector2(-slide if Loc.rtl() else size.x - w + slide, 0)
	art.size = Vector2(w, h)
	var g := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.01, 0.015, 0.025, 1.0))
	gr.set_color(1, Color(0.01, 0.015, 0.025, 0.0))
	gt.gradient = gr
	var edge := minf(0.78, (w - slide) / size.x) if Loc.rtl() else maxf(0.22, (size.x - w + slide) / size.x)
	gt.fill_from = Vector2(edge, 0)              # solid until past the edge of the art
	gt.fill_to = Vector2(lerpf(0.50, 0.58 if Loc.rtl() else 0.42, tight), 0)
	g.texture = gt
	g.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	g.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(g)
	var mc := MarginContainer.new()
	mc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var ins := UIKit.safe_insets(self)
	var side := int(maxf(ins.x, ins.z)) + 90
	for k: String in ["left", "right"]:
		mc.add_theme_constant_override("margin_" + k, side)
	mc.add_theme_constant_override("margin_top", 40)
	mc.add_theme_constant_override("margin_bottom", 34)
	mc.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(mc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	mc.add_child(v)
	var start := HORIZONTAL_ALIGNMENT_LEFT
	var t := UIKit.label("TITLE", 92, UIKit.PALE, 900, start)
	t.add_theme_font_override("font", UIKit.figures(900))
	v.add_child(t)
	v.add_child(UIKit.label("SUBTITLE", 24, UIKit.EMBER, 700, start))
	var sp := Control.new()
	sp.custom_minimum_size.y = 12
	v.add_child(sp)
	var b := UIKit.button("SURVIVAL", true, 30)
	b.custom_minimum_size = Vector2(360, 72)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(survival)
	v.add_child(b)
	var fr := UIKit.button("FRIENDS", false, 26)
	fr.custom_minimum_size = Vector2(360, 62)
	fr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fr.add_theme_stylebox_override("normal", UIKit.box(Color(0.20, 0.09, 0.03, 0.88), 8, UIKit.EMBER, 2))
	fr.pressed.connect(friends)
	fr.visible = not Settings.web()              # a browser cannot reach other devices on the Wi-Fi
	v.add_child(fr)
	var rooms_row := HBoxContainer.new()
	rooms_row.add_theme_constant_override("separation", 12)
	v.add_child(rooms_row)
	for a: Array in [["STORY", story.emit], ["NIGHT", night], ["ROOMS", rooms.emit]]:
		var rb := UIKit.button(a[0], false, 22)
		rb.custom_minimum_size = Vector2(112, 58)
		rb.pressed.connect(a[1])
		rooms_row.add_child(rb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var st := UIKit.button("SETTINGS", false, 19)
	st.custom_minimum_size = Vector2(174, 48)
	st.pressed.connect(func() -> void: settings(title))
	row.add_child(st)
	var lg := UIKit.button("English" if Loc.rtl() else "العربية", false, 19)
	lg.custom_minimum_size = Vector2(174, 48)
	lg.pressed.connect(func() -> void:
		Settings.language = "en" if Loc.rtl() else "ar"
		Settings.apply()
		Settings.save_file()
		language_changed.emit()
		title())
	row.add_child(lg)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 8)
	who.add_child(UIKit.label("R_HERO", 19, UIKit.DIM, 600))
	var group := ButtonGroup.new()
	for id: String in Heroes.ALL:
		var hb := Button.new()
		hb.toggle_mode = true
		hb.button_group = group
		hb.text = Heroes.ALL[id]
		hb.custom_minimum_size = Vector2(84, 46)
		hb.add_theme_font_size_override("font_size", 18)
		hb.set_pressed_no_signal(Settings.hero == id)
		hb.pressed.connect(func() -> void:
			Sfx.play(&"click", -8.0)
			Settings.hero = id
			Settings.save_file())
		who.add_child(hb)
	v.add_child(who)
	var sp2 := Control.new()
	sp2.custom_minimum_size.y = 4
	v.add_child(sp2)
	if Settings.best_score > 0:
		v.add_child(UIKit.label("%s   %s" % [tr("BEST"), Hud._group(Settings.best_score)], 20, UIKit.PALE, 600, start))
	if Settings.desktop() and not Settings.web():
		var q := UIKit.button("QUIT", false, 19)
		q.custom_minimum_size = Vector2(110, 48)
		q.pressed.connect(func() -> void: get_tree().quit())
		row.add_child(q)
	if Settings.desktop():
		_keys(v, start)
	else:
		v.add_child(UIKit.label("HOWTO", 16, UIKit.DIM, 500, start))
	_focus(b)


## What the keyboard and mouse do.
func _keys(v: Control, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	for i in 3:
		v.add_child(UIKit.label("HOWTO_PC%d" % (i + 1), 16, UIKit.DIM, 500, align))


## Two or more large cards with a name and a line under it.
func _cards(v: Control, items: Array, act: Callable, wide := 330) -> void:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	for i in items.size():
		var it: Array = items[i]                    # [id, title, text, enabled, small line]
		var b := Button.new()
		b.custom_minimum_size = Vector2(wide, 220)
		b.disabled = not it[3]
		b.pressed.connect(func() -> void:
			Sfx.play(&"click", -6.0)
			act.call(it[0]))
		var box := VBoxContainer.new()
		box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		box.offset_left = 16
		box.offset_right = -16
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", 10)
		box.mouse_filter = MOUSE_FILTER_IGNORE
		if it[4] != "":
			box.add_child(UIKit.label(it[4], 16, UIKit.DIM, 600))
		box.add_child(UIKit.label(it[1], 27, UIKit.EMBER if it[3] else UIKit.DIM, 800))
		var d := UIKit.label(it[2], 18, UIKit.PALE if it[3] else UIKit.DIM, 500)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(d)
		b.add_child(box)
		h.add_child(b)
		if i == 0:
			_focus(b)


func _back_button(v: Control, to: Callable) -> void:
	var b := UIKit.button("BACK")
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(to)
	v.add_child(b)


# ------------------------------------------------------------ story and night
func chapters() -> void:
	var v := _center(_open("chapters", 0.84))
	v.add_child(UIKit.label("STORY", 40, UIKit.PALE, 900))
	var items: Array = []
	for i in Campaign.CHAPTERS.size():
		var c := Campaign.CHAPTERS[i]
		var free := i <= Settings.chapter
		items.append([i, c.name, c.brief if free else "LOCKED", free, "%s %d" % [tr("CHAPTER"), i + 1]])
	_cards(v, items, func(n: int) -> void: chapter.emit(n), 270)
	v.add_child(gun_row())
	_back_button(v, title)


func night() -> void:
	var v := _center(_open("night", 0.80))
	v.add_child(UIKit.label("NIGHT", 40, UIKit.PALE, 900))
	_cards(v, [[true, "WITH_FRIEND", "WITH_FRIEND_D", true, ""], [false, "ALONE", "ALONE_D", true, ""]], func(with: bool) -> void:
		Settings.coop = with
		Settings.save_file()
		play.emit())
	v.add_child(gun_row())
	_back_button(v, title)


## Survival: how it goes, how many friends, start.
func survival() -> void:
	var v := _center(_open("survival", 0.82))
	v.add_theme_constant_override("separation", 12)
	var mode := Settings.siege_mode
	var name_key: String = {"survival": "SURVIVAL", "defense": "DEFENSE", "mission": "MISSION"}[mode]
	v.add_child(UIKit.label(name_key, 36, UIKit.PALE, 900))
	var modes := HBoxContainer.new()
	modes.alignment = BoxContainer.ALIGNMENT_CENTER
	modes.add_theme_constant_override("separation", 12)
	v.add_child(modes)
	for k: String in Settings.SIEGES:
		var mb := UIKit.button("SV_MODE_" + k, Settings.siege_mode == k, 24)
		mb.custom_minimum_size = Vector2(280, 56)
		mb.pressed.connect(func() -> void:
			Settings.siege_mode = k
			survival()
			_screen.modulate.a = 1.0)
		modes.add_child(mb)
	v.add_child(UIKit.label(name_key + "_D", 19, UIKit.EMBER, 600))
	var pc := PanelContainer.new()
	v.add_child(pc)
	var list := VBoxContainer.new()
	list.custom_minimum_size.x = 860
	list.add_theme_constant_override("separation", 6)
	pc.add_child(list)
	for i in 5:
		list.add_child(UIKit.label("%s_HOW_%d" % [{"survival": "SV", "defense": "DF", "mission": "MS"}[mode], i + 1], 18, UIKit.PALE, 500, HORIZONTAL_ALIGNMENT_LEFT))
	_choice(list, "SV_MATES", [1, 2, 3], ["1", "2", "3"], "mates")
	_choice(list, "S_DIFF", Difficulty.LEVELS, ["SKILL_easy", "SKILL_normal", "SKILL_hard"], "difficulty")
	if mode == "mission" and Settings.best_mission > 0:
		v.add_child(UIKit.label("%s  \u2066%s\u2069" % [tr("MS_BEST"), ArenaHud.clock(Settings.best_mission)], 18, UIKit.DIM, 600))
	if mode == "defense" and Settings.best_defense > 0:
		v.add_child(UIKit.label("%s  \u2066%d%%\u2069" % [tr("DF_BEST"), Settings.best_defense], 18, UIKit.DIM, 600))
	if mode == "survival" and Settings.best_survival > 0:
		v.add_child(UIKit.label("%s  %d" % [tr("SV_BEST"), Settings.best_survival], 18, UIKit.DIM, 600))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var go := UIKit.button("START_MATCH", true, 28)
	go.pressed.connect(func() -> void:
		Settings.save_file()
		survive.emit())
	row.add_child(go)
	var fr := UIKit.button("FRIENDS", false, 24)       # the same mode, in a room for friends
	fr.custom_minimum_size = Vector2(240, 62)
	fr.add_theme_stylebox_override("normal", UIKit.box(Color(0.20, 0.09, 0.03, 0.88), 8, UIKit.EMBER, 2))
	fr.pressed.connect(func() -> void:
		var c := RoomConfig.from_dict(Settings.room)
		c.set_mode(mode)
		c.mates = Settings.mates
		c.skill = Settings.difficulty
		Settings.room = c.to_dict()
		Settings.save_file()
		friends())
	fr.visible = not Settings.web()
	row.add_child(fr)
	var b := UIKit.button("BACK", false, 22)
	b.custom_minimum_size = Vector2(180, 62)
	b.pressed.connect(title)
	row.add_child(b)
	_focus(go)


func survival_result(won: bool, st: Dictionary) -> void:
	var v := _center(_open("result", 0.70))
	v.add_theme_constant_override("separation", 10)
	var def: bool = st.has("defense")
	var mis: bool = st.has("mission")
	var head := ("DF_WIN" if def else ("MS_WIN" if mis else "WIN")) if won else ({"post": "DF_LOST", "case": "MS_LOST"}.get(st.get("why", ""), "LEFT_BEHIND" if st.crew_left else "LOSE") as String)
	v.add_child(UIKit.label(head, 58, UIKit.GOOD if won else UIKit.BAD, 900))
	v.add_child(UIKit.label("SV_LOSE_D" if head == "LOSE" else head + "_D", 20, UIKit.DIM, 500))
	if st.best:
		v.add_child(UIKit.label("NEW_BEST", 20, UIKit.EMBER, 800))
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 46)
	v.add_child(top)
	for a: Array in [["STAGE", "%d / %d" % [st.wave, MissionRules.STAGES]] if mis else ["WAVE", "%d / %d" % [st.wave, DefenseRules.WAVES] if def else str(st.wave)], ["KILLS", str(st.kills)], ["DF_CHARGE", "%d%%" % st.charge] if def else ["SV_ZONES", "%d / 3" % st.zones], ["TIME", ArenaHud.clock(st.time)]] + ([["DF_POST", "%d%%" % st.post]] if def else []):
		var c := VBoxContainer.new()
		c.add_child(UIKit.label(a[0], 16, UIKit.DIM))
		var n := UIKit.number(26)
		n.text = a[1]
		c.add_child(n)
		top.add_child(c)
	var pc := PanelContainer.new()
	v.add_child(pc)
	var g := GridContainer.new()
	g.columns = 7
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 4)
	pc.add_child(g)
	for k: String in ["C_NAME", "KILLS", "SV_REVIVES", "SV_DOWNS", "SV_EARNED", "SV_SPENT", "DF_MENDED" if def else ("MS_CANS" if mis else "SV_GIVEN")]:
		g.add_child(UIKit.label(k, 15, UIKit.DIM))
	for r: Dictionary in st.crew:
		var n := UIKit.label("%s%s" % [tr(r.name), " (%s)" % tr("YOU") if r.me else ""], 19, UIKit.EMBER if r.me else UIKit.PALE, 700, HORIZONTAL_ALIGNMENT_LEFT)
		n.custom_minimum_size.x = 190
		g.add_child(n)
		for x: int in [r.kills, r.revives, r.downs, r.earned, r.spent, r.mended if def else r.given]:
			var l := UIKit.number(18, UIKit.PALE if r.me else UIKit.DIM)
			l.text = str(x)
			g.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var ways: Array = [["RESTART", restart, true], ["MENU", to_menu, false]]
	if session.is_online():
		ways = [["RESTART", restart, true], ["ROOM_BACK", rooms, false], ["MENU", to_menu, false]] if session.is_authority() else [["LEAVE", to_menu, false]]
		if not session.is_authority():
			row.add_child(UIKit.label("WAIT_HOST", 18, UIKit.EMBER, 600))
	for a: Array in ways:
		var b := UIKit.button(a[0], a[2], 24)
		b.custom_minimum_size = Vector2(240, 60)
		b.pressed.connect(func() -> void: (a[1] as Signal).emit())
		row.add_child(b)
		if a[2]:
			_focus(b)


func gun_row() -> Control:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	h.add_child(UIKit.label("R_GUN", 19, UIKit.DIM, 600))
	var group := ButtonGroup.new()
	for g: String in Arsenal.PRIMARIES:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = "G_" + g
		b.custom_minimum_size = Vector2(120, 46)
		b.add_theme_font_size_override("font_size", 18)
		b.set_pressed_no_signal(Settings.primary == g)
		b.pressed.connect(func() -> void:
			Sfx.play(&"click", -8.0)
			Settings.primary = g
			Settings.save_file())
		h.add_child(b)
	return h


# ------------------------------------------------------------ friends on one Wi-Fi
var _found: VBoxContainer

func friends() -> void:
	var v := _center(_open("friends", 0.86))
	v.add_theme_constant_override("separation", 10)
	v.add_child(UIKit.label("FRIENDS", 36, UIKit.PALE, 900))
	v.add_child(UIKit.label("FRIENDS_D", 17, UIKit.DIM, 500))
	v.add_child(_lan_note(true))
	var who := HBoxContainer.new()
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_theme_constant_override("separation", 12)
	who.add_child(UIKit.label("NICK", 20, UIKit.PALE, 700))
	var name_box := _edit(Settings.nick, "NICK_HINT", 14, 300)
	name_box.text_changed.connect(func(t: String) -> void:
		Settings.nick = Net.clean_name(t) if t.strip_edges() != "" else "")
	name_box.text_submitted.connect(func(_t: String) -> void: name_box.release_focus())
	who.add_child(name_box)
	v.add_child(who)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	var left := PanelContainer.new()
	h.add_child(left)
	var lv := VBoxContainer.new()
	lv.custom_minimum_size = Vector2(380, 290)
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 14)
	left.add_child(lv)
	var open := UIKit.button("OPEN_ROOM", true, 28)
	open.custom_minimum_size = Vector2(320, 74)
	open.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	open.pressed.connect(func() -> void: open_shared.emit())
	lv.add_child(open)
	var d := UIKit.label("OPEN_ROOM_D", 17, UIKit.PALE, 500)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(d)
	var right := PanelContainer.new()
	h.add_child(right)
	var rv := VBoxContainer.new()
	rv.custom_minimum_size = Vector2(560, 290)
	rv.add_theme_constant_override("separation", 8)
	right.add_child(rv)
	rv.add_child(UIKit.label("FOUND", 22, UIKit.EMBER, 800))
	_found = VBoxContainer.new()
	_found.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_found.add_theme_constant_override("separation", 6)
	rv.add_child(_found)
	var by := HBoxContainer.new()
	by.alignment = BoxContainer.ALIGNMENT_CENTER
	by.add_theme_constant_override("separation", 10)
	by.add_child(UIKit.label("BY_CODE", 17, UIKit.DIM, 600))
	var go := UIKit.button("TYPE_CODE", false, 20)
	go.custom_minimum_size = Vector2(230, 52)
	go.pressed.connect(keypad)
	by.add_child(go)
	rv.add_child(by)
	_back_button(v, func() -> void:
		friends_closed.emit()
		title())
	Net.search(true)
	if not Net.rooms_changed.is_connected(_list_rooms):
		Net.rooms_changed.connect(_list_rooms)
	_list_rooms()


## Own number keys: a phone's keyboard would cover the screen, and may type other digits.
func keypad() -> void:
	var v := _center(_open("keypad", 0.86))
	v.add_theme_constant_override("separation", 10)
	v.add_child(UIKit.label("CODE", 26, UIKit.PALE, 800))
	v.add_child(UIKit.label("CODE_WHERE", 17, UIKit.DIM, 500))
	var typed := UIKit.number(48, UIKit.EMBER)
	typed.text = "_ _ _ _ _"
	v.add_child(typed)
	var state := {"n": ""}
	var go := UIKit.button("JOIN", true, 26)
	go.disabled = true
	var show_it := func() -> void:
		var t := ""
		for i in 5:
			t += (state.n[i] if i < state.n.length() else "_") + (" " if i < 4 else "")
		typed.text = t
		go.disabled = state.n.length() != 5
	var g := GridContainer.new()
	g.columns = 5
	g.layout_direction = Control.LAYOUT_DIRECTION_LTR
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	for d: String in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"]:
		var b := UIKit.button(d, false, 32)
		b.add_theme_font_override("font", UIKit.figures())
		b.custom_minimum_size = Vector2(112, 82)
		b.pressed.connect(func() -> void:
			if state.n.length() < 5:
				state.n += d
			show_it.call())
		g.add_child(b)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	go.custom_minimum_size = Vector2(300, 64)
	go.pressed.connect(func() -> void: join_shared.emit(state.n))
	row.add_child(go)
	var wipe := UIKit.button("ERASE", false, 22)
	wipe.custom_minimum_size = Vector2(150, 64)
	wipe.pressed.connect(func() -> void:
		state.n = state.n.left(-1) if state.n.length() > 0 else ""
		show_it.call())
	row.add_child(wipe)
	var out := UIKit.button("BACK", false, 22)
	out.custom_minimum_size = Vector2(150, 64)
	out.pressed.connect(friends)
	row.add_child(out)


## This phone's address, so two people can see at a glance whether they are on one network.
func _my_address() -> String:
	var a := Net.addresses()
	return "%s  %s" % [tr("MY_ADDRESS"), "\u2066%s\u2069" % a[0] if not a.is_empty() else tr("NO_WIFI")]


## Same network, same version: said wherever people meet.
func _lan_note(full: bool) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIKit.box(Color(UIKit.EMBER, 0.14), 8, UIKit.EMBER, 1))
	var l := VBoxContainer.new()
	box.add_child(l)
	for k: String in (["LAN_NOTE", "LAN_NOTE_D"] if full else ["LAN_NOTE"]):
		var t := UIKit.label(k, 17 if full else 15, UIKit.PALE, 700 if k == "LAN_NOTE" else 500)
		if not full:
			t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_child(t)
	l.add_child(UIKit.label(_my_address(), 15, UIKit.EMBER, 600))
	return box


func _edit(text: String, hint: String, longest: int, width: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.max_length = longest
	e.custom_minimum_size = Vector2(width, 50)
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.add_theme_font_size_override("font_size", 22)
	e.add_theme_stylebox_override("normal", UIKit.box(Color(0.05, 0.065, 0.09, 0.9), 8, Color(1, 1, 1, 0.25), 1))
	e.add_theme_stylebox_override("focus", UIKit.box(Color(0.07, 0.085, 0.11, 0.95), 8, UIKit.EMBER, 2))
	return e


func _list_rooms() -> void:
	if _name != "friends" or not is_instance_valid(_found):
		return
	for c in _found.get_children():
		c.queue_free()
	if Net.addresses().is_empty():
		_found.add_child(UIKit.label("NO_WIFI", 18, UIKit.BAD, 600))
	elif Net.rooms.is_empty():
		_found.add_child(UIKit.label("SEARCHING", 18, UIKit.DIM, 500))
	for r in Net.rooms.slice(0, 3):
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 54)
		b.add_theme_font_size_override("font_size", 19)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = "%s   ·   %s   ·   %s   ·   %d" % [r.host, tr((load("res://data/modes/%s.tres" % r.mode) as ModeData).name_key), tr((load("res://data/maps/%s.tres" % r.map) as MapData).name_key), r.people]
		b.disabled = not r.open and not (r.mode in RoomConfig.SIEGES and r.ip == Net.last_host)      # one's own running siege can be entered again
		b.pressed.connect(func() -> void:
			Sfx.play(&"click", -6.0)
			join_shared.emit(r.ip))
		_found.add_child(b)


## A short message with one way out.
func notice(key: String, then: Callable) -> void:
	var v := _center(_open("notice", 0.86))
	var t := UIKit.label(key, 24, UIKit.PALE, 700)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 860
	v.add_child(t)
	if key in ["NET_SILENT", "NET_FAILED"]:
		v.add_child(UIKit.label(_my_address(), 18, UIKit.EMBER, 600))
	if key == "NET_CUT" and Net.last_host != "":
		var back := UIKit.button("GO_BACK", true, 28)
		back.custom_minimum_size = Vector2(380, 70)
		back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		back.pressed.connect(func() -> void: join_shared.emit(Net.last_host))
		v.add_child(back)
	var b := UIKit.button("OK", key != "NET_CUT")
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(then)
	v.add_child(b)
	_focus(b)


func joining() -> void:
	var v := _center(_open("joining", 0.86))
	v.add_child(UIKit.label("JOINING", 28, UIKit.PALE, 700))
	v.add_child(UIKit.label("JOINING_D", 19, UIKit.DIM, 500))
	_back_button(v, func() -> void: leave_room.emit())


## The last question of the story. There is no way back from this screen except an answer.
func choice() -> void:
	var v := _center(_open("choice", 0.90))
	v.add_child(UIKit.label("CHOICE", 38, UIKit.PALE, 900))
	_cards(v, [["close", "CLOSE", "CLOSE_D", true, ""], ["enter", "ENTER", "ENTER_D", true, ""]], func(how: String) -> void: chosen.emit(how), 360)


# ------------------------------------------------------------ settings
func settings(back: Callable) -> void:
	_back = back
	var s := _open("settings", 0.80)
	var v := _center(s)
	v.add_child(UIKit.label("SETTINGS", 34, UIKit.PALE, 800))
	var pc := PanelContainer.new()
	v.add_child(pc)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(980, 470)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pc.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	sc.add_child(list)
	_choice(list, "S_DIFF", Difficulty.LEVELS, ["SKILL_easy", "SKILL_normal", "SKILL_hard"], "difficulty")
	var pc_ui := Settings.desktop()
	if pc_ui and not Settings.web():
		_choice(list, "S_FULL", [true, false], ["ON", "OFF"], "fullscreen")
	_choice(list, "S_QUALITY", Settings.PRESETS, ["Q_low", "Q_medium", "Q_high", "Q_ultra"], "quality")
	var hs := Settings.available_heights()
	var names: Array = []
	for h in hs:
		names.append("RES_AUTO" if h == 0 else ("4K" if h == 2160 else "%dp" % h))
	_choice(list, "S_RES", hs, names, "height")
	if 2160 in hs:
		var w := UIKit.label("S_4K_WARN_PC" if pc_ui else "S_4K_WARN", 16, UIKit.EMBER, 500)
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(w)
	if Settings.web():
		_choice(list, "S_FPS", [30, 60], ["30", "60"], "fps_cap")
	elif pc_ui:
		_choice(list, "S_FPS", [30, 60, 120, 144, 0], ["30", "60", "120", "144", "FPS_FREE"], "fps_cap")
		_choice(list, "S_VSYNC", [true, false], ["ON", "OFF"], "vsync")
	else:
		_choice(list, "S_FPS", [30, 60, 90, 120], ["30", "60", "90", "120"], "fps_cap")
	_choice(list, "S_ADAPT_PC" if pc_ui else "S_ADAPT", [true, false], ["ON", "OFF"], "adaptive")
	_choice(list, "S_AUTOQ", [true, false], ["ON", "OFF"], "auto_quality")
	_slider(list, "S_BRIGHT", 0.6, 1.8, "brightness")
	_slider(list, "S_SENS", 0.3, 2.5, "sensitivity")
	_choice(list, "S_ASSIST", [true, false], ["ON", "OFF"], "aim_assist")
	_choice(list, "S_AUTO", [true, false], ["ON", "OFF"], "auto_fire")
	_choice(list, "S_INV", [true, false], ["ON", "OFF"], "invert_y")
	if not pc_ui:
		_choice(list, "S_VIB", [true, false], ["ON", "OFF"], "vibration")
		_slider(list, "S_BUTTONS", 0.8, 1.35, "button_scale")
	_slider(list, "S_SHAKE", 0.0, 1.0, "camera_shake")
	_choice(list, "S_CALM", [true, false], ["ON", "OFF"], "calm_scares")
	_slider(list, "S_MUSIC", 0.0, 1.0, "music")
	_slider(list, "S_SFX", 0.0, 1.0, "effects")
	_choice(list, "S_RADIO", [true, false], ["ON", "OFF"], "radio_voice")
	_choice(list, "S_VOICE", ["ar", "en"], ["العربية", "English"], "voice_lang")
	_choice(list, "S_MUTE", [true, false], ["ON", "OFF"], "muted")
	_choice(list, "S_INTRO", [true, false], ["ON", "OFF"], "play_intro")
	_choice(list, "S_SHOWFPS", [true, false], ["ON", "OFF"], "show_fps")
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	v.add_child(foot)
	var b := UIKit.button("BACK", true)
	b.pressed.connect(func() -> void:
		Settings.save_file()
		_back.call())
	foot.add_child(b)
	if _back == title:
		for a: Array in [["S_STORY", func() -> void: watch_story.emit()], ["S_REPLAY", func() -> void: watch_opening.emit()], ["CREDITS", credits]]:
			var x := UIKit.button(a[0], false, 20)
			x.custom_minimum_size = Vector2(210, 62)
			x.pressed.connect(a[1])
			foot.add_child(x)
	_focus(b)


func _row(list: Control, key: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var l := UIKit.label(key, 21, UIKit.PALE, 600, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	list.add_child(h)
	return h


func _choice(list: Control, key: String, values: Array, names: Array, prop: String) -> void:
	var h := _row(list, key)
	var g := ButtonGroup.new()
	for i in values.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = g
		b.text = names[i]
		b.custom_minimum_size = Vector2(84, 48)
		b.add_theme_font_size_override("font_size", 18)
		b.set_pressed_no_signal(Settings.get(prop) == values[i])
		b.toggled.connect(func(on: bool) -> void:
			if on:
				Sfx.play(&"click", -8.0)
				Settings.set(prop, values[i])
				Settings.apply())
		h.add_child(b)


func _slider(list: Control, key: String, lo: float, hi: float, prop: String) -> void:
	var h := _row(list, key)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.05
	s.value = Settings.get(prop)
	s.custom_minimum_size = Vector2(340, 48)
	s.size_flags_vertical = Control.SIZE_FILL
	s.value_changed.connect(func(x: float) -> void:
		Settings.set(prop, x)
		if prop != "sensitivity":
			Settings.apply())
	h.add_child(s)


func credits() -> void:
	var v := _center(_open("credits", 0.88))
	v.add_child(UIKit.label("CREDITS", 34, UIKit.PALE, 800))
	var pc := PanelContainer.new()
	v.add_child(pc)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(1060, 450)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pc.add_child(sc)
	var l := UIKit.label(FileAccess.get_file_as_string("res://data/credits.txt") + "\n\n" + Engine.get_license_text(), 15, UIKit.PALE, 500, HORIZONTAL_ALIGNMENT_LEFT)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text_direction = Control.TEXT_DIRECTION_LTR
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(l)
	var b := UIKit.button("BACK", true)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: settings(title))
	v.add_child(b)


# ------------------------------------------------------------ rooms
## Every control writes a RoomConfig through the session, then redraws the seats from what the session accepted.
func room() -> void:
	var s := _open("room", 0.80)
	var v := _center(s)
	v.add_theme_constant_override("separation", 8)
	var shared := session.is_online()
	var runs := session.is_authority()
	v.add_child(UIKit.label("SHARED_ROOM" if shared else "ROOM_TITLE", 32, UIKit.PALE, 800))
	if shared and runs:
		var top := HBoxContainer.new()
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		top.add_theme_constant_override("separation", 14)
		top.add_child(UIKit.label("CODE", 18, UIKit.DIM, 600))
		var num := UIKit.number(27, UIKit.EMBER)
		num.text = (session as LanSession).code if (session as LanSession).code != "" else "—"
		top.add_child(num)
		top.add_child(UIKit.label("WAIT_FRIENDS", 16, UIKit.DIM, 500))
		v.add_child(top)
	else:
		v.add_child(UIKit.label("WAIT_HOST" if shared else "ROOM_NOTE", 16, UIKit.EMBER if shared else UIKit.DIM, 500))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var c := session.config
	var d := c.mode_data()
	# the match: what, where and how long
	var list := _panel(h, "R_MATCH", 630)
	for modes: Array in ([RoomConfig.SIEGES, RoomConfig.MODES] if shared else [RoomConfig.MODES]):      # with friends: together first, then against each other
		_room_choice(list, "", modes, modes.map(func(m: String) -> String: return (load("res://data/modes/%s.tres" % m) as ModeData).name_key), "mode", 200)
	list.add_child(UIKit.label(d.brief_key, 15, UIKit.EMBER, 500))
	if c.siege():
		for i in 5:
			var line := UIKit.label("%s_HOW_%d" % [{"survival": "SV", "defense": "DF", "mission": "MS"}[c.mode], i + 1], 15, UIKit.PALE, 500, HORIZONTAL_ALIGNMENT_LEFT)
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			list.add_child(line)
		_room_choice(list, "SV_CREW", range(1, RoomConfig.CREW), ["2", "3", "4"], "mates", 72)
		_room_choice(list, "S_DIFF", RoomConfig.SKILLS, ["SKILL_easy", "SKILL_normal", "SKILL_hard"], "skill", 120)
	else:
		_room_details(list, c, d, shared)
	# the people: you, then who sits where
	var seats := _panel(h, "R_YOU", 510)
	_room_choice(seats, "R_HERO", Heroes.ALL.keys(), Heroes.ALL.values(), "hero", 112)
	if not c.siege():                            # there everyone starts with a pistol
		_room_choice(seats, "", Arsenal.PRIMARIES, Arsenal.PRIMARIES.map(func(g: String) -> String: return "G_" + g), "gun", 92)
	if not d.duel and not c.siege():
		_room_choice(seats, "R_TEAM", [0, 1], ["TEAM_0", "TEAM_1"], "team", 170)
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 22)
	sides.size_flags_vertical = Control.SIZE_EXPAND_FILL
	seats.add_child(sides)
	for t in (1 if c.siege() else 2):
		var side := VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 2)
		sides.add_child(side)
		side.add_child(UIKit.label("TEAM_%d" % t, 19, ArenaMatch.COLORS[t], 800, HORIZONTAL_ALIGNMENT_LEFT))
		for m in session.crew(t):
			var r := HBoxContainer.new()
			var n := UIKit.label(m.name_key, 17, UIKit.PALE, 600, HORIZONTAL_ALIGNMENT_LEFT)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n.clip_text = true
			r.add_child(n)
			var tag := "BOT" if m.bot else ("YOU" if m.id == session.me else ("HOST" if m.peer == 1 else "FRIEND"))
			r.add_child(UIKit.label(tag, 14, UIKit.DIM if m.bot else (UIKit.EMBER if m.id == session.me else UIKit.GOOD), 700))
			side.add_child(r)
		if session.crew(t).is_empty():
			side.add_child(UIKit.label("WAIT_RIVAL", 17, UIKit.DIM, 500, HORIZONTAL_ALIGNMENT_LEFT))
	if shared:
		seats.add_child(_lan_note(false))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var go := UIKit.button("START_MATCH", true, 28)
	go.custom_minimum_size = Vector2(340, 56)
	go.pressed.connect(func() -> void: start_room.emit())
	if runs:
		go.disabled = not session.can_start()
		row.add_child(go)
	else:
		go.free()
	var out := UIKit.button("LEAVE_ROOM", false, 22)
	out.custom_minimum_size = Vector2(220, 56)
	out.pressed.connect(func() -> void: leave_room.emit())
	row.add_child(out)
	_focus(go if runs else out)


## Map, sizes and length of a match between two crews.
func _room_details(list: Control, _c: RoomConfig, d: ModeData, shared: bool) -> void:
	_map_cards(list)
	if not d.duel:
		var crowd := _room_choice(list, "R_MATES", range(RoomConfig.MAX_MATES + 1), ["R_SOLO", "1", "2", "3"], "mates", 54)
		_room_choice(list, "R_FOES", range(1, RoomConfig.MAX_FOES + 1), ["1", "2", "3", "4"], "foes", 48, crowd)
	if not (d.duel and shared):
		_room_choice(list, "R_SKILL", RoomConfig.SKILLS, ["SKILL_easy", "SKILL_normal", "SKILL_hard"], "skill", 120)
	var goal := _room_choice(list, "R_TIME", d.minute_choices, d.minute_choices.map(func(n: int) -> String: return str(n)), "minutes", 54)
	_room_choice(list, "R_LIMIT", d.limit_choices, d.limit_choices.map(func(n: int) -> String: return str(n)), "limit", 54, goal)


func _panel(h: Control, title_key: String, width: int) -> VBoxContainer:
	var p := PanelContainer.new()
	h.add_child(p)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(width, 0)
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(UIKit.label(title_key, 18, UIKit.DIM, 700, HORIZONTAL_ALIGNMENT_LEFT))
	return v


## Maps are chosen by their picture.
func _map_cards(list: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	list.add_child(h)
	for id: String in RoomConfig.MAPS:
		var on := session.config.map == id
		var b := Button.new()
		b.custom_minimum_size = Vector2(204, 112)
		b.clip_contents = true
		b.disabled = not session.is_authority()
		for st: String in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(st, UIKit.box(Color(0.03, 0.04, 0.06), 8, UIKit.EMBER if on else Color(1, 1, 1, 0.16), 3 if on else 1))
		var art := TextureRect.new()
		art.texture = load("res://assets/textures/map_%s.jpg" % id)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_and_offsets_preset(PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
		art.modulate = Color.WHITE if on else Color(0.62, 0.62, 0.66)
		art.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(art)
		var strip := ColorRect.new()
		strip.color = Color(0.86, 0.34, 0.07, 0.92) if on else Color(0.01, 0.015, 0.025, 0.78)
		strip.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 4)
		strip.offset_top = -34
		strip.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(strip)
		var n := UIKit.label((load("res://data/maps/%s.tres" % id) as MapData).name_key, 17, Color.WHITE if on else UIKit.PALE, 700)
		n.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		strip.add_child(n)
		b.pressed.connect(func() -> void:
			Sfx.play(&"click", -8.0)
			var c := RoomConfig.from_dict(session.config.to_dict())
			c.map = id
			session.update_config(c)
			Settings.room = session.config.to_dict()
			room()
			_screen.modulate.a = 1.0)
		h.add_child(b)


## beside: an existing row to share, for two short choices that belong together.
func _room_choice(list: Control, key: String, values: Array, names: Array, prop: String, width: int, beside: HBoxContainer = null) -> HBoxContainer:
	var h := beside if beside else _row(list, key)
	if key == "":                                # no name: the buttons share the whole row
		h.get_child(0).free()
	if beside:
		var l := UIKit.label(key, 19, UIKit.PALE, 600)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
	for i in values.size():
		var b := Button.new()
		b.toggle_mode = true
		b.text = names[i]
		b.custom_minimum_size = Vector2(width, 42)
		b.add_theme_font_size_override("font_size", 18)
		var own := prop in ["hero", "gun", "team"]
		var mine: Variant = session.config.get(prop)
		if session.is_online() and not session.is_authority() and own:
			var m := session.member(session.me)
			mine = {"hero": (session as LanSession).hero, "gun": (session as LanSession).gun, "team": m.team if m else 0}[prop]
		b.disabled = not own and not session.is_authority()
		if values[i] is String and session.is_online() and (values[i] == "duel" and (session as LanSession).humans() > 2 or values[i] in RoomConfig.SIEGES and (session as LanSession).humans() > RoomConfig.CREW):
			b.disabled = true
		b.set_pressed_no_signal(mine == values[i])
		b.pressed.connect(func() -> void:
			Sfx.play(&"click", -8.0)
			if own:
				var now := session.member(session.me)
				var pick := {"hero": now.look if now else session.config.hero, "gun": now.gun if now else session.config.gun, "team": now.team if now else session.config.team}
				pick[prop] = values[i]
				Settings.hero = pick.hero
				Settings.primary = pick.gun
				session.set_profile(pick.hero, pick.gun, pick.team)
				if session.is_authority():
					Settings.room = session.config.to_dict()
				room()
				_screen.modulate.a = 1.0
				return
			var c := RoomConfig.from_dict(session.config.to_dict())
			if prop == "mode":
				c.set_mode(values[i])
			else:
				c.set(prop, values[i])
			session.update_config(c)
			Settings.room = session.config.to_dict()
			room()
			_screen.modulate.a = 1.0)
		h.add_child(b)
	return h


func arena_result(r: Dictionary, in_story := false) -> void:
	var v := _center(_open("arena_result", 0.70))
	v.add_theme_constant_override("separation", 8)
	var draw: bool = r.winner < 0
	v.add_child(UIKit.label("A_DRAW" if draw else ("A_WIN" if r.won else "A_LOSE"), 54, UIKit.PALE if draw else (UIKit.GOOD if r.won else UIKit.BAD), 900))
	v.add_child(UIKit.label("BY_LIMIT" if r.by_limit else "BY_TIME", 18, UIKit.DIM, 500))
	var sc := HBoxContainer.new()
	sc.alignment = BoxContainer.ALIGNMENT_CENTER
	sc.add_theme_constant_override("separation", 22)
	v.add_child(sc)
	var order := [r.team, 1 - int(r.team)]
	for i in 2:
		var n := UIKit.number(50, ArenaMatch.COLORS[order[i]])
		n.text = str(r.scores[order[i]])
		sc.add_child(n)
		if i == 0:
			sc.add_child(UIKit.number(34, UIKit.DIM))
			(sc.get_child(-1) as Label).text = ":"
	var pc := PanelContainer.new()
	v.add_child(pc)
	var g := GridContainer.new()
	var zones: bool = r.mode == "domination"
	var heads := ["C_NAME", "C_K", "C_D", "C_A"] + (["C_Z"] if zones else []) + ["C_P"]
	g.columns = heads.size()
	g.add_theme_constant_override("h_separation", 34)
	g.add_theme_constant_override("v_separation", 3)
	pc.add_child(g)
	for k: String in heads:
		g.add_child(UIKit.label(k, 15, UIKit.DIM))
	for t: int in order:
		var crew: Array = r.seats.filter(func(m: Dictionary) -> bool: return m.team == t)
		var pts := func(m: Dictionary) -> int: return m.kills * 100 + m.assists * 40 + m.captures * 150
		crew.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return pts.call(a) > pts.call(b))
		for m: Dictionary in crew:
			var own: bool = m.id == session.me
			var n := UIKit.label(m.name, 18, UIKit.PALE if own else ArenaMatch.COLORS[t], 900 if own else 600, HORIZONTAL_ALIGNMENT_LEFT)
			n.custom_minimum_size.x = 210
			g.add_child(n)
			for x: int in [m.kills, m.deaths, m.assists] + ([m.captures] if zones else []) + [pts.call(m)]:
				var l := UIKit.number(17, UIKit.PALE if own else UIKit.DIM)
				l.text = str(x)
				g.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	for a: Array in ([["CONTINUE", next, true], ["RESTART", restart, false], ["MENU", to_menu, false]] if in_story else ([["RESTART", restart, true], ["ROOM_BACK", rooms, false], ["MENU", to_menu, false]] if session.is_authority() else [["LEAVE", to_menu, false]])):
		if a[0] == "LEAVE":
			row.add_child(UIKit.label("WAIT_HOST", 18, UIKit.EMBER, 600))
		var b := UIKit.button(a[0], a[2], 23)
		b.custom_minimum_size = Vector2(230, 60)
		b.pressed.connect(func() -> void: (a[1] as Signal).emit())
		row.add_child(b)
		if a[2]:
			_focus(b)


# ------------------------------------------------------------ pause / perks / result
func pause() -> void:
	var v := _center(_open("pause", 0.66))
	v.add_child(UIKit.label("PAUSED", 46, UIKit.PALE, 900))
	var ways: Array = [["RESUME", resume, true], ["SETTINGS", null, false], ["RESTART", restart, false], ["MENU", to_menu, false]]
	if session.is_online() and session.status == MatchSession.Status.LIVE:      # nobody can stop or restart a shared match alone
		ways = [["RESUME", resume, true], ["SETTINGS", null, false], ["LEAVE", to_menu, false]]
	for a: Array in ways:
		var b := UIKit.button(a[0], a[2])
		b.pressed.connect(func() -> void:
			if a[1] == null:
				settings(pause)
			else:
				(a[1] as Signal).emit())
		v.add_child(b)
		if a[2]:
			_focus(b)
	if Settings.desktop():
		_keys(v)


func perk(ids: Array[String]) -> void:
	var v := _center(_open("perk", 0.45))
	v.add_child(UIKit.label("PERK_TITLE", 34, UIKit.PALE, 800))
	v.add_child(UIKit.label("PERK_HOW_PC" if Settings.desktop() else "PERK_HOW", 20, UIKit.DIM, 600))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	for i in ids.size():
		var id := ids[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(300, 290 if Settings.desktop() else 240)
		b.pressed.connect(func() -> void: perk_chosen.emit(id))
		var box := VBoxContainer.new()
		box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		box.offset_left = 16
		box.offset_right = -16
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", 12)
		box.mouse_filter = MOUSE_FILTER_IGNORE
		var ic := Control.new()
		ic.custom_minimum_size = Vector2(0, 74)
		ic.mouse_filter = MOUSE_FILTER_IGNORE
		ic.draw.connect(_perk_icon.bind(ic, id))
		box.add_child(ic)
		box.add_child(UIKit.label("PERK_" + id, 26, UIKit.EMBER, 800))
		var d := UIKit.label("PERK_%s_D" % id, 18, UIKit.PALE, 500)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(d)
		if Settings.desktop():
			var n := UIKit.number(18, UIKit.DIM)
			n.text = str(i + 1)
			box.add_child(n)
			var ev := InputEventKey.new()
			ev.physical_keycode = (KEY_1 + i) as Key
			var sc := Shortcut.new()
			sc.events = [ev]
			b.shortcut = sc
			b.shortcut_in_tooltip = false
		b.add_child(box)
		h.add_child(b)
		if i == 0:
			_focus(b)


func _perk_icon(c: Control, id: String) -> void:
	var o := c.size * 0.5
	var w := UIKit.PALE
	c.draw_circle(o, 36, Color(UIKit.EMBER, 0.16), true, -1, true)
	c.draw_arc(o, 36, 0, TAU, 40, Color(UIKit.EMBER, 0.8), 2.0, true)
	match id:
		"DAMAGE":
			c.draw_rect(Rect2(o + Vector2(-7, -4), Vector2(14, 24)), w)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(-7, -7), o + Vector2(-4, -17), o + Vector2(0, -23), o + Vector2(4, -17), o + Vector2(7, -7)]), w)
		"RELOAD":
			c.draw_arc(o, 17, -0.4, PI * 1.4, 28, w, 4.0, true)
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(7, -6), o + Vector2(24, -8), o + Vector2(16, -20)]), w)
		"HEALTH":
			c.draw_rect(Rect2(o + Vector2(-5, -17), Vector2(10, 34)), w)
			c.draw_rect(Rect2(o + Vector2(-17, -5), Vector2(34, 10)), w)
		"SPEED":
			for i in 3:
				var x := o + Vector2(i * 11 - 14, 0)
				c.draw_polyline(PackedVector2Array([x + Vector2(-4, -13), x + Vector2(7, 0), x + Vector2(-4, 13)]), w, 4.0, true)
		"LEECH":
			c.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -22), o + Vector2(9, -6), o + Vector2(14, 6), o + Vector2(8, 18), o + Vector2(-8, 18), o + Vector2(-14, 6), o + Vector2(-6, -4)]), w)
		"MAG":
			for i in 4:
				c.draw_rect(Rect2(o + Vector2(-16, -17 + i * 9), Vector2(32, 6)), w)
		"BLAST":
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8)
				c.draw_line(o + d * 8, o + d * (24 if i % 2 == 0 else 17), w, 4.0, true)


func result(won: bool, st: Dictionary, in_story := false) -> void:
	var v := _center(_open("result", 0.62))
	v.add_theme_constant_override("separation", 10)
	v.add_child(UIKit.label("WIN" if won else "LOSE", 64, UIKit.GOOD if won else UIKit.BAD, 900))
	v.add_child(UIKit.label(("N_5" if in_story else "WIN_D") if won else "LOSE_D", 21, UIKit.DIM, 500))
	var sc := UIKit.number(54)
	sc.text = "0"
	v.add_child(sc)
	create_tween().tween_method(func(x: float) -> void: sc.text = Hud._group(int(x)), 0.0, float(st.score), 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	if st.best and st.score > 0:
		v.add_child(UIKit.label("NEW_BEST", 22, UIKit.EMBER, 800))
	var pc := PanelContainer.new()
	v.add_child(pc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 46)
	pc.add_child(h)
	for a: Array in [["WAVE", "%d / %d" % [st.wave, st.get("waves", Waves.LIST.size())]], ["KILLS", str(st.kills)], ["HEADSHOTS", str(st.headshots)],
			["ACCURACY", "%d%%" % int(st.accuracy * 100)], ["TIME", "%d:%02d" % [int(st.time) / 60, int(st.time) % 60]]] + ([["KILLS_FRIEND", str(st.partner_kills)]] if st.get("partner_kills", -1) >= 0 else []):
		var c := VBoxContainer.new()
		c.add_child(UIKit.label(a[0], 17, UIKit.DIM))
		var n := UIKit.number(28)
		n.text = a[1]
		c.add_child(n)
		h.add_child(c)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var on := won and in_story
	var b := UIKit.button("CONTINUE" if on else "RESTART", true)
	b.pressed.connect(func() -> void: (next if on else restart).emit())
	row.add_child(b)
	var mb := UIKit.button("MENU")
	mb.pressed.connect(func() -> void: to_menu.emit())
	row.add_child(mb)
	_focus(b)
