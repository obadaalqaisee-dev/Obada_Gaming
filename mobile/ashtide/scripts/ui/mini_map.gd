class_name MiniMap
extends Control
## The ground around the player, turned the way they look: crew, known enemies, zones, supplies, guns and the mission.

const SIDE := 158.0
const REACH := 21.0               ## metres from the middle to the edge
const FOE := Color(1.0, 0.25, 0.18)

var world: GameWorld
var _ground: Control
var _marks: Control
var _tri := PackedInt32Array()
var _pts := PackedVector2Array()
var _k := SIDE * 0.5 / REACH


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(SIDE, SIDE)
	clip_contents = true
	_ground = Control.new()
	_ground.mouse_filter = MOUSE_FILTER_IGNORE
	_ground.draw.connect(func() -> void:
		if not _tri.is_empty():
			var col := PackedColorArray()
			col.resize(_pts.size())
			col.fill(Color(0.62, 0.68, 0.74, 0.40))
			RenderingServer.canvas_item_add_triangle_array(_ground.get_canvas_item(), _tri, _pts, col))
	add_child(_ground)
	_marks = Control.new()
	_marks.mouse_filter = MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)


## The floor plan is the navigation mesh: exactly the places one can walk.
func bind(w: GameWorld) -> void:
	world = w
	_tri = PackedInt32Array()
	_pts = PackedVector2Array()
	if w and w.harbor.nav and w.harbor.nav.navigation_mesh:
		var nm := w.harbor.nav.navigation_mesh
		var v := nm.get_vertices()
		for q in v:
			_pts.append(Vector2(q.x, q.z) * _k)
		for i in nm.get_polygon_count():
			var poly := nm.get_polygon(i)
			if v[poly[0]].y > 1.4:                  # tops of containers and stalls
				continue
			for j in range(1, poly.size() - 1):
				_tri.append_array([poly[0], poly[j], poly[j + 1]])
	_ground.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.045, 0.72))


func _process(_delta: float) -> void:
	if world == null or not is_instance_valid(world):
		return
	var p := world.player
	var o := Vector2(p.global_position.x, p.global_position.z) * _k
	_ground.rotation = p.yaw
	_ground.position = size * 0.5 - o.rotated(p.yaw)
	_marks.queue_redraw()


## A place in the world on the map. Things that matter stay on the edge when they are further away.
func _at(q: Vector3, keep := false) -> Vector2:
	var p := world.player
	var d := (Vector2(q.x - p.global_position.x, q.z - p.global_position.z) * _k).rotated(p.yaw)
	var lim := SIDE * 0.5 - 11.0
	if keep:
		var big := maxf(absf(d.x), absf(d.y))
		if big > lim:
			d *= lim / big
	return size * 0.5 + d


func _draw_marks() -> void:
	if world == null or not is_instance_valid(world):
		return
	var c := _marks
	var now := Time.get_ticks_msec() / 1000.0
	var a := world as ArenaMatch
	if a:
		var pts: Array = a.session.state.get("points", [])
		for i in pts.size():
			var o: int = pts[i].owner
			var col := ArenaMatch.NEUTRAL if o < 0 else ArenaMatch.COLORS[o]
			var at := _at(a.map.points[i], true)
			c.draw_circle(at, 10.5, Color(0.02, 0.03, 0.045, 0.85))
			c.draw_circle(at, 9.0, Color(col, 0.75))
			c.draw_string(UIKit.font(800), at + Vector2(-8, 5), tr(a.map.point_keys[i]), HORIZONTAL_ALIGNMENT_CENTER, 16, 13, Color.WHITE)
		for s in a.supplies_out():
			var at := _at(s.pos)
			var col := UIKit.GOOD if s.kind == "health" else Color(1.0, 0.82, 0.35)
			if s.kind == "health":
				c.draw_rect(Rect2(at - Vector2(5, 1.75), Vector2(10, 3.5)), col)
				c.draw_rect(Rect2(at - Vector2(1.75, 5), Vector2(3.5, 10)), col)
			else:
				c.draw_rect(Rect2(at - Vector2(3.5, 3.5), Vector2(7, 7)), col)
	for w in get_tree().get_nodes_in_group("gun_drops"):
		c.draw_colored_polygon(PackedVector2Array([_at(w.global_position) + Vector2(0, -5), _at(w.global_position) + Vector2(5, 0), _at(w.global_position) + Vector2(0, 5), _at(w.global_position) + Vector2(-5, 0)]), Color(1.0, 0.62, 0.2))
	var siege := world as SurvivalMatch
	if siege:
		for s in siege.map.shops:                       # where the money goes, coloured like the lockers
			if siege.map.is_open(s.zone) and s.stock != 0:
				var at := _at(s.global_position)
				c.draw_rect(Rect2(at - Vector2(4.5, 4.5), Vector2(9, 9)), Color(0.02, 0.03, 0.045, 0.9))
				c.draw_rect(Rect2(at - Vector2(3.2, 3.2), Vector2(6.4, 6.4)), s.color())
		for g in siege.map.gates:
			if not g.is_open:
				var r := Vector2(ZoneGate.WIDE * 0.5 * _k, 0).rotated(world.player.yaw)
				c.draw_line(_at(g.global_position) - r, _at(g.global_position) + r, UIKit.EMBER, 4.0)
		if siege is MissionMatch:
			for k: Array in (siege as MissionMatch).marks():
				c.draw_circle(_at(k[0], true), 5.5, Color(0.02, 0.03, 0.045, 0.9))
				c.draw_circle(_at(k[0], true), 4.0, k[1])
		for p: Player in siege.bleed:
			var at := _at(p.global_position, true)
			c.draw_circle(at, 8.0, Color(UIKit.BAD, 0.5 + 0.5 * absf(sin(now * 5.0))))
			c.draw_rect(Rect2(at - Vector2(4.5, 1.5), Vector2(9, 3)), Color.WHITE)
			c.draw_rect(Rect2(at - Vector2(1.5, 4.5), Vector2(3, 9)), Color.WHITE)
	var goal := world.commander.target
	if goal != Vector3.INF:
		var pulse := fmod(now, 1.2) / 1.2
		c.draw_arc(_at(goal, true), 9.0 + pulse * 9.0, 0, TAU, 24, Color(UIKit.EMBER, 1.0 - pulse), 2.5, true)
		c.draw_arc(_at(goal, true), 11.5, 0, TAU, 24, UIKit.EMBER, 2.0, true)
	for q in world.radar.enemies():
		c.draw_circle(_at(q, a != null), 4.6, FOE)
	for f in world.people:
		if f == world.player or not f.alive or f.team != world.player.team:
			continue
		_arrow(c, _at(f.global_position, true), world.player.yaw - f.yaw, 6.0, ArenaMatch.COLORS[f.team] if a else UIKit.GOOD)
	_arrow(c, size * 0.5, 0.0, 8.5, Color.WHITE)
	if siege:
		c.draw_rect(Rect2(0, SIDE - 25, SIDE, 25), Color(0.02, 0.03, 0.045, 0.78))
		c.draw_string(UIKit.font(700), Vector2(0, SIDE - 7), tr(Terminal.place_key(world.player.global_position)), HORIZONTAL_ALIGNMENT_CENTER, SIDE, 16, UIKit.PALE)
	c.draw_rect(Rect2(Vector2.ONE, size - Vector2.ONE * 2.0), Color(1, 1, 1, 0.28), false, 2.0)


func _arrow(c: Control, at: Vector2, turn: float, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for q: Vector2 in [Vector2(0, -1), Vector2(0.75, 0.8), Vector2(0, 0.4), Vector2(-0.75, 0.8)]:
		pts.append(at + (q * r).rotated(turn))
	c.draw_colored_polygon(pts, col)
