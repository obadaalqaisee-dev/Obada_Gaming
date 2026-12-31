class_name Hud
extends Control
## In-match overlay: health, ammo, wave, crosshair, threats, subtitles and toasts.

signal pause_requested

var m: GameWorld
var night: Match            ## null while a room match is on
var arena: ArenaHud
var crew: SurvivalHud
var siege: SurvivalMatch    ## null outside survival
var controls: TouchControls
var _health := 1.0
var _ghost := 1.0
var _hit := 0.0
var _hit_head := false
var _hit_kill := false
var _hurts: Array = []
var _boss: Ashen
var _vig: ColorRect
var _l := {}
var _sub: PanelContainer
var _map: MiniMap
var _job: PanelContainer           ## the mission, under the map
var _job_t: Label
var _voice: AudioStreamPlayer      ## radio and shouted lines
var _pause: Button
var _said := 0
var _rest := false
var _center_tw: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UIKit.theme()
	layout_direction = Control.LAYOUT_DIRECTION_LTR
	_vig = ColorRect.new()
	_vig.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_vig.mouse_filter = MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/vignette.gdshader")
	sm.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
	_vig.material = sm
	add_child(_vig)
	arena = ArenaHud.new()
	arena.visible = false
	add_child(arena)
	crew = SurvivalHud.new()
	crew.ink = arena
	crew.visible = false
	add_child(crew)
	_map = MiniMap.new()
	add_child(_map)
	_job = PanelContainer.new()
	_job.mouse_filter = MOUSE_FILTER_IGNORE
	_job.add_theme_stylebox_override("panel", UIKit.box(Color(0.10, 0.05, 0.02, 0.80), 6, UIKit.EMBER, 1, 8))
	_job_t = UIKit.label("", 17, UIKit.PALE, 700)
	_job.add_child(_job_t)
	add_child(_job)
	controls = TouchControls.new()
	add_child(controls)
	_l.weapon = _put(UIKit.label("", 19, UIKit.DIM))
	_l.ammo = _put(UIKit.number(44))
	_l.reserve = _put(UIKit.number(20, UIKit.DIM))
	_l.wave = _put(UIKit.label("", 22, UIKit.PALE, 700))
	_l.left = _put(UIKit.label("", 18, UIKit.EMBER, 700))
	_l.obj = _put(UIKit.label("", 18, UIKit.DIM))
	_l.big = _put(UIKit.label("", 58, UIKit.PALE, 900))
	_l.small = _put(UIKit.label("", 24, UIKit.EMBER, 700))
	_l.toast = _put(UIKit.label("", 24, UIKit.GOOD, 700))
	_l.hint = _put(UIKit.label("", 22, UIKit.EMBER, 700))
	_l.hp = _put(UIKit.number(20))
	_l.score = _put(UIKit.number(22, UIKit.PALE, HORIZONTAL_ALIGNMENT_LEFT))
	_l.fps = _put(UIKit.number(14, UIKit.DIM, HORIZONTAL_ALIGNMENT_LEFT))
	_l.boss = _put(UIKit.label("", 20, UIKit.PALE, 700))
	for k: String in ["big", "small", "toast", "hint", "boss"]:
		_l[k].modulate.a = 0.0
	_sub = PanelContainer.new()
	_sub.mouse_filter = MOUSE_FILTER_IGNORE
	_sub.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.03, 0.04, 0.66), 8, Color.TRANSPARENT, 0, 14))
	var hb := HBoxContainer.new()
	hb.mouse_filter = MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 12)
	_l.who = UIKit.label("NORA", 21, UIKit.EMBER, 800)
	_l.line = UIKit.label("", 21)
	hb.add_child(_l.who)
	hb.add_child(_l.line)
	_sub.add_child(hb)
	_sub.modulate.a = 0.0
	add_child(_sub)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"Effects"
	add_child(_voice)
	_pause = Button.new()
	_pause.custom_minimum_size = Vector2(58, 58)
	_pause.focus_mode = Control.FOCUS_NONE
	_pause.pressed.connect(func() -> void: pause_requested.emit())
	_pause.draw.connect(func() -> void:
		for x: float in [21.0, 32.0]:
			_pause.draw_rect(Rect2(x, 18, 6, 22), UIKit.PALE))
	add_child(_pause)


func _put(l: Label) -> Label:
	add_child(l)
	return l


## The world is about to go away.
func release() -> void:
	m = null
	night = null
	siege = null
	crew.bind(null)
	_map.bind(null)
	arena.release()
	controls.player = null
	visible = false


func bind(mm: GameWorld) -> void:
	m = mm
	night = mm as Match
	siege = mm as SurvivalMatch
	crew.bind(siege)
	arena.visible = night == null
	if night == null:
		arena.bind(mm as ArenaMatch)
	_boss = null
	_hurts.clear()
	controls.player = m.player
	controls.input = m.player.input
	controls.reset()
	_health = 1.0
	_ghost = 1.0
	var p := m.player
	p.health_changed.connect(func(v: float, mx: float) -> void: _health = v / mx)
	p.hurt_from.connect(func(d: Vector3) -> void: _hurts.append([d, 1.0]))
	p.hit_confirmed.connect(_on_hit)
	p.arsenal.ammo_changed.connect(_ammo)
	if night:
		night.wave_started.connect(func(i: int, final: bool) -> void:
			_rest = false
			_l.left.text = ""
			_l.wave.text = siege.title_of(i) if siege else "%s %d / %d" % [tr("WAVE"), i + 1, night.plan.size()]
			banner(tr("FINAL_WAVE") if final else (tr("STAGE_%d" % i) if siege is MissionMatch else "%s %d" % [tr("WAVE"), i + 1]), "", 2.6))
		night.wave_cleared.connect(func(_r: float) -> void:
			_rest = true
			if night.wave >= 0:
				banner(tr("WAVE_CLEAR"), "", 1.5))
		night.remaining_changed.connect(func(n: int) -> void:
			if siege and not siege.counts_left():
				if not _rest:
					_l.left.text = ""
				return
			if not _rest:
				_l.left.text = "%s  %d" % [tr("REMAINING"), n] if n > 0 else "")
		night.boss_spawned.connect(func(a: Ashen) -> void: _boss = a)
		night.bark.connect(func(key: String, hero: String) -> void:
			if siege == null:
				subtitle(key, 2.0, Heroes.name_key(hero))
			elif not _voice.playing:             # the match placed the voice in the world; only the words are shown
				subtitle(key, 1.8, hero))
	m.say.connect(subtitle)
	m.order.connect(func(k: String, who: String) -> void: subtitle(k, 3.0, who))
	m.mission.connect(_on_mission)
	_map.bind(m)
	_job.visible = false
	m.objective.connect(func(k: String) -> void: _l.obj.text = tr(k))
	m.toast.connect(toast)
	_l.wave.text = tr(siege.title_key() if siege else "TITLE") if night else ""
	_l.left.text = ""
	_l.obj.text = ""
	_ammo()


func _ammo() -> void:
	var s := m.player.arsenal.current()
	_l.weapon.text = tr(s.data.name_key)
	_l.ammo.text = str(s.rounds)
	_l.reserve.text = "/ ∞" if s.data.infinite_reserve else "/ %d" % s.reserve
	_l.ammo.add_theme_color_override("font_color", UIKit.BAD if s.rounds <= s.data.magazine * 0.2 else UIKit.PALE)


func _on_hit(head: bool, killed: bool) -> void:
	_hit = 1.0
	_hit_head = head
	_hit_kill = killed
	Sfx.play(&"headshot" if head else &"hitmark", -5.0 if killed else -9.0, 0.8 if killed else 1.0)


## A new mission arrives with a sound and settles under the map.
func _on_mission(text: String) -> void:
	var fresh := not _job.visible or text.get_slice("  ", 0) != _job_t.text.get_slice("  ", 0)
	_job_t.text = text
	_job.visible = true
	_job.reset_size()
	if fresh:
		Sfx.play(&"confirm", -8.0)
		_job.modulate = Color(2.2, 1.7, 1.3)
		create_tween().tween_property(_job, "modulate", Color.WHITE, 1.4)


func banner(big: String, small: String, hold: float) -> void:
	_l.big.text = big
	_l.small.text = small
	if _center_tw:
		_center_tw.kill()
	_center_tw = create_tween()
	_center_tw.tween_property(_l.big, "modulate:a", 1.0, 0.35)
	_center_tw.parallel().tween_property(_l.small, "modulate:a", 1.0, 0.35)
	_center_tw.tween_interval(hold)
	_center_tw.tween_property(_l.big, "modulate:a", 0.0, 0.6)
	_center_tw.parallel().tween_property(_l.small, "modulate:a", 0.0, 0.6)


func subtitle(key: String, seconds: float, who := "NORA") -> void:
	_said += 1
	var id := _said
	_l.who.text = tr(who) + ":"
	var voiced := key + ("_" + m.player.look if who == Heroes.name_key(m.player.look) else ("_" + night.partner.look if night and night.partner and key.begins_with("BK") else ""))
	if who == "NORA" and key in ["C_HURT", "C_AMMO"]:
		voiced += "_NORA"
	var v := Sfx.voice(voiced)
	if who in ["NORA", "COMMANDER"] and not Settings.radio_voice or siege and who != "NORA":
		v = null
	if v:
		_voice.stream = v
		_voice.play()
		seconds = maxf(seconds, v.get_length())
	_l.line.text = tr(key).replace("{hero}", tr(Heroes.name_key(m.player.look)))
	(_sub.get_child(0) as HBoxContainer).layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.rtl() else Control.LAYOUT_DIRECTION_LTR
	_sub.reset_size()
	create_tween().tween_property(_sub, "modulate:a", 1.0, 0.25)
	await get_tree().create_timer(seconds, false).timeout
	if id == _said and is_inside_tree():
		create_tween().tween_property(_sub, "modulate:a", 0.0, 0.4)


func toast(key: String) -> void:
	_l.toast.text = "+ " + tr(key) if key != "PICK_SHOTGUN" else tr(key)
	_l.toast.modulate.a = 1.0
	create_tween().tween_property(_l.toast, "modulate:a", 0.0, 0.7).set_delay(1.4)


func _place(l: Label, center: Vector2, w := 700.0) -> void:
	var h := l.get_minimum_size().y
	l.size = Vector2(w, h)
	l.position = center - Vector2(w, h) * 0.5


func _process(delta: float) -> void:
	if m == null or not is_instance_valid(m):
		return
	var s := UIKit.safe_insets(self)
	var c := size * 0.5
	_ghost = move_toward(_ghost, _health, delta * (0.35 if _ghost > _health else 3.0))
	_hit = maxf(0.0, _hit - delta * 4.5)
	for h: Array in _hurts:
		h[1] -= delta * 0.9
	_hurts = _hurts.filter(func(h: Array) -> bool: return h[1] > 0.0)
	var hurt := clampf(1.0 - _health / 0.55, 0.0, 1.0) * 0.75
	if not _hurts.is_empty():
		hurt = maxf(hurt, float(_hurts[-1][1]) * 0.8)
	(_vig.material as ShaderMaterial).set_shader_parameter("hurt", hurt * (0.4 if night == null and not m.player.alive else 1.0) if m.player.control or not m.player.alive else 0.0)
	var playing := m.player.control
	for k: String in ["weapon", "ammo", "reserve", "hp"]:
		_l[k].visible = playing and m.player.alive
	for k: String in ["wave", "left", "obj", "score"]:
		_l[k].visible = playing and night != null and not (siege and k == "score")
	_pause.visible = (playing or (night == null and visible)) and controls.visible_touch      # Esc and Start do this on a PC
	_pause.position = Vector2(size.x - s.z - 78, 18 + s.y)
	var ac := Vector2(c.x, size.y - 58 - s.w * 0.5)
	_place(_l.ammo, ac + Vector2(-46, 0), 200)
	_place(_l.reserve, ac + Vector2(52, 6), 200)
	_place(_l.weapon, ac + Vector2(0, -42), 400)
	_place(_l.wave, Vector2(c.x, 32 + s.y))
	_place(_l.left, Vector2(c.x, 62 + s.y))
	_place(_l.obj, Vector2(c.x, 90 + s.y))
	var show: bool = m.player.control or not m.player.alive
	_map.visible = show
	_map.position = Vector2(s.x + 34, s.y + 186)
	_job.position = _map.position + Vector2(0, MiniMap.SIDE + 6)
	if not show:
		_job.visible = false
	_place(_l.big, Vector2(c.x, size.y * 0.26), 1200)
	_place(_l.small, Vector2(c.x, size.y * 0.26 + 60), 900)
	_place(_l.toast, Vector2(c.x, size.y * 0.63))
	_place(_l.hint, Vector2(c.x, size.y * 0.57))
	_place(_l.hp, Vector2(s.x + 330, 45 + s.y), 100)
	_l.score.position = Vector2(s.x + 34, 64 + s.y)
	_l.score.text = _group(night.score) if night else ""
	_l.hp.text = str(ceili(_health * m.player.max_health))
	_l.fps.visible = Settings.show_fps
	_l.fps.position = Vector2(s.x + 34, 96 + s.y)
	if Settings.show_fps:
		var px := int(round(Settings.native_height() * get_viewport().scaling_3d_scale))
		_l.fps.text = "%d FPS   %dp" % [Engine.get_frames_per_second(), px]
	_sub.position = Vector2(c.x - _sub.size.x * 0.5, size.y - 168 - s.w)
	var slot := m.player.arsenal.current()
	var need := m.player.alive and slot.rounds == 0 and m.player.arsenal.reloading <= 0.0 and playing
	_l.hint.text = tr("NO_AMMO") if slot.reserve <= 0 and not slot.data.infinite_reserve else tr("RELOAD_HINT" if controls.visible_touch else "RELOAD_HINT_PC")
	_l.hint.modulate.a = (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.01)) if need else 0.0
	if night and night.phase == Match.Phase.REST and night.wave >= -1 and not night._awaiting_perk:
		_l.left.text = "%s  %d" % [tr("NEXT_IN"), ceili(night.rest_left)]
	var boss_on := _boss != null and is_instance_valid(_boss) and _boss.state != Ashen.DEAD
	_l.boss.modulate.a = 1.0 if boss_on and playing else 0.0
	_l.boss.text = tr(_boss.data.name_key) if boss_on else ""
	_place(_l.boss, Vector2(c.x, 124 + s.y))
	queue_redraw()


static func _group(n: int) -> String:
	var t := str(n)
	var out := ""
	for i in t.length():
		if i > 0 and (t.length() - i) % 3 == 0:
			out += ","
		out += t[i]
	return out


func _draw() -> void:
	if m == null or not is_instance_valid(m) or not m.player.control:
		return
	var s := UIKit.safe_insets(self)
	if night and night.partner:
		_draw_friend(s)
	if m.player.alive and is_instance_valid(m.player.near_drop):
		var full: bool = m.player.arsenal.slots.size() >= Arsenal.ROOM
		arena._ink(self, Vector2(size.x * 0.5, size.y * 0.69), "%s %s%s" % [tr("SWAP_FOR" if full else "TAKE"), tr(m.player.near_drop.data.name_key), "" if controls.visible_touch else "   (E)"], 23, UIKit.EMBER)
	if not m.player.alive:
		return
	var c := size * 0.5
	# health bar with a slanted end
	var o := Vector2(s.x + 34, 34 + s.y)
	var w := 250.0
	var bar := func(k0: float, k1: float, col: Color) -> void:
		if k1 - k0 > 0.002:
			draw_colored_polygon(PackedVector2Array([o + Vector2(w * k0 + 8, 0), o + Vector2(w * k1 + 8, 0), o + Vector2(w * k1, 20), o + Vector2(w * k0, 20)]), col)
	bar.call(0.0, 1.0, Color(0, 0, 0, 0.55))
	bar.call(0.0, clampf(_ghost, 0, 1), Color(1, 0.75, 0.5, 0.65))
	bar.call(0.0, clampf(_health, 0, 1), UIKit.BAD if _health < 0.3 else Color(0.90, 0.92, 0.93))
	# crosshair
	var p := m.player
	var moving := clampf(Vector2(p.velocity.x, p.velocity.z).length() / 4.0, 0.0, 1.0)
	var px := tan(p.arsenal.spread(p.input.aim, moving)) / tan(deg_to_rad(p.camera.fov * 0.5)) * size.y * 0.5
	var gap := clampf(px, 7.0, 90.0)
	var col := UIKit.BAD if m.is_on_target else Color(1, 1, 1, 0.9)
	for i in 4:
		var d := Vector2.from_angle(i * PI * 0.5)
		draw_line(c + d * gap, c + d * (gap + 11.0), Color(0, 0, 0, 0.5), 5.0)
		draw_line(c + d * gap, c + d * (gap + 11.0), col, 2.5)
	draw_circle(c, 2.0, col)
	if _hit > 0.0:
		var hc := UIKit.BAD if _hit_kill else (UIKit.EMBER if _hit_head else Color.WHITE)
		hc.a = _hit
		var r0 := 9.0 + (1.0 - _hit) * 8.0
		for i in 4:
			var d := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
			draw_line(c + d * r0, c + d * (r0 + (16.0 if _hit_kill else 11.0)), hc, 3.5 if _hit_kill else 2.5, true)
	# damage direction and off-screen threats
	var inv := Basis(Vector3.UP, p.yaw).inverse()
	for h: Array in _hurts:
		var v := inv * (h[0] as Vector3)
		var ang := atan2(v.z, v.x)
		draw_arc(c, 150, ang - 0.32, ang + 0.32, 20, Color(1, 0.12, 0.05, h[1] * 0.85), 9.0, true)
	for a: Ashen in (night.alive if night else [] as Array[Ashen]):
		var v := inv * (a.global_position - p.global_position)
		var dist := v.length()
		if dist < 11.0 and v.z > -dist * 0.55:
			var ang := atan2(v.z, v.x)
			var tip := c + Vector2.from_angle(ang) * 205.0
			var n := Vector2.from_angle(ang)
			var al := clampf(1.2 - dist / 11.0, 0.15, 0.9)
			draw_colored_polygon(PackedVector2Array([tip + n * 15.0, tip + n.orthogonal() * 10.0, tip - n.orthogonal() * 10.0]), Color(UIKit.EMBER, al))
	if _boss != null and is_instance_valid(_boss) and _boss.state != Ashen.DEAD:
		var k := clampf(_boss.health / _boss.full_health, 0.0, 1.0)
		var r := Rect2(c.x - 190, 142 + s.y, 380, 9)
		draw_rect(r, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position, Vector2(380 * k, 9)), UIKit.EMBER)
	if night and night.phase == Match.Phase.BOARDING:
		_marker(m.harbor.zone.global_position + Vector3.UP * 1.6, c)


func _marker(w: Vector3, c: Vector2) -> void:
	var cam := m.player.camera
	var q := cam.unproject_position(w)
	if cam.is_position_behind(w):
		q = c - (q - c)
		q.y = size.y
	q = q.clamp(Vector2(90, 150), size - Vector2(90, 150))
	draw_colored_polygon(PackedVector2Array([q + Vector2(0, -13), q + Vector2(13, 0), q + Vector2(0, 13), q + Vector2(-13, 0)]), UIKit.GOOD)
	var d := "%d m" % int(m.player.global_position.distance_to(w))
	draw_string(UIKit.figures(), q + Vector2(-40, 36), d, HORIZONTAL_ALIGNMENT_CENTER, 80, 17, UIKit.GOOD)


## The friend: his health under yours, a name over him, and what to do when either of you is down.
func _draw_friend(s: Vector4) -> void:
	var f := night.partner
	var o := Vector2(s.x + 34, 104 + s.y)
	var col := ArenaMatch.COLORS[0 if f.look == "faris" else 1]
	draw_rect(Rect2(o + Vector2(0, 20), Vector2(150, 7)), Color(0, 0, 0, 0.6))
	if f.alive:
		draw_rect(Rect2(o + Vector2(0, 20), Vector2(150 * clampf(f.health / f.max_health, 0, 1), 7)), col)
	arena._ink(self, o + Vector2(0, 7), tr(Heroes.name_key(f.look)), 17, UIKit.PALE if f.alive else UIKit.BAD, HORIZONTAL_ALIGNMENT_LEFT)
	var c := size * 0.5
	if not m.player.alive and night.bleed.has(m.player):
		draw_rect(Rect2(0, c.y + 40, size.x, 112), Color(0.01, 0.015, 0.025, 0.55))
		arena._ink(self, Vector2(c.x, c.y + 66), tr("LIFTING") if night.lift[m.player] > 0.02 else tr("DOWN_YOU"), 25, UIKit.PALE)
		_bar(Vector2(c.x, c.y + 104), night.lift[m.player], night.bleed[m.player] / Match.BLEED)
		return
	var cam := m.player.camera
	var top := f.global_position + Vector3.UP * (2.1 if f.alive else 0.7)
	var q := cam.unproject_position(top)
	if cam.is_position_behind(top):
		q = Vector2(size.x - q.x, size.y)
	var down: bool = night.bleed.has(f)
	if down:
		q = q.clamp(Vector2(110, 170), Vector2(size.x - 110, size.y * 0.46))
		draw_circle(q, 24, Color(0.02, 0.03, 0.045, 0.8), true, -1, true)
		draw_arc(q, 22, -PI * 0.5, -PI * 0.5 + TAU * float(night.bleed[f]) / Match.BLEED, 36, UIKit.BAD, 4.0, true)
		draw_rect(Rect2(q - Vector2(3, 11), Vector2(6, 22)), UIKit.PALE)
		draw_rect(Rect2(q - Vector2(11, 3), Vector2(22, 6)), UIKit.PALE)
		arena._ink(self, Vector2(c.x, 176 + s.y), tr("DOWN_HIM"), 22, UIKit.BAD)
		if night.lift[f] > 0.02:
			_bar(Vector2(c.x, 206 + s.y), night.lift[f], 0.0)
	elif f.alive and not cam.is_position_behind(top) and Rect2(Vector2.ZERO, size).has_point(q) and cam.global_position.distance_to(top) > 0.6:
		draw_colored_polygon(PackedVector2Array([q + Vector2(-6, -6), q + Vector2(6, -6), q + Vector2(0, 2)]), Color(col, 0.9))


func _bar(at: Vector2, k: float, left: float) -> void:
	draw_rect(Rect2(at.x - 130, at.y, 260, 10), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(at.x - 130, at.y, 260 * clampf(k if k > 0.02 else left, 0, 1), 10), UIKit.GOOD if k > 0.02 else UIKit.BAD)
