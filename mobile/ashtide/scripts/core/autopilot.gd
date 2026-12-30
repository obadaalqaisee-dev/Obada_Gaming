class_name Autopilot
extends Node
## Plays a match by itself. Used by the automated tests and for unattended performance runs (--autoplay).

var match_ref: Match
var god := false
var _side := 1.0
var _t := 0.0


func _physics_process(delta: float) -> void:
	var m := match_ref
	var p := m.player
	if not p.control or not p.alive:
		return
	if god:
		p.health = p.max_health
	var i := p.input
	_t -= delta
	if _t <= 0.0:
		_t = randf_range(1.0, 2.5)
		_side = -_side
	if m.phase == Match.Phase.BOARDING:
		_go(m.harbor.zone.global_position)
	var best: Ashen = null
	var bd := 40.0
	for a in m.alive:
		var d := a.global_position.distance_to(p.global_position)
		if d < bd and a.state != Ashen.SPAWN and m._clear(p.global_position + Vector3.UP * 1.5, a.chest_position()):
			bd = d
			best = a
	if best == null:
		i.fire = false
		if m.phase != Match.Phase.BOARDING:
			_go(m.alive[0].global_position if not m.alive.is_empty() else Vector3(0, 0, 10))
			if not m.alive.is_empty() and p.global_position.distance_to(m.alive[0].global_position) < 6.0:
				i.move = Vector2.ZERO
		return
	var target := best.head_position() if bd < 14.0 else best.chest_position()
	var to := (target - p.camera.global_position).normalized()
	var wy := atan2(-to.x, -to.z)
	p.yaw = lerp_angle(p.yaw, wy, 1.0 - exp(-delta * 12.0))
	p.pitch = lerpf(p.pitch, asin(clampf(to.y, -1, 1)), 1.0 - exp(-delta * 12.0))
	i.fire = absf(angle_difference(p.yaw, wy)) < 0.06
	if i.fire and not p.arsenal.current().data.automatic:
		p._held = false
	if m.phase != Match.Phase.BOARDING:
		if bd < 5.5:
			_go(_escape())
		else:
			i.move = Vector2(_side * 0.7, 0.0)
	if bd < 1.9 and p.arsenal.reloading <= 0.0:
		i.dodge = true
	var s := p.arsenal.current()
	if s.rounds == 0 and s.reserve == 0 and not s.data.infinite_reserve:
		i.swap = true


## The open spot with the most room around it.
func _escape() -> Vector3:
	var best := Vector3.ZERO
	var score := -INF
	for w: Vector3 in [Vector3(-4, 0, 11), Vector3(12, 0, 11), Vector3(18, 0, -6), Vector3(3, 0, -10), Vector3(-15, 0, -9), Vector3(-17, 0, 6)]:
		var near := 99.0
		for a in match_ref.alive:
			near = minf(near, a.global_position.distance_to(w))
		var v := near - match_ref.player.global_position.distance_to(w) * 0.35
		if v > score:
			score = v
			best = w
	return best


func _go(to: Vector3) -> void:
	var p := match_ref.player
	var path := NavigationServer3D.map_get_path(p.get_world_3d().navigation_map, p.global_position, to, true)
	var goal := path[1] if path.size() > 1 else to
	var d := Basis(Vector3.UP, p.yaw).inverse() * (goal - p.global_position)
	p.input.move = Vector2(d.x, -d.z).normalized()
