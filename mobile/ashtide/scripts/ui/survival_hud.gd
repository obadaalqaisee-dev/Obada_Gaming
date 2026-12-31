class_name SurvivalHud
extends Control
## Overlay of the survival mode: everyone's money and state, what can be done here and what it costs, the wounded, and
## the generator. It reads the match and never changes it.

var m: SurvivalMatch
var ink: ArenaHud                  ## shared text drawing
var _pops: Array[Dictionary] = []
var _no := ""
var _no_t := 0.0
var _note := ""
var _note_col := UIKit.GOOD
var _note_t := 0.0
var _place := ""                  ## where the player is, and how long its name still shows large
var _place_t := 0.0
var _entered := ""                ## the name being entered; it counts once somebody has stayed a moment
var _entered_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func bind(world: SurvivalMatch) -> void:
	m = world
	visible = m != null
	_pops.clear()
	_no_t = 0.0
	_note_t = 0.0
	_place = ""
	_place_t = 0.0
	if m == null:
		return
	m.cash_changed.connect(func(who: Player, _now: int, by: int) -> void:
		if who != m.player:
			return
		if not _pops.is_empty() and _pops[0].t > 1.1 and signi(_pops[0].n) == signi(by) and by < 50:
			_pops[0].n += by                       # small amounts in a row add up instead of piling up
			_pops[0].t = 1.6
		else:
			_pops.push_front({"n": by, "t": 1.6})
			_pops.resize(mini(_pops.size(), 4)))
	m.refused.connect(func(who: Player, key: String) -> void:
		if who == m.player:
			_no = tr(key)
			_no_t = 1.6)
	m.zone_opened.connect(func(i: int) -> void: _say(tr("ZONE_OPEN_%d" % i), UIKit.EMBER, 3.5))
	m.tended.connect(func(medic: Player, patient: Player, ok: bool) -> void:
		if medic != m.player and patient != m.player:
			return
		_say(tr("TEND_OK" if ok else "TEND_NO"), UIKit.GOOD if ok else UIKit.BAD, 1.8))
	m.seat_changed.connect(func(who: Player, gone: bool) -> void: _say("%s %s" % [tr("LEFT_BOT" if gone else "SEAT_BACK"), tr(m.name_of(who))], UIKit.PALE if gone else UIKit.GOOD, 3.0))
	m.lost.connect(func(who: Player) -> void: _say("%s %s" % [tr("LOST"), tr(m.name_of(who))] if who != m.player else tr("LOST_YOU"), UIKit.BAD, 3.0))


func _say(t: String, col: Color, time: float) -> void:
	_note = t
	_note_col = col
	_note_t = time


func _process(delta: float) -> void:
	if m == null or not is_instance_valid(m):
		return
	for p in _pops:
		p.t -= delta
	_pops = _pops.filter(func(p: Dictionary) -> bool: return p.t > 0.0)
	_no_t -= delta
	_note_t -= delta
	_place_t -= delta
	var here := Terminal.place_key(m.player.global_position)
	if here != _entered:
		_entered = here
		_entered_t = 0.7
	_entered_t -= delta
	if _entered_t <= 0.0 and here != _place:
		_place = here
		_place_t = 2.6
	queue_redraw()


func _text(at: Vector2, t: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	ink._ink(self, at, t, px, col, align)


## Figures and a dollar sign always run left to right, also inside Arabic.
static func money(n: int) -> String:
	return "\u2066%s$\u2069" % Hud._group(n)


func _draw() -> void:
	if m == null or not is_instance_valid(m) or m.phase == Match.Phase.OVER or not m.player.control:
		return
	var s := UIKit.safe_insets(self)
	var c := size * 0.5
	var me := m.player
	_money(Vector2(s.x + 34, 84 + s.y))
	_crew(Vector2(s.x + 34, 106 + s.y))
	if _place != "":                              # large for a moment on the way in; the small map always has it
		if _place_t > 0.0 and _note_t <= 0.0 and m.phase != Match.Phase.INTRO:
			_text(Vector2(c.x, 176 + s.y), tr(_place), 34, Color(UIKit.PALE, minf(1.0, _place_t * 1.6)))
	_marks(c)
	if m.power_begun and not m.map.powered:
		var by := Vector2(c.x, 122 + s.y)
		_text(by, "%s  %d%%" % [tr("M_STAY"), int(m.power * 100)], 19, UIKit.PALE)
		_bar(by + Vector2(0, 16), m.power, UIKit.EMBER)
	if m is DefenseMatch:
		_generator(m as DefenseMatch, Vector2(c.x, 116 + s.y))
	if m is MissionMatch:
		_mission(m as MissionMatch, Vector2(c.x, 116 + s.y))
	if _note_t > 0.0:
		_text(Vector2(c.x, 176 + s.y), _note, 27, Color(_note_col, minf(1.0, _note_t * 2.0)))
	if m.waiting:
		_text(Vector2(c.x, size.y * 0.36), tr("WAIT_LOAD"), 26, UIKit.PALE)
	if me.swimming and me.in_water > Player.COLD_AFTER - 8.0:
		_text(Vector2(c.x, size.y * 0.44), tr("COLD"), 22, UIKit.BAD if me.in_water > Player.COLD_AFTER else UIKit.PALE)
	if m.bleed.has(me):
		_fallen(c)
	elif m.out.has(me):
		draw_rect(Rect2(0, size.y - 190, size.x, 90), Color(0.01, 0.015, 0.025, 0.55))
		_text(Vector2(c.x, size.y - 160), tr("OUT_YOU"), 25, UIKit.PALE)
		_text(Vector2(c.x, size.y - 126), tr("OUT_STAGE" if m is MissionMatch and m.stage < MissionRules.ESCAPE else ("OUT_BACK" if not m.calling and m is not MissionMatch else "OUT_TUG")), 18, UIKit.DIM)
	elif me.alive:
		_kit(Vector2(c.x + 190, size.y - 50 - s.w * 0.5))
		_offer(Vector2(c.x, size.y * 0.66))


func _money(at: Vector2) -> void:
	var f := UIKit.figures(800)
	var t := Hud._group((m.wallets[m.player] as Wallet).cash) + "$"
	draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, 7, Color(0, 0, 0, 0.6))
	draw_string(f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(1.0, 0.84, 0.36))
	var x := at.x + f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 16
	for i in _pops.size():
		var p := _pops[i]
		var col := UIKit.GOOD if p.n > 0 else UIKit.BAD
		draw_string_outline(f, Vector2(x + i * 72, at.y - 2), "\u2066%+d\u2069" % p.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.5 * minf(1.0, p.t)))
		draw_string(f, Vector2(x + i * 72, at.y - 2), "\u2066%+d\u2069" % p.n, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(col, minf(1.0, p.t)))


func _crew(at: Vector2) -> void:
	var y := at.y
	for p in m.people:
		if p == m.player:
			continue
		var down: bool = m.bleed.has(p)
		var gone: bool = m.out.has(p)
		_text(Vector2(at.x, y), tr(m.name_of(p)), 16, UIKit.DIM if gone else (UIKit.BAD if down else UIKit.PALE), HORIZONTAL_ALIGNMENT_LEFT)
		var r := Rect2(at.x + 66, y - 3, 88, 6)
		draw_rect(r, Color(0, 0, 0, 0.6))
		var k: float = 0.0 if gone else (float(m.bleed[p]) / float(m.bleed_full[p]) if down else p.health / p.max_health)
		draw_rect(Rect2(r.position, Vector2(88 * clampf(k, 0, 1), 6)), UIKit.BAD if down else UIKit.GOOD)
		var t := "%d$" % (m.wallets[p] as Wallet).cash
		draw_string(UIKit.figures(), Vector2(at.x + 162, y + 5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.84, 0.36, 0.45 if gone else 0.9))
		y += 25


## The generator: how full the batteries are, how it is doing, and where it is while it is being hit.
func _generator(d: DefenseMatch, at: Vector2) -> void:
	var k := d.post.share()
	var hot := d.post.quiet < 1.2 and fmod(d.post.quiet, 0.3) < 0.15
	var col := UIKit.BAD if k < 0.35 or hot else Color(0.45, 0.85, 1.0)
	_text(at + Vector2(0, 2), "%s  \u2066%d%%\u2069     %s  \u2066%d%%\u2069" % [tr("DF_CHARGE"), int(d.charge() * 100.0), tr("DF_POST"), ceili(k * 100.0)], 17, UIKit.PALE)
	_bar(at + Vector2(0, 16), d.charge(), UIKit.GOOD, 320)
	_bar(at + Vector2(0, 29), k, col, 320)
	if d.mending.has(d.player):
		_text(Vector2(size.x * 0.5, size.y * 0.76), "%s  \u2066%d%%\u2069" % [tr("MENDING"), ceili(k * 100.0)], 18, UIKit.GOOD)
	var cam := get_viewport().get_camera_3d()
	if cam == null or d.post.quiet > 2.5 or d.player.global_position.distance_to(d.post.global_position) < 4.0:
		return
	var top := d.post.global_position + Vector3.UP * 1.7
	var q := cam.unproject_position(top)
	if cam.is_position_behind(top):
		q = Vector2(size.x - q.x, size.y)
	q = q.clamp(Vector2(230, 200), Vector2(size.x - 130, size.y * 0.52))
	draw_circle(q, 24, Color(0.02, 0.03, 0.045, 0.85), true, -1, true)
	draw_arc(q, 22, -PI * 0.5, -PI * 0.5 + TAU * k, 36, col, 4.0, true)
	draw_colored_polygon(PackedVector2Array([q + Vector2(3, -13), q + Vector2(-8, 2), q + Vector2(-1, 2), q + Vector2(-3, 13), q + Vector2(8, -2), q + Vector2(1, -2)]), UIKit.PALE)


## The mission: what is done of this stage, what is in your arms, and marks on what matters.
func _mission(d: MissionMatch, at: Vector2) -> void:
	match d.stage:
		MissionRules.FUEL:
			for i in d.cans.size():
				var r := Rect2(at.x + (i - d.cans.size() * 0.5) * 32.0 + 4, at.y - 4, 24, 14)
				draw_rect(r.grow(2), Color(0, 0, 0, 0.6))
				draw_rect(r, Color(1.0, 0.36, 0.20) if i < d.poured else Color(1, 1, 1, 0.16))
		MissionRules.SAFE:
			_text(at + Vector2(0, 2), "%s  \u2066%d%%\u2069" % [tr("SAFE"), int(d.crack * 100.0)], 17, UIKit.PALE)
			_bar(at + Vector2(0, 16), d.crack, UIKit.GOOD, 320)
		MissionRules.ESCAPE:
			var late := d.phase == Match.Phase.BOARDING
			_text(at + Vector2(0, 2), "%s  \u2066%s\u2069" % [tr("TUG_GOES" if late else "TUG_COMES"), ArenaHud.clock(d.boarding_left if late else d.tug_left)], 19, UIKit.BAD if late and d.boarding_left < 25.0 else UIKit.PALE)
	var has := d.load_of(m.player)
	if has:
		_text(Vector2(size.x * 0.5 - 200, size.y - 50), tr("CARRY_" + has.kind), 18, has.color())
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for k: Array in d.marks():
		var q := cam.unproject_position(k[0])
		if cam.is_position_behind(k[0]):
			q = Vector2(size.x - q.x, size.y)
		q = q.clamp(Vector2(230, 200), Vector2(size.x - 130, size.y * 0.52))
		var far := int((k[0] as Vector3).distance_to(m.player.global_position))
		if far < 2:
			continue
		draw_circle(q, 19, Color(0.02, 0.03, 0.045, 0.8), true, -1, true)
		draw_arc(q, 18, 0, TAU, 32, k[1], 3.0, true)
		_sign(q, k[2], k[1])
		draw_string(UIKit.figures(), q + Vector2(-40, 36), "%d m" % far, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, UIKit.PALE)


func _sign(q: Vector2, what: String, col: Color) -> void:
	match what:
		"fuel":
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, -10), q + Vector2(6, 1), q + Vector2(4, 8), q + Vector2(-4, 8), q + Vector2(-6, 1)]), col)
		"case":
			draw_rect(Rect2(q - Vector2(2.5, 8), Vector2(5, 16)), col)
			draw_rect(Rect2(q - Vector2(8, 2.5), Vector2(16, 5)), col)
		"power":
			draw_colored_polygon(PackedVector2Array([q + Vector2(2, -10), q + Vector2(-6, 2), q + Vector2(-1, 2), q + Vector2(-2, 10), q + Vector2(6, -2), q + Vector2(1, -2)]), col)
		"safe":
			draw_rect(Rect2(q - Vector2(8, 8), Vector2(16, 16)), col, false, 2.5)
			draw_circle(q, 3.0, col)
		_:
			draw_colored_polygon(PackedVector2Array([q + Vector2(0, 9), q + Vector2(8, -1), q + Vector2(3, -1), q + Vector2(3, -9), q + Vector2(-3, -9), q + Vector2(-3, -1), q + Vector2(-8, -1)]), col)


## Bandages in the pocket.
func _kit(at: Vector2) -> void:
	for i in SurvivalRules.MOST_BANDAGES:
		var o := at + Vector2(i * 27, 0)
		var on := i < m.player.bandages
		draw_rect(Rect2(o - Vector2(10, 10), Vector2(20, 20)), Color(0, 0, 0, 0.5))
		var col := UIKit.GOOD if on else Color(1, 1, 1, 0.16)
		draw_rect(Rect2(o - Vector2(7, 2.2), Vector2(14, 4.4)), col)
		draw_rect(Rect2(o - Vector2(2.2, 7), Vector2(4.4, 14)), col)
	if m.patching.has(m.player):
		_text(at + Vector2(27, -34), tr("PATCHING"), 16, UIKit.GOOD)
		_bar(at + Vector2(27, -22), m.patching[m.player] / SurvivalRules.PATCH, UIKit.GOOD, 90)


## What a press would do here, its price, what you have, and for ammunition what the pouch holds before and after.
func _offer(at: Vector2) -> void:
	var o: Dictionary = m.player.offer
	if o.is_empty():
		return
	var title := tr(o.key)
	if o.has("gun"):
		title = tr("AMMO_FOR") % tr(o.gun.data.name_key)
	if o.cost > 0:
		title += "   " + money(o.cost)
	if Settings.desktop():
		title = "E   " + title if not Loc.rtl() else "\u200f" + title + "   (E)"
	var under := ""
	var col := UIKit.PALE
	if _no_t > 0.0:
		under = _no
		col = UIKit.BAD
	elif not o.ok and o.why != "":
		under = tr(o.why)
		col = UIKit.BAD
	elif o.has("swap"):
		under = tr("SWAPS") % tr(o.swap)
	elif o.has("gun"):
		pass
	elif o.kind == "mend":
		under = tr("MEND_COST") % [DefenseRules.MEND_COST, int(DefenseRules.MEND_STEP * 100.0 / DefenseRules.HEALTH + 0.5)]
	elif o.kind in ["tend", "crack"]:
		under = tr("HOLD_KEY" if Settings.desktop() else "HOLD_BTN")
	if o.has("gun"):
		var g: Arsenal.Slot = o.gun
		under = "%s  \u2066%d + %d\u2069" % [tr("AMMO_NOW"), g.rounds, g.reserve] + ("" if g.reserve >= g.data.reserve else "   %s \u2066%d\u2069" % [tr("AMMO_THEN"), g.data.reserve]) + ("   " + under if under != "" else "")
	var f := UIKit.font(700)
	var w := maxf(f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x, f.get_string_size(under, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x) + 56
	var h := 78.0 if under != "" else 50.0
	draw_rect(Rect2(at - Vector2(w * 0.5, 26), Vector2(w, h)), Color(0.02, 0.03, 0.04, 0.72))
	draw_rect(Rect2(at - Vector2(w * 0.5, 26), Vector2(w, 3)), UIKit.EMBER if o.ok else UIKit.BAD)
	_text(at, title, 25, UIKit.PALE if o.ok else UIKit.DIM)
	if under != "":
		_text(at + Vector2(0, 32), under, 17, col if col == UIKit.BAD else UIKit.DIM)
	if o.kind == "tend" and m.tending.has(m.player):
		_bar(at + Vector2(0, 60), m.lift.get(o.who, 0.0), UIKit.GOOD)


func _fallen(c: Vector2) -> void:
	var me := m.player
	var helped: bool = m.tending.values().has(me)
	draw_rect(Rect2(0, c.y + 60, size.x, 128), Color(0.01, 0.015, 0.025, 0.6))
	_text(Vector2(c.x, c.y + 86), tr("BEING_TENDED") if helped else tr("DOWN_YOU_S"), 26, UIKit.GOOD if helped else UIKit.PALE)
	if helped:
		_bar(Vector2(c.x, c.y + 116), m.lift[me], UIKit.GOOD)
	else:
		_bar(Vector2(c.x, c.y + 116), float(m.bleed[me]) / float(m.bleed_full[me]), UIKit.BAD)
		_text(Vector2(c.x, c.y + 150), "%s  %d" % [tr("BLEEDING"), ceili(m.bleed[me])], 18, UIKit.BAD)
		_text(Vector2(c.x, c.y + 174), tr("DO_CALL"), 16, UIKit.EMBER)


## Places on the screen: the wounded, and names over friends.
func _marks(c: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for p in m.people:
		if p == m.player or m.out.has(p):
			continue
		var top := p.global_position + Vector3.UP * (2.1 if p.alive else 1.6)
		var behind := cam.is_position_behind(top)
		var q := cam.unproject_position(top)
		if m.bleed.has(p):
			if behind:
				q = Vector2(size.x - q.x, size.y)
			q = q.clamp(Vector2(230, 190), Vector2(size.x - 130, size.y * 0.52))
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
			draw_circle(q, 27 + pulse * 4.0, Color(UIKit.BAD, 0.22), true, -1, true)
			draw_circle(q, 24, Color(0.02, 0.03, 0.045, 0.85), true, -1, true)
			draw_arc(q, 22, -PI * 0.5, -PI * 0.5 + TAU * float(m.bleed[p]) / float(m.bleed_full[p]), 36, UIKit.BAD, 4.0, true)
			draw_rect(Rect2(q - Vector2(3, 11), Vector2(6, 22)), UIKit.PALE)
			draw_rect(Rect2(q - Vector2(11, 3), Vector2(22, 6)), UIKit.PALE)
			_text(q + Vector2(0, 38), "%s  \u2066%d m\u2069" % [tr(m.name_of(p)), int(p.global_position.distance_to(m.player.global_position))], 16, UIKit.PALE)
		elif not behind and Rect2(Vector2.ZERO, size).has_point(q) and cam.global_position.distance_to(top) > 1.0:
			draw_colored_polygon(PackedVector2Array([q + Vector2(-6, -6), q + Vector2(6, -6), q + Vector2(0, 2)]), Color(UIKit.GOOD, 0.85))


func _bar(at: Vector2, k: float, col: Color, wide := 260.0) -> void:
	draw_rect(Rect2(at.x - wide * 0.5, at.y, wide, 10), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(at.x - wide * 0.5, at.y, wide * clampf(k, 0, 1), 10), col)
