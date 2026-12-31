class_name ArenaMatch
extends GameWorld
## A room's match on the quay: two crews, respawns, zones and a result.
## Builds people from the session's seats, feeds the mode rules, and publishes snapshots back to the session.
## It runs the simulation only; the HUD reads the session, never this class's score.

signal feed(killer: RoomMember, victim: RoomMember, head: bool)
signal zone_event(kind: String, point: int, team: int)
signal countdown(n: int)

enum Phase { READY, LIVE, OVER }

const COLORS: Array[Color] = [Color(0.24, 0.80, 0.86), Color(1.0, 0.50, 0.14)]
const NEUTRAL := Color(0.75, 0.76, 0.78)
const WARMUP := 4.0
const SUPPLY_EVERY := 24.0
const BARREL_EVERY := 45.0

var session: MatchSession
var config: RoomConfig
var mode: ModeData
var map: MapData
var rules: ModeRules
var phase := Phase.READY
var brains: Array[BotBrain] = []
var boards: Array[TeamBoard] = []
var respawn_in := {}                 ## Player -> seconds
var _warm := WARMUP
var _count := 9
var _send := 0.0
var _damage := {}                    ## victim -> {attacker: time}, for assists
var _supplies: Array[Dictionary] = []
var _rings: Array[ShaderMaterial] = []
var _barrel_t := BARREL_EVERY
var _dread := 20.0
var _heat := 0.0
var _focus: Player
var _guns: Array = []
var sync: ArenaSync                  ## only in rooms shared between phones


static func create(s: MatchSession) -> ArenaMatch:
	var a := ArenaMatch.new()
	a.session = s
	return a


func _ready() -> void:
	config = session.config
	mode = config.mode_data()
	map = config.map_data()
	rules = mode.rules.new()
	rules.setup(mode, config.limit, config.minutes * 60.0, map.points.size() if mode.uses_points else 0)
	_build(true, map.world)
	for t in 2:
		var b := TeamBoard.new()
		b.team = t
		b.world = self
		boards.append(b)
	for m in session.members:
		_seat(m)
	for i in rules.points.size():
		_zone(map.points[i])
	for k: String in ["ammo", "health"]:
		for p: Vector3 in map.get(k):
			_supplies.append({"kind": k, "pos": p, "node": null, "wait": 3.0})
	fx.camera = player.camera
	if session.is_online():
		sync = ArenaSync.new()
		sync.world = self
		sync.name = "Sync"
		add_child(sync)


func _seat(m: RoomMember) -> void:
	var p := Player.new()
	p.fx = fx
	p.match_ref = self
	p.member = m
	p.team = m.team
	p.look = m.look
	p.local = m.id == session.me
	p.control = false
	p.damage_taken = mode.damage_scale
	p.regen_cap = 1.0
	p.regen_rate = 16.0
	p.dodge_window = 0.24
	p.position = _start_at(m)
	p.yaw = _yaw_in(p.position)
	add_child(p)
	p.arsenal.reset_kit(_kit(m))
	_wear_colors(p)
	people.append(p)
	p.died.connect(_on_died.bind(p))
	p.struck.connect(func(amount: float, by: Player, _h: bool) -> void:
		if sync:
			sync.hurt(p, amount, by.global_position if by else p.global_position)
		if by and by != p:
			_damage.get_or_add(p, {})[by] = time)
	if p.local:
		player = p
	if m.bot and session.is_authority():
		add_brain(p)
	elif not p.local:
		p.puppet = true


## The player brings what they chose; bots bring a spread, so a crew is never five of the same gun.
func _kit(m: RoomMember) -> Array:
	return ["pistol", m.gun]


## First places are fixed by seat, so every phone starts with the same picture.
func _start_at(m: RoomMember) -> Vector3:
	var side := map.spawns_a if m.team == 0 else map.spawns_b
	return side[session.crew(m.team).find(m) % side.size()]


func add_brain(p: Player) -> BotBrain:
	var b := BotBrain.new()
	b.me = p
	b.world = self
	b.skill = config.skill_data()
	b.board = boards[p.team]
	p.add_child(b)
	brains.append(b)
	return b


## Crew colour on both arms and the back: readable from any side without outlining people through walls.
func _wear_colors(p: Player) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = COLORS[p.team]
	m.emission_enabled = true
	m.emission = COLORS[p.team]
	m.emission_energy_multiplier = 0.9
	var sk := p._sk
	for side: String in ["l", "r"]:
		var top := sk.get_bone_global_rest(sk.find_bone("upperarm_" + side)).origin
		var elbow := sk.get_bone_global_rest(sk.find_bone("lowerarm_" + side)).origin
		var band := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.072
		c.bottom_radius = 0.068
		c.height = 0.05
		c.radial_segments = 14
		c.rings = 1
		c.cap_top = false
		c.cap_bottom = false
		band.mesh = c
		band.material_override = m
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var along := (top - elbow).normalized()
		RigUtil.attach(sk, "upperarm_" + side, Transform3D(Basis(Quaternion(Vector3.UP, along)), top.lerp(elbow, 0.55)), band)
	var lamp := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.10, 0.028, 0.02)
	lamp.mesh = bm
	lamp.material_override = m
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var chest := sk.get_bone_global_rest(sk.find_bone("spine_03")).origin
	RigUtil.attach(sk, "spine_03", Transform3D(Basis.IDENTITY, Vector3(0, chest.y + 0.10, chest.z - 0.145)), lamp)


func _zone(at: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = map.point_radius
	cm.bottom_radius = map.point_radius
	cm.height = 0.7
	cm.cap_top = false
	cm.cap_bottom = false
	ring.mesh = cm
	ring.position = at + Vector3.UP * 0.32
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/zone.gdshader")
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_rings.append(m)


# ------------------------------------------------------------ flow
func begin() -> void:
	player.camera.current = true
	Sfx.score({&"music_menu": 0.5})
	Sfx.play(&"ship_horn", -14.0, 0.85)
	say.emit(mode.brief_key, 5.0)
	objective.emit(mode.brief_key)
	_publish()


func _physics_process(delta: float) -> void:
	if not referee:                            # a guest: the host counts, scores and revives
		if phase == Phase.LIVE:
			time += delta
			_mood(delta)
		_tint_zones()
		_update_target()
		return
	match phase:
		Phase.READY:
			if sync and not sync.everyone_here(delta):
				return
			_warm -= delta
			var n := ceili(_warm)
			if n < _count and n <= 3:
				_count = n
				show_count(n)
				if sync:
					sync.count(n)
		Phase.LIVE:
			time += delta
			_live(delta)
	_update_target()


## Three, two, one; at zero everyone may move.
func show_count(n: int) -> void:
	countdown.emit(n)
	Sfx.play(&"tick" if n > 0 else &"go", -6.0)
	if n > 0:
		return
	phase = Phase.LIVE
	for p in people:
		p.control = true
		p.shield = 1.0


func _live(delta: float) -> void:
	for p: Player in respawn_in.keys():
		respawn_in[p] -= delta
		if respawn_in[p] <= 0.0:
			respawn_in.erase(p)
			_respawn(p)
	for b in boards:
		b.tick(time, brains)
	rules.tick(delta, _presence())
	for e in rules.events:
		_on_zone(e)
	rules.events.clear()
	_restock(delta)
	_mood(delta)
	_send -= delta
	if _send <= 0.0 or rules.over:
		_send = 0.1
		_publish()
	if rules.over:
		_finish()


func _presence() -> Array:
	var out: Array = []
	for i in rules.points.size():
		var n := [0, 0]
		for p in people:
			var d := p.global_position - map.points[i]
			if p.alive and Vector2(d.x, d.z).length() < map.point_radius:
				n[p.team] += 1
		out.append(n)
	return out


func _publish() -> void:
	var s := rules.snapshot()
	s["phase"] = phase
	var seats: Array = []
	for p in people:
		var m := p.member.to_dict()
		m["alive"] = p.alive
		m["health"] = clampf(p.health / p.max_health, 0.0, 1.0)
		m["wait"] = ceili(respawn_in.get(p, 0.0))
		seats.append(m)
	s["seats"] = seats
	session.publish_state(s)
	_tint_zones()


func _tint_zones() -> void:
	var pts: Array = session.state.get("points", [])
	for i in mini(_rings.size(), pts.size()):
		var o: int = pts[i].owner
		_rings[i].set_shader_parameter("tint", NEUTRAL * 0.6 if o < 0 else COLORS[o])


func _on_zone(e: Dictionary) -> void:
	if sync:
		sync.zone(e)
	show_zone(e)
	if e.type == "captured":
		for p in people:
			var d := p.global_position - map.points[e.point]
			if p.alive and p.team == e.team and Vector2(d.x, d.z).length() < map.point_radius:
				p.member.captures += 1


func show_zone(e: Dictionary) -> void:
	zone_event.emit(e.type, e.point, e.team)
	if e.type == "captured":
		Sfx.play(&"zone_won" if e.team == player.team else &"zone_lost", -7.0)
	elif e.team == player.team:
		Sfx.play(&"zone_lost", -9.0)


# ------------------------------------------------------------ lives
func _on_died(p: Player) -> void:
	if not referee:
		return
	if sync:
		sync.died(p)
	var by := p.killer
	p.member.deaths += 1
	if by and by.team != p.team:
		by.member.kills += 1
	for a: Player in _damage.get(p, {}):
		if a != by and a.team != p.team and time - float(_damage[p][a]) < 8.0:
			a.member.assists += 1
	_damage.erase(p)
	show_fall(p)
	rules.elimination(by.team if by else -1, p.team)
	respawn_in[p] = mode.respawn_time
	_leave_gun(p)


func show_fall(p: Player) -> void:
	feed.emit(p.killer.member if p.killer else null, p.member, p.killed_by_head)
	if p.local:
		Sfx.play(&"sting", -10.0, 0.9)


## The gun stays where its owner fell, with what was in it. Anyone from either crew can take it.
func _leave_gun(p: Player) -> void:
	var s: Arsenal.Slot = null
	for x in p.arsenal.slots:
		if not x.data.infinite_reserve and (s == null or x == p.arsenal.current()):
			s = x
	if s == null:
		return
	leave_gun(s.data.id, maxi(s.rounds, s.data.magazine / 3), s.reserve / 2, p.global_position + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)))


func leave_gun(id: StringName, rounds: int, reserve: int, at: Vector3, life := 25.0) -> WeaponDrop:
	var w := super(id, rounds, reserve, at, life)
	if sync and referee:
		sync.dropped(w)
	_guns.append(w)
	_guns = _guns.filter(func(g: Variant) -> bool: return is_instance_valid(g))
	while _guns.size() > 7:
		(_guns.pop_front() as Node).queue_free()
	return w


func _respawn(p: Player) -> void:
	p.arsenal.reset_kit(_kit(p.member))
	var at := _spawn_for(p.team, people)
	p.revive(at, _yaw_in(at), mode.spawn_shield)
	if sync:
		sync.respawned(p)
	for b in brains:
		if b.me == p:
			b.on_revive()


## Starts on the crew's own side; if enemies hold it, the far spots win on distance and line of sight.
func _spawn_for(team: int, others: Array[Player]) -> Vector3:
	var best := Vector3.ZERO
	var score := -INF
	var sides := [map.spawns_a, map.spawns_b]
	for s in 2:
		for at: Vector3 in sides[s]:
			var v := (9.0 if s == team else 0.0) + randf() * 2.0
			for o in others:
				if not o.alive:
					continue
				var d := o.global_position.distance_to(at)
				if d < 1.4:
					v -= 30.0
				if o.team != team:
					v -= maxf(0.0, 17.0 - d) * 1.6
					if d < 34.0 and sees(o.global_position + Player.EYE, at + Player.EYE):
						v -= 7.0
			if v > score:
				score = v
				best = at
	return best


func _yaw_in(at: Vector3) -> float:
	var to := map.middle - at
	return atan2(-to.x, -to.z)


## The last picture: whoever did most for the winners.
func show_over(winner: int, best: Player) -> void:
	phase = Phase.OVER
	for p in people:
		p.control = false
		p.puppet = false
		p.shield = 99.0
	_focus = best if best else player
	if best and best.alive and winner >= 0:
		best.celebrate()
	_cine_t = 0.0
	_cine.current = true
	Sfx.play(&"wave_clear" if winner == player.team else &"sting", -4.0)
	Sfx.score({&"music_menu": 0.9})


func _finish() -> void:
	phase = Phase.OVER
	var best: Player = null
	for p in people:
		p.control = false
		p.input.move = Vector2.ZERO
		p.input.fire = false
		p.shield = 99.0
		if p.alive and (rules.winner < 0 or p.team == rules.winner) and (best == null or p.member.points() > best.member.points()):
			best = p
	if sync:
		sync.over(rules.winner, best.member.id if best else player.member.id)
	show_over(rules.winner, best)
	var r := rules.snapshot()
	r["won"] = rules.winner == player.team
	r["team"] = player.team
	r["by_limit"] = rules.by_limit
	r["duration"] = time
	r["mode"] = config.mode
	var seats: Array = []
	for m in session.members:
		seats.append(m.to_dict())
	r["seats"] = seats
	get_tree().create_timer(3.2, false).timeout.connect(func() -> void: session.publish_result(r))


func _process(delta: float) -> void:
	harbor.follow(player.global_position)
	if _cine.current and _focus:
		_cine_t += delta
		var a := _focus._body_yaw + 0.5 + _cine_t * 0.12
		var o := _focus.global_position
		var want := o + Vector3(sin(a), 0, cos(a)) * 2.9 + Vector3.UP * 1.45
		var from := o + Vector3.UP * 1.3
		var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, want, 1))
		_cine.look_at_from_position(h.position.lerp(from, 0.12) if h else want, from)


# ------------------------------------------------------------ world services
func shot_fired(by: Player, gun: WeaponData, from: Vector3, dirs: PackedVector3Array, point: Vector3) -> void:
	radar.mark(by)
	if sync:
		sync.fired(by, gun, from, dirs, point)


func _stood(who: Node3D, view: float) -> Vector3:
	return sync.look_back(who, view) if sync and view >= 0.0 else Vector3.ZERO


func targets(shooter: Player) -> Array:
	return people.filter(func(p: Player) -> bool: return p.alive and p.team != shooter.team)


func noise(at: Vector3, radius: float, by: Player) -> void:
	if radius > 20.0:
		_heat = minf(1.0, _heat + 0.08)
	for b in brains:
		if b.me != by and b.me.alive and (by == null or by.team != b.me.team) and b.me.global_position.distance_to(at) < radius * b.skill.hearing:
			b.hear(at)


func _blast(at: Vector3, radius: float, by: Player) -> void:
	if sync:
		for i in harbor.barrels.size():
			if harbor.barrels[i].global_position.distance_to(at) < 0.2:
				sync.boom(i)
	for p in people:
		var d := p.global_position.distance_to(at)
		if p.alive and d < radius:
			# your own barrel still hurts you; your crew is spared
			if by == null or by == p or by.team != p.team:
				p.hurt(120.0 * (1.0 - 0.7 * d / radius), at, by)


func supplies_ready(kind: String) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in _supplies:
		if s.kind == kind and s.node != null:
			out.append(s.pos)
	return out


func _restock(delta: float) -> void:
	for s in _supplies:
		if s.node != null:
			continue
		s.wait -= delta
		if s.wait <= 0.0:
			var n := Pickup.create(s.kind, null)
			n.anyone = people
			n.life = INF
			add_child(n)
			n.global_position = s.pos
			n.taken.connect(_on_supply.bind(s))
			s.node = n
			if sync:
				sync.supply(_supplies.find(s), true)
	_barrel_t -= delta
	if _barrel_t <= 0.0:
		_barrel_t = BARREL_EVERY
		for b: ExplosiveBarrel in harbor.barrels:
			if people.all(func(p: Player) -> bool: return p.global_position.distance_to(b.global_position) > 3.0):
				if b.dead and sync:
					sync.barrel_back(harbor.barrels.find(b))
				b.respawn()


func _on_supply(kind: String, s: Dictionary) -> void:
	var p: Player = (s.node as Pickup).taker
	s.node = null
	s.wait = SUPPLY_EVERY
	if sync:
		sync.supply(_supplies.find(s), false)
		sync.give(p, kind)
	if kind == "health":
		p.heal(60.0)
	else:
		p.arsenal.refill(0.5)
	if p.local:
		show_supply_taken(kind)


## Kits and ammunition lying about right now, for the small map.
func supplies_out() -> Array:
	var out := []
	for i in _supplies.size():
		var n: Variant = _supplies[i].node if referee else sync._pick.get(i)
		if is_instance_valid(n):
			out.append(_supplies[i])
	return out


func show_supply_taken(kind: String) -> void:
	Sfx.play(&"pickup", -4.0)
	toast.emit("PICK_HEALTH" if kind == "health" else "PICK_AMMO")


func show_boom(i: int) -> void:
	if i < 0 or i >= harbor.barrels.size():
		return
	var b: ExplosiveBarrel = harbor.barrels[i]
	b.burst()
	fx.explode(b.global_position, 4.6)


## Music follows the gunfire, and the harbour answers from the dark when it goes quiet.
func _mood(delta: float) -> void:
	var was := _heat > 0.45
	_heat = maxf(0.0, _heat - delta * 0.10)
	if (_heat > 0.45) != was or time < delta * 1.5:
		Sfx.score({&"music_menu": 0.35, &"music_combat": 0.5 if _heat > 0.45 else 0.0}, 2.5)
	_dread -= delta
	if _dread <= 0.0:
		_dread = randf_range(18.0, 38.0)
		var at := Vector3([-34.0, 34.0].pick_random(), 2.0, randf_range(-20.0, 10.0))
		Sfx.at([&"zombie_2", &"zombie_4", &"roar_1", &"scream"].pick_random(), at, -4.0, randf_range(0.55, 0.8))
