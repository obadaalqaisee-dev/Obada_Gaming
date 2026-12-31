class_name ArenaHud
extends Control
## Room match overlay: scores and clock, zones, crew health, names, eliminations, countdown and respawn.
## Every number comes from the session snapshot. The arena is only asked where things are on screen.

const FEED_TIME := 5.0

var s: MatchSession
var w: ArenaMatch
var _feed: Array[Dictionary] = []
var _big := ""
var _big_t := 0.0
var _note := ""
var _note_col := UIKit.PALE
var _note_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func release() -> void:
	w = null
	s = null
	visible = false
	_feed.clear()


func bind(world: ArenaMatch) -> void:
	w = world
	s = world.session
	_feed.clear()
	_note_t = 0.0
	_big_t = 0.0
	w.feed.connect(func(k: RoomMember, v: RoomMember, head: bool) -> void:
		_feed.push_front({"k": k, "v": v, "head": head, "t": FEED_TIME})
		_feed.resize(mini(_feed.size(), 4)))
	w.countdown.connect(func(n: int) -> void:
		_big = str(n) if n > 0 else tr("GO")
		_big_t = 0.95)
	if not s.seat_lost.is_connected(_on_seat_lost):      # one room, many matches
		s.seat_lost.connect(_on_seat_lost)
	w.zone_event.connect(func(kind: String, point: int, team: int) -> void:
		var mine := team == w.player.team
		if kind == "lost" and not mine:
			return
		var key := "ZONE_LOST" if kind == "lost" else ("ZONE_WON" if mine else "ZONE_FOE")
		_note = "%s %s" % [tr(key), tr(w.map.point_keys[point])]
		_note_col = UIKit.GOOD if kind == "captured" and mine else UIKit.BAD
		_note_t = 2.4)


func _on_seat_lost(who: RoomMember) -> void:
	if w == null:
		return
	_note = "%s %s" % [tr("LEFT_DUEL" if w.mode.duel else "LEFT_BOT"), who.name_key]
	_note_col = UIKit.PALE
	_note_t = 3.0


func _process(delta: float) -> void:
	_big_t = maxf(0.0, _big_t - delta)
	_note_t = maxf(0.0, _note_t - delta)
	for f in _feed:
		f.t -= delta
	_feed = _feed.filter(func(f: Dictionary) -> bool: return f.t > 0.0)
	queue_redraw()


static func clock(t: float) -> String:
	var n := maxi(0, ceili(t))
	return "%d:%02d" % [n / 60, n % 60]


## The same text, drawn on another control.
func _ink(on: Control, at: Vector2, t: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var f := UIKit.font(700)
	var x := at.x - (f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 0.0)
	var y := at.y + (f.get_ascent(px) - f.get_descent(px)) * 0.5
	on.draw_string_outline(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0, 0, 0, 0.6 * col.a))
	on.draw_string(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


## Centred text with a dark halo; shapes Arabic correctly.
func _text(at: Vector2, t: String, px: int, col: Color, weight := 700, align := HORIZONTAL_ALIGNMENT_CENTER, figures := false) -> float:
	var f := UIKit.figures(weight) if figures else UIKit.font(weight)
	var wd := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := at.x - (wd * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else (wd if align == HORIZONTAL_ALIGNMENT_RIGHT else 0.0))
	var y := at.y + (f.get_ascent(px) - f.get_descent(px)) * 0.5
	draw_string_outline(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0, 0, 0, 0.6 * col.a))
	draw_string(f, Vector2(x, y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	return wd


func _draw() -> void:
	if w == null or not is_instance_valid(w) or s.state.is_empty() or w.phase == ArenaMatch.Phase.OVER:
		return
	var st := s.state
	var ins := UIKit.safe_insets(self)
	var c := size * 0.5
	var mine := w.player.team
	_scores(st, Vector2(c.x, 20 + ins.y), mine)
	if w.sync and w.phase == ArenaMatch.Phase.READY and _big_t <= 0.0:
		_text(Vector2(c.x, size.y * 0.36), tr("WAIT_LOAD"), 26, UIKit.PALE)
	_world_marks(st, mine)
	_crew(st, Vector2(ins.x + 34, 74 + ins.y), mine)
	_feed_list(Vector2(size.x - ins.z - 96, 34 + ins.y))
	if _note_t > 0.0:
		_text(Vector2(c.x, 200 + ins.y), _note, 25, Color(_note_col, minf(1.0, _note_t * 2.0)), 800)
	if _big_t > 0.0:
		# scaled, not resized: a new font size every frame would rebuild the glyph atlas
		var k := 0.8 + 0.4 * _big_t
		draw_set_transform(Vector2(c.x, size.y * 0.36), 0.0, Vector2(k, k))
		_text(Vector2.ZERO, _big, 96, Color(UIKit.PALE, minf(1.0, _big_t * 2.5)), 900)
		draw_set_transform(Vector2.ZERO)
	if not w.player.alive:
		_down(st, c)
	elif w.player.shield > 0.0 and w.phase == ArenaMatch.Phase.LIVE:
		_text(Vector2(c.x, size.y * 0.63), tr("SHIELDED"), 19, UIKit.GOOD)


## In a duel the two people's names say more than their crews'.
func _side_name(t: int) -> String:
	if w.mode.duel:
		for p in w.people:
			if p.team == t:
				return tr(p.member.name_key)
	return tr("TEAM_%d" % t)


func _scores(st: Dictionary, o: Vector2, mine: int) -> void:
	var lim := float(st.limit)
	var bw := 190.0
	draw_rect(Rect2(o.x - 54, o.y - 6, 108, 44), UIKit.GLASS)
	_text(o + Vector2(0, 16), clock(st.time), 25, UIKit.BAD if st.time < 30.0 else UIKit.PALE, 700, HORIZONTAL_ALIGNMENT_CENTER, true)
	for i in 2:                                  # the player's crew always sits on the left
		var t := mine if i == 0 else 1 - mine
		var side := -1.0 if i == 0 else 1.0
		var x := o.x + side * 62.0
		var col := ArenaMatch.COLORS[t]
		var r := Rect2(x if side > 0 else x - bw, o.y + 26, bw, 7)
		draw_rect(r, Color(0, 0, 0, 0.6))
		var k := bw * float(st.scores[t]) / lim
		draw_rect(Rect2(r.position.x if side > 0 else r.end.x - k, r.position.y, k, 7), col)
		var al := HORIZONTAL_ALIGNMENT_LEFT if side > 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var tw := _text(Vector2(x, o.y + 9), str(st.scores[t]), 30, col, 800, al, true)
		_text(Vector2(x + side * (tw + 10), o.y + 11), _side_name(t), 16, UIKit.PALE, 700, al)
	_text(o + Vector2(0, 50), str(st.limit), 13, UIKit.DIM, 600, HORIZONTAL_ALIGNMENT_CENTER, true)
	var n: int = st.points.size()
	for i in n:
		_zone_chip(Vector2(o.x + (i - (n - 1) * 0.5) * 62.0, o.y + 88), st.points[i], i, 21.0)
	if n > 0:
		_standing(st, Vector2(o.x, o.y + 126), mine)


func _zone_chip(at: Vector2, p: Dictionary, i: int, r: float) -> void:
	var held := ArenaMatch.NEUTRAL if p.owner < 0 else ArenaMatch.COLORS[p.owner]
	draw_circle(at, r, Color(0.02, 0.03, 0.045, 0.78), true, -1, true)
	draw_circle(at, r * 0.74, Color(held, 0.28 if p.owner < 0 else 0.62), true, -1, true)
	var k: float = p.control
	if absf(k) > 0.01:
		draw_arc(at, r * 0.92, -PI * 0.5, -PI * 0.5 + TAU * absf(k), 36, ArenaMatch.COLORS[0 if k < 0.0 else 1], 4.0, true)
	if p.contested and fmod(Time.get_ticks_msec() * 0.001, 0.8) < 0.5:
		draw_arc(at, r * 1.16, 0, TAU, 36, UIKit.PALE, 2.0, true)
	_text(at, tr(w.map.point_keys[i]), int(r * 0.95), Color.WHITE, 800)


## The bar under the chips while the player stands in a zone.
func _standing(st: Dictionary, at: Vector2, mine: int) -> void:
	if not w.player.alive:
		return
	for i in st.points.size():
		var d := w.player.global_position - w.map.points[i]
		if Vector2(d.x, d.z).length() > w.map.point_radius:
			continue
		var p: Dictionary = st.points[i]
		var k := float(p.control) * (1.0 if mine == 1 else -1.0)         # +1 is ours
		var key := "CONTESTED" if p.contested else ("HOLDING" if p.owner == mine and k > 0.99 else ("TAKING" if p.pushing != 1 - mine else "LOSING"))
		var r := Rect2(at.x - 110, at.y, 220, 8)
		draw_rect(r, Color(0, 0, 0, 0.6))
		var col := ArenaMatch.COLORS[mine if k >= 0.0 else 1 - mine]
		draw_rect(Rect2(at.x, at.y, 110 * k, 8).abs(), col)
		draw_rect(Rect2(at.x - 1, at.y - 2, 2, 12), UIKit.PALE)
		_text(at + Vector2(0, 22), tr(key), 17, UIKit.PALE)
		return


func _crew(st: Dictionary, o: Vector2, mine: int) -> void:
	var y := o.y
	for m: Dictionary in st.seats:
		if m.team != mine:
			continue
		var own: bool = m.id == s.me
		if own:
			_text(Vector2(o.x, y + 8), "%d / %d / %d" % [m.kills, m.deaths, m.assists], 17, UIKit.PALE, 700, HORIZONTAL_ALIGNMENT_LEFT, true)
			y += 27
			continue
		var col := ArenaMatch.COLORS[mine] if m.alive else Color(0.5, 0.5, 0.5)
		draw_rect(Rect2(o.x, y + 15, 96, 4), Color(0, 0, 0, 0.6))
		if m.alive:
			draw_rect(Rect2(o.x, y + 15, 96 * m.health, 4), col)
		_text(Vector2(o.x, y + 4), tr(m.name) + ("" if m.alive else "  %d" % m.wait), 15, UIKit.PALE if m.alive else UIKit.DIM, 600, HORIZONTAL_ALIGNMENT_LEFT)
		y += 28


func _feed_list(o: Vector2) -> void:
	for i in _feed.size():
		var f := _feed[i]
		var a := minf(1.0, f.t)
		var x := o.x
		var y := o.y + i * 26.0
		var v: RoomMember = f.v
		x -= _text(Vector2(x, y), tr(v.name_key), 16, Color(ArenaMatch.COLORS[v.team], a), 700, HORIZONTAL_ALIGNMENT_RIGHT) + 12
		# killer › victim; the mark is filled for a head shot
		var mark := UIKit.EMBER if f.head else UIKit.PALE
		draw_colored_polygon(PackedVector2Array([Vector2(x - 12, y - 6), Vector2(x, y), Vector2(x - 12, y + 6)]), Color(mark, a))
		if f.head:
			draw_circle(Vector2(x - 19, y), 4.0, Color(mark, a))
		x -= 30
		if f.k:
			_text(Vector2(x, y), tr((f.k as RoomMember).name_key), 16, Color(ArenaMatch.COLORS[(f.k as RoomMember).team], a), 700, HORIZONTAL_ALIGNMENT_RIGHT)


## Names over the crew always; over an opponent only while the crosshair is on them.
func _world_marks(st: Dictionary, mine: int) -> void:
	var cam := w.player.camera
	if not cam.current:
		return
	for i in st.points.size():
		var at := w.map.points[i] + Vector3.UP * 2.3
		if absf(cam.global_basis.z.dot(at - cam.global_position)) < 0.05:      # exactly beside the eye: no place on screen
			continue
		var q := cam.unproject_position(at)
		if cam.is_position_behind(at):
			q = Vector2(size.x - q.x, size.y)
		q = q.clamp(Vector2(70, 190), Vector2(size.x - 70, size.y * 0.44))      # above the thumbs
		if q.distance_to(size * 0.5) < 90.0:           # keep the sights clear
			continue
		_zone_chip(q, st.points[i], i, 15.0)
		_text(q + Vector2(0, 25), "%d m" % int(w.player.global_position.distance_to(w.map.points[i])), 12, UIKit.DIM, 600, HORIZONTAL_ALIGNMENT_CENTER, true)
	var o := cam.global_position
	var fwd := w.player.forward()
	for p in w.people:
		if p == w.player or not p.alive:
			continue
		var top := p.head_position() + Vector3.UP * 0.34
		if cam.is_position_behind(top):
			continue
		var d := o.distance_to(top)
		if p.team != mine:
			if not w.is_on_target or fwd.angle_to((p.chest_position() - o).normalized()) > 0.9 / maxf(d, 1.0):
				continue
		var q := cam.unproject_position(top)
		if d < 0.5 or not Rect2(Vector2.ZERO, size).grow(60.0).has_point(q):      # beside the lens the projection blows up
			continue
		var col := ArenaMatch.COLORS[p.team]
		draw_colored_polygon(PackedVector2Array([q + Vector2(-6, -6), q + Vector2(6, -6), q + Vector2(0, 2)]), Color(col, 0.9))
		if d < 22.0 or p.team != mine:
			_text(q + Vector2(0, -17), tr(p.member.name_key), 15, Color(col, 0.95))


func _down(st: Dictionary, c: Vector2) -> void:
	draw_rect(Rect2(0, size.y * 0.5 + 40, size.x, 118), Color(0.01, 0.015, 0.025, 0.55))
	var y := size.y * 0.5 + 72
	var by := w.player.killer
	if by and by.member and by != w.player:
		_text(Vector2(c.x, y), "%s %s" % [tr("KILLED_BY"), tr(by.member.name_key)], 24, ArenaMatch.COLORS[by.team], 800)
	for m: Dictionary in st.seats:
		if m.id == s.me:
			_text(Vector2(c.x, y + 48), "%s  %d" % [tr("RESPAWN_IN"), m.wait], 30, UIKit.PALE, 800)
