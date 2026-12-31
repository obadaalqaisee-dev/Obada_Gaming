class_name Menus
extends Control
## Title, settings, pause, perk choice and results. One screen is shown at a time.

signal play
signal resume
signal restart
signal to_menu
signal perk_chosen(id: String)
signal language_changed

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
	if dim > 0.0:
		var r := ColorRect.new()
		r.color = Color(0.01, 0.015, 0.025, dim)
		r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		r.mouse_filter = MOUSE_FILTER_IGNORE
		_screen.add_child(r)
	_screen.modulate.a = 0.0
	create_tween().tween_property(_screen, "modulate:a", 1.0, 0.25)
	return _screen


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
	var g := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.01, 0.015, 0.025, 0.94))
	gr.set_color(1, Color(0.01, 0.015, 0.025, 0.0))
	gt.gradient = gr
	gt.fill_from = Vector2(1, 0) if Loc.rtl() else Vector2(0, 0)
	gt.fill_to = Vector2(0.30, 0) if Loc.rtl() else Vector2(0.70, 0)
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
	var t := UIKit.label("TITLE", 104 if Loc.rtl() else 92, UIKit.PALE, 900, start)
	if not Loc.rtl():
		t.add_theme_font_override("font", UIKit.figures(900))
	v.add_child(t)
	v.add_child(UIKit.label("SUBTITLE", 24, UIKit.EMBER, 700, start))
	var sp := Control.new()
	sp.custom_minimum_size.y = 26
	v.add_child(sp)
	var b := UIKit.button("PLAY", true, 30)
	b.custom_minimum_size = Vector2(360, 76)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void: play.emit())
	v.add_child(b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var st := UIKit.button("SETTINGS", false, 22)
	st.custom_minimum_size = Vector2(174, 56)
	st.pressed.connect(func() -> void: settings(title))
	row.add_child(st)
	var lg := UIKit.button("English" if Loc.rtl() else "العربية", false, 22)
	lg.custom_minimum_size = Vector2(174, 56)
	lg.pressed.connect(func() -> void:
		Settings.language = "en" if Loc.rtl() else "ar"
		Settings.apply()
		Settings.save_file()
		language_changed.emit()
		title())
	row.add_child(lg)
	var sp2 := Control.new()
	sp2.custom_minimum_size.y = 12
	v.add_child(sp2)
	if Settings.best_score > 0:
		v.add_child(UIKit.label("%s   %s" % [tr("BEST"), Hud._group(Settings.best_score)], 20, UIKit.PALE, 600, start))
	if Settings.desktop():
		var q := UIKit.button("QUIT", false, 22)
		q.custom_minimum_size = Vector2(174, 56)
		q.pressed.connect(func() -> void: get_tree().quit())
		row.add_child(q)
		for k: String in ["HOWTO_PC", "HOWTO_PC2"]:
			v.add_child(UIKit.label(k, 17, UIKit.DIM, 500, start))
	else:
		v.add_child(UIKit.label("HOWTO", 16, UIKit.DIM, 500, start))
	_focus(b)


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
	var pc_ui := Settings.desktop()
	if pc_ui:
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
	if pc_ui:
		_choice(list, "S_FPS", [60, 120, 144, 240, 0], ["60", "120", "144", "240", "FPS_FREE"], "fps_cap")
		_choice(list, "S_VSYNC", [true, false], ["ON", "OFF"], "vsync")
	else:
		_choice(list, "S_FPS", [30, 60, 90, 120], ["30", "60", "90", "120"], "fps_cap")
	_choice(list, "S_ADAPT_PC" if pc_ui else "S_ADAPT", [true, false], ["ON", "OFF"], "adaptive")
	_slider(list, "S_BRIGHT", 0.6, 1.8, "brightness")
	_slider(list, "S_SENS", 0.3, 2.5, "sensitivity")
	_choice(list, "S_ASSIST", [true, false], ["ON", "OFF"], "aim_assist")
	_choice(list, "S_AUTO", [true, false], ["ON", "OFF"], "auto_fire")
	_choice(list, "S_INV", [true, false], ["ON", "OFF"], "invert_y")
	if not pc_ui:
		_choice(list, "S_VIB", [true, false], ["ON", "OFF"], "vibration")
	_slider(list, "S_MUSIC", 0.0, 1.0, "music")
	_slider(list, "S_SFX", 0.0, 1.0, "effects")
	_choice(list, "S_SHOWFPS", [true, false], ["ON", "OFF"], "show_fps")
	var b := UIKit.button("BACK", true)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void:
		Settings.save_file()
		_back.call())
	v.add_child(b)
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


# ------------------------------------------------------------ pause / perks / result
func pause() -> void:
	var v := _center(_open("pause", 0.66))
	v.add_child(UIKit.label("PAUSED", 46, UIKit.PALE, 900))
	for a: Array in [["RESUME", resume, true], ["SETTINGS", null, false], ["RESTART", restart, false], ["MENU", to_menu, false]]:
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
		for k: String in ["HOWTO_PC", "HOWTO_PC2"]:
			v.add_child(UIKit.label(k, 17, UIKit.DIM, 500))


func perk(ids: Array[String]) -> void:
	var v := _center(_open("perk", 0.45))
	v.add_child(UIKit.label("PERK_TITLE", 34, UIKit.PALE, 800))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	for i in ids.size():
		var id := ids[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(290, 230)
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


func result(won: bool, st: Dictionary) -> void:
	var v := _center(_open("result", 0.62))
	v.add_theme_constant_override("separation", 10)
	v.add_child(UIKit.label("WIN" if won else "LOSE", 64, UIKit.GOOD if won else UIKit.BAD, 900))
	v.add_child(UIKit.label("WIN_D" if won else "LOSE_D", 21, UIKit.DIM, 500))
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
	for a: Array in [["WAVE", "%d / %d" % [st.wave, Waves.LIST.size()]], ["KILLS", str(st.kills)], ["HEADSHOTS", str(st.headshots)],
			["ACCURACY", "%d%%" % int(st.accuracy * 100)], ["TIME", "%d:%02d" % [int(st.time) / 60, int(st.time) % 60]]]:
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
	var b := UIKit.button("RESTART", true)
	b.pressed.connect(func() -> void: restart.emit())
	row.add_child(b)
	var mb := UIKit.button("MENU")
	mb.pressed.connect(func() -> void: to_menu.emit())
	row.add_child(mb)
	_focus(b)
