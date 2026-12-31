class_name ArenaSync
extends Node
## Keeps one match the same on every phone in the room. Child of ArenaMatch, only in shared rooms.
##
## The host simulates everything and decides hits, health, deaths, zones, supplies and guns on the ground.
## A guest moves and shoots at once on their own screen and reports it; the host checks the report,
## looks back to where people stood on that guest's screen, and answers with what really happened.

const AIM := 1            ## bits of the flags byte
const ADS := 2
const RELOAD := 4
const DODGE := 8
const ALIVE := 16
const RUN := 32

const RATE := 1.0 / 30.0      ## guest reports
const BEAT := 1.0 / 20.0      ## host snapshots
const LOOK_BACK := 0.40       ## oldest view the host will honour, seconds
const PURSE := 16.0           ## most credit a guest can hold; one shot of the slowest gun costs 15.7
const TOP_SPEED := 13.0       ## metres a second, dodge included, with a margin
const PATIENCE := 14.0        ## seconds to wait for slow phones before starting anyway

var world: GameWorld                 ## an ArenaMatch here, a SurvivalMatch for SiegeSync
var tells_ready := true
var host := false
var ready_peers := {}
var started := false
var _t := 0.0
var _wait := 0.0
var _past := {}                ## Player -> [[time, position], ...]
var _credit := {}              ## peer -> shots it may still fire, so cadence cannot be faked
var _epoch := {}               ## seat -> life number; reports from an earlier life are dropped
var _my_epoch := 0
var _drops := {}               ## id -> WeaponDrop
var _drop_id := 0
var _pick := {}                ## supply index -> Pickup shown on a guest
var _last_flags := {}
var _grab_t := 0.0


func _ready() -> void:
	host = world.session.is_authority()
	world.referee = host
	Net.told.connect(_on_told)
	Net.streamed.connect(_on_stream)
	world.session.seat_lost.connect(_on_seat_lost)
	if not host and tells_ready:
		Net.tell(1, "ready")


func _exit_tree() -> void:
	Net.told.disconnect(_on_told)
	Net.streamed.disconnect(_on_stream)


func player(id: int) -> Player:
	for p in world.people:
		if p.member.id == id:
			return p
	return null


func _by_peer(peer: int) -> Player:
	for p in world.people:
		if p.member.peer == peer and peer != 0:
			return p
	return null


# ------------------------------------------------------------ every tick
func _physics_process(delta: float) -> void:
	_t -= delta
	if host:
		_remember()
		for k: int in _credit:
			_credit[k] = minf(PURSE, float(_credit[k]) + delta * 16.0)
		if _t <= 0.0:
			_t = BEAT
			_send_all()
	elif _t <= 0.0 and world.player.alive:
		_t = RATE
		_send_me()


## Host: may the countdown start?
func everyone_here(delta: float) -> bool:
	_wait += delta
	return _wait > PATIENCE or (world.session as LanSession).guests().all(func(p: int) -> bool: return ready_peers.has(p))


func _flags(p: Player) -> int:
	return (AIM if p.in_combat() else 0) | (ADS if p.input.aim else 0) | (RELOAD if p.arsenal.reloading > 0.0 else 0) | (DODGE if p._dodge > 0.0 else 0) | (ALIVE if p.alive else 0)


func _gun_index(p: Player) -> int:
	return Arsenal.ALL.find(String(p.arsenal.current().data.id))


func _send_all() -> void:
	var d := PackedFloat32Array([NetTrack.clock()])
	for p in world.people:
		var o := p.global_position
		d.append_array([p.member.id, o.x, o.y, o.z, p.yaw, p.pitch, _flags(p), _gun_index(p), maxf(0.0, p.health)])
	Net.stream(0, d)


func _send_me() -> void:
	var p := world.player
	var o := p.global_position
	Net.stream(1, PackedFloat32Array([NetTrack.clock(), o.x, o.y, o.z, p.yaw, p.pitch, _flags(p), _gun_index(p), _my_epoch]))


func _on_stream(from: int, d: PackedFloat32Array) -> void:
	for x in d:
		if not is_finite(x):
			return
	if host:
		if d.size() == 9:
			_guest_moved(from, d)
	elif d.size() >= 10 and (d.size() - 1) % 9 == 0:
		for i in range(1, d.size(), 9):
			var p := player(int(d[i]))
			if p == null:
				continue
			if p.local:
				if p.alive and absf(p.health - d[i + 8]) > 0.4:
					p.health = d[i + 8]
					p.health_changed.emit(p.health, p.max_health)
			else:
				p.health = d[i + 8]
				p.track.push(d[0], Vector3(d[i + 1], d[i + 2], d[i + 3]), d[i + 4], d[i + 5], int(d[i + 6]), int(d[i + 7]))


## A guest says where he is. Too far for the time that passed means his phone is wrong, so he is put back.
func _guest_moved(from: int, d: PackedFloat32Array) -> void:
	var p := _by_peer(from)
	if p == null or not p.alive or int(d[8]) != int(_epoch.get(p.member.id, 0)):
		return
	var at := Vector3(d[1], clampf(d[2], -3.4, 1.2), d[3])
	var now := NetTrack.clock()
	var seen: Array = p.get_meta("seen", [now, at])
	var far := Vector2(at.x - seen[1].x, at.z - seen[1].z).length()
	if far > TOP_SPEED * (now - float(seen[0])) + 1.6 or not world.harbor.reach.has_point(Vector2(at.x, at.z)):
		Net.tell(from, "place", [seen[1], _epoch.get(p.member.id, 0)])
		return
	p.set_meta("seen", [now, at])
	p.track.push(d[0], at, wrapf(d[4], -PI, PI), clampf(d[5], -0.9, 0.9), int(d[6]), clampi(int(d[7]), 0, Arsenal.ALL.size() - 1))


# ------------------------------------------------------------ shots
## Whose places are kept for looking back.
func _tracked() -> Array:
	return world.people


func _playing() -> bool:
	return world.phase == ArenaMatch.Phase.LIVE


## May this shot be fired as far as ammunition goes? Rooms leave that to the guest.
func _spend_round(_p: Player, _gun: WeaponData) -> bool:
	return true


func _remember() -> void:
	var now := NetTrack.clock()
	for p: Node3D in _tracked():
		var h: Array = _past.get_or_add(p, [])
		h.append([now, p.global_position])
		if h.size() > 45:
			h.pop_front()


## How far someone has moved since the moment a guest was looking at.
func look_back(who: Node3D, view: float) -> Vector3:
	var h: Array = _past.get(who, [])
	if view < 0.0 or h.is_empty():
		return Vector3.ZERO
	view = maxf(view, NetTrack.clock() - LOOK_BACK)
	for i in range(h.size() - 1, 0, -1):
		if view >= float(h[i - 1][0]):
			var k := clampf((view - float(h[i - 1][0])) / maxf(0.001, float(h[i][0]) - float(h[i - 1][0])), 0.0, 1.0)
			return (h[i - 1][1] as Vector3).lerp(h[i][1], k) - who.global_position
	return (h[0][1] as Vector3) - who.global_position


## Somebody on this phone fired. Guests report it; the host lets the others see it.
func fired(p: Player, gun: WeaponData, from: Vector3, dirs: PackedVector3Array, point: Vector3) -> void:
	if host:
		Net.tell(0, "bang", [p.member.id, Arsenal.ALL.find(String(gun.id)), point])
	elif p.local:
		var view := -1.0
		for o in world.people:
			if not o.local and o.puppet:
				view = o.track.shown()
				break
		Net.tell(1, "shot", [Arsenal.ALL.find(String(gun.id)), from, dirs, view])


func _guest_shot(from: int, d: Array) -> void:
	var p := _by_peer(from)
	if p == null or not p.alive or not _playing() or d.size() != 4 or d[0] is not int or d[1] is not Vector3 or d[2] is not PackedVector3Array or d[3] is not float:
		return
	if int(d[0]) < 0 or int(d[0]) >= Arsenal.ALL.size() or not (d[1] as Vector3).is_finite():
		return
	var gun: WeaponData = load("res://data/weapons/%s.tres" % Arsenal.ALL[d[0]])
	var dirs: PackedVector3Array = d[2]
	var cost := 60.0 / gun.rounds_per_minute * 16.0 * 0.85        # what one shot of this gun may cost of the credit
	if not p.arsenal.has(gun.id) or dirs.size() != gun.pellets or float(_credit.get(from, PURSE)) < cost or (d[1] as Vector3).distance_to(p.global_position) > 7.0:
		return
	if not _spend_round(p, gun):
		return
	_credit[from] = float(_credit.get(from, PURSE)) - cost
	p.shield = 0.0
	p.shots += 1
	var hit := false
	var head := false
	var kill := false
	var point := Vector3.ZERO
	for i in dirs.size():
		if not dirs[i].is_finite() or dirs[i].length_squared() < 0.5:
			return
		var r := world.shoot(d[1], dirs[i].normalized(), gun, 1.0, i == 0, i < 3, p, d[3])
		if i == 0:
			point = r.point
		hit = hit or r.enemy
		head = head or r.head
		kill = kill or r.killed
	if hit:
		p.hits += 1
		Net.tell(from, "hit", [head, kill])
	_show_bang(p, gun, point)
	world.noise(p.global_position, 34.0, p)
	Net.tell(0, "bang", [p.member.id, d[0], point])


func _show_bang(p: Player, gun: WeaponData, point: Vector3) -> void:
	world.radar.mark(p)
	if p.arsenal.current().data.id != gun.id:
		p.arsenal.hold(gun.id)
	p.animator.fire(gun.fire_anim)
	p._combat = 1.1
	var m := p.muzzle_position()
	world.fx.muzzle(m, gun.flash_scale)
	world.fx.tracer(m, point)
	Sfx.at(gun.fire_sound, m, -2.0, randf_range(0.95, 1.05))


# ------------------------------------------------------------ host tells, guests show
func count(n: int) -> void:
	Net.tell(0, "count", [n])


func hurt(p: Player, amount: float, from: Vector3) -> void:
	if p.member.peer > 1:
		Net.tell(p.member.peer, "hurt", [amount, from, p.health])


func died(p: Player) -> void:
	Net.tell(0, "died", [p.member.id, p.killer.member.id if p.killer else -1, p.killed_by_head])


func respawned(p: Player) -> void:
	_epoch[p.member.id] = int(_epoch.get(p.member.id, 0)) + 1
	p.track.clear()
	p.set_meta("seen", [NetTrack.clock(), p.global_position])
	(_past.get(p, []) as Array).clear()
	Net.tell(0, "back", [p.member.id, p.global_position, p.yaw, _epoch[p.member.id]])


func dropped(w: WeaponDrop) -> void:
	_drop_id += 1
	var id := _drop_id
	_drops[id] = w
	w.tree_exiting.connect(func() -> void:
		_drops.erase(id)
		Net.tell(0, "gone", [id]))
	Net.tell(0, "drop", [id, String(w.data.id), w.rounds, w.reserve, w.global_position])


func supply(i: int, on: bool) -> void:
	Net.tell(0, "supply", [i, on])


func give(p: Player, kind: String) -> void:
	if p.member.peer > 1:
		Net.tell(p.member.peer, "got", [kind])


func boom(barrel: int) -> void:
	Net.tell(0, "boom", [barrel])


func barrel_back(barrel: int) -> void:
	Net.tell(0, "barrel", [barrel])


func zone(e: Dictionary) -> void:
	Net.tell(0, "zone", [e.type, e.point, e.team])


func over(winner: int, best: int) -> void:
	Net.tell(0, "over", [winner, best])


# ------------------------------------------------------------ what arrives
func _on_told(from: int, kind: String, d: Array) -> void:
	if host:
		match kind:
			"ready":
				ready_peers[from] = true
			"shot":
				_guest_shot(from, d)
			"grab":
				_guest_grab(from, d)
			"left":
				var p := _by_peer(from)
				if p and p.alive and d.size() == 3 and str(d[0]) in Arsenal.PRIMARIES and d[1] is int and d[2] is int:
					var g: WeaponData = load("res://data/weapons/%s.tres" % d[0])
					world.leave_gun(g.id, clampi(d[1], 0, g.magazine), clampi(d[2], 0, g.reserve), p.global_position)
		return
	match kind:
		"count":
			world.show_count(d[0])
		"hurt":
			world.player.health = d[2]
			world.player.feel(d[0], d[1])
		"hit":
			world.player.hit_confirmed.emit(d[0], d[1])
		"bang":
			var p := player(d[0])
			if p and not p.local:
				_show_bang(p, load("res://data/weapons/%s.tres" % Arsenal.ALL[clampi(d[1], 0, Arsenal.ALL.size() - 1)]), d[2])
		"died":
			var p := player(d[0])
			if p and p.alive:
				p.killer = player(d[1])
				p.killed_by_head = d[2]
				p.health = 0.0
				p.fall()
				world.show_fall(p)
		"back":
			var p := player(d[0])
			if p:
				if p.local:
					_my_epoch = d[3]
				p.track.clear()
				p.arsenal.reset_kit(["pistol", p.member.gun])
				p.revive(d[1], d[2], world.mode.spawn_shield)
		"place":
			if int(d[1]) == _my_epoch:
				world.player.global_position = d[0]
				world.player.reset_physics_interpolation()
		"drop":
			var w := WeaponDrop.create(StringName(d[1]), d[2], d[3], world.people)
			w.life = 60.0                              # the host says when it goes
			w.ask = _ask_for.bind(d[0])
			world.add_child(w)
			w.global_position = d[4]
			_drops[int(d[0])] = w
		"gone":
			var w: Variant = _drops.get(int(d[0]))
			_drops.erase(int(d[0]))
			if is_instance_valid(w):
				(w as Node).queue_free()
		"taken":
			_got_gun(d)
		"supply":
			_show_supply(d[0], d[1])
		"got":
			if d[0] == "ammo":
				world.player.arsenal.refill(0.5)
			world.show_supply_taken(d[0])
		"boom":
			world.show_boom(d[0])
		"barrel":
			(world.harbor.barrels[d[0]] as ExplosiveBarrel).respawn()
		"zone":
			world.show_zone({"type": d[0], "point": d[1], "team": d[2]})
		"over":
			world.show_over(d[0], player(d[1]))


# ------------------------------------------------------------ guns and supplies
## Guest: the button was pressed, or a gun already carried was walked over.
func _ask_for(id: int) -> void:
	if NetTrack.clock() - _grab_t > 0.4:
		_grab_t = NetTrack.clock()
		Net.tell(1, "grab", [id])


func _guest_grab(from: int, d: Array) -> void:
	var p := _by_peer(from)
	if p == null or not p.alive or d.size() != 1 or d[0] is not int:
		return
	var w: Variant = _drops.get(d[0])
	if not is_instance_valid(w) or (w as WeaponDrop).is_queued_for_deletion() or (w as WeaponDrop).global_position.distance_to(p.global_position) > WeaponDrop.REACH + 1.2:
		return
	var g := w as WeaponDrop
	p.arsenal.hold(g.data.id)
	Net.tell(from, "taken", [String(g.data.id), g.rounds, g.reserve])
	g.queue_free()


func _got_gun(d: Array) -> void:
	var a := world.player.arsenal
	var id := StringName(d[0])
	if a.has(id):
		for s in a.slots:
			if s.data.id == id:
				s.reserve = mini(s.data.reserve, s.reserve + int(d[1]) + int(d[2]))
		a.ammo_changed.emit()
		world.toast.emit("PICK_AMMO")
	else:
		var old := a.take(id, d[1], d[2])
		if old:
			Net.tell(1, "left", [String(old.data.id), old.rounds, old.reserve])
		world.toast.emit(a.current().data.name_key)
	Sfx.play(&"pickup", -3.0)


func _show_supply(i: int, on: bool) -> void:
	var old: Variant = _pick.get(i)
	_pick.erase(i)
	if is_instance_valid(old):
		(old as Node).queue_free()
	if on and i >= 0 and i < world._supplies.size():
		var n := Pickup.create(world._supplies[i].kind, null)
		n.life = INF
		world.add_child(n)
		n.global_position = world._supplies[i].pos
		_pick[i] = n


# ------------------------------------------------------------ someone's phone went away
func _on_seat_lost(m: RoomMember) -> void:
	if not host:
		return
	if (world as ArenaMatch).mode.duel:                    # nobody left to fight: the one who stayed wins
		world.rules.forfeit(m.team)
		return
	for p in world.people:
		if p.member == m:
			p.puppet = false
			p.velocity = Vector3.ZERO
			world.add_brain(p)
