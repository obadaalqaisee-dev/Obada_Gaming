class_name GameWorld
extends Node3D
## What every playable scene shares: the harbour, effects, the local player, bullets and barrel blasts.
## Match (the night) and ArenaMatch (rooms) add their own rules on top.

signal say(key: String, seconds: float)
signal objective(key: String)
signal toast(key: String)

var harbor: Harbor
var player: Player                 ## the person on this device
var fx: FX
signal order(key: String, who: String)     ## the commander speaks
signal mission(text: String)               ## what to do now, already in the player's language

var is_on_target := false
var radar: Radar
var commander: Commander
var blast_mult := 1.0
var referee := true                 ## false on a guest's phone: shots are drawn, but someone else decides
var people: Array[Player] = []     ## everyone who can be shot at or helped
var time := 0.0
var _cine: Camera3D
var _cine_t := 0.0


## Characters stay loaded for the whole run; reading them again on every start is what made changes slow.
static var _people := {}


static func person(look: String) -> PackedScene:
	if not _people.has(look):
		_people[look] = load("res://assets/characters/%s.glb" % look)
	return _people[look]


## Shows one of everything for a few frames behind the black screen, so the first enemy, shot and
## explosion of a fight do not stop to prepare their shaders.
func warm_up(cam_at: Transform3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var shelf := Node3D.new()
	add_child(shelf)
	shelf.global_transform = cam_at
	var x := -1.6
	for k: String in Waves.KINDS:
		var d: EnemyData = load("res://data/enemies/%s.tres" % k)
		for burning: bool in [false, true]:
			var m: Node3D = d.models[0].instantiate()
			shelf.add_child(m)
			m.position = Vector3(x, -1.0, -4.5)
			x += 0.35
			for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
				for i in mi.mesh.get_surface_count():
					mi.set_surface_override_material(i, Ashen._material(mi.mesh.surface_get_material(i), burning))
			await get_tree().process_frame           # one at a time, so the loading picture keeps moving
	for k: String in fx._pools:
		fx.burst(k, cam_at * Vector3(0, 0, -5.0))
		await get_tree().process_frame
	fx.muzzle(cam_at * Vector3(0.4, 0, -4.0), 0.5)
	fx.scorch(cam_at * Vector3(0, -1.0, -5.0), 1.0)
	for i in 4:
		await get_tree().process_frame
	shelf.queue_free()


## The first time a map is shown its pieces come in a few at a time, so the loading picture keeps moving
## instead of freezing while everything is prepared in one frame.
func unveil() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var parts: Array[GeometryInstance3D] = []
	for n: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		if n.visible:
			n.visible = false
			parts.append(n)
	var step := maxi(1, parts.size() / 24)
	for i in parts.size():
		if is_instance_valid(parts[i]):
			parts[i].visible = true
		if i % step == step - 1:
			await get_tree().process_frame


## Draws the whole map once from two places, all the way round, still behind the black screen. Turning the
## head for the first time then finds everything prepared.
func look_around() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var before := get_viewport().get_camera_3d()
	var eye := Camera3D.new()
	eye.fov = 100.0
	add_child(eye)
	eye.current = true
	var spots: Array[Vector3] = [player.global_position + Player.EYE, Vector3(0, 2.2, 0)]
	for at in spots:
		for i in 4:
			eye.global_transform = Transform3D(Basis(Vector3.UP, i * PI * 0.5), at)
			await get_tree().process_frame
	if is_instance_valid(before):
		before.current = true
	eye.queue_free()


func _build(arena: bool, world: GDScript = Harbor) -> void:
	harbor = world.new()
	harbor.arena = arena
	add_child(harbor)
	fx = FX.new()
	add_child(fx)
	for b: ExplosiveBarrel in harbor.barrels:
		b.exploded.connect(_on_barrel.bind(b))
	radar = Radar.new()
	radar.world = self
	add_child(radar)
	commander = Commander.new()
	commander.world = self
	add_child(commander)
	_cine = Camera3D.new()
	_cine.fov = 52.0
	_cine.far = 260.0
	_cine.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cine)


func begin() -> void:
	pass


func in_intro() -> bool:
	return false


func skip() -> void:
	pass


## Everyone the shooter may hit. Targets answer head_position, chest_position, hit_radius, body_height and take_hit.
func targets(_shooter: Player) -> Array:
	return []


## Someone on this device pulled the trigger. Shared rooms pass it on.
func shot_fired(_by: Player, _gun: WeaponData, _from: Vector3, _dirs: PackedVector3Array, _point: Vector3) -> void:
	pass


## How far a target stood from where it is now, at the moment the shooter was looking at.
func _stood(_who: Node3D, _view: float) -> Vector3:
	return Vector3.ZERO


## Puts a gun on the ground.
func leave_gun(id: StringName, rounds: int, reserve: int, at: Vector3, life := 25.0) -> WeaponDrop:
	var w := WeaponDrop.create(id, rounds, reserve, people)
	w.life = life
	add_child(w)
	w.global_position = at
	return w


## A sound others can react to. radius in metres.
func noise(_at: Vector3, _radius: float, _by: Player) -> void:
	pass


## The nearest walkable point inside the quay.
func on_floor(p: Vector3) -> Vector3:
	p.x = clampf(p.x, harbor.bounds.position.x, harbor.bounds.end.x)
	p.z = clampf(p.z, harbor.bounds.position.y, harbor.bounds.end.y)
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)


## Whether one can walk from one place to the other. The floor inside closed containers counts as floor, but not as a way.
func walkable(from: Vector3, to: Vector3) -> bool:
	var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
	return path.size() > 1 and Vector2(path[-1].x - to.x, path[-1].z - to.z).length() < 0.6


## A place on the main ground near p, out of anything closed. INF when there is none.
func open_ground(p: Vector3) -> Vector3:
	for r: float in [1.2, 2.2, 3.5, 5.0]:
		for i in 8:
			var a := i * TAU / 8.0
			var c := on_floor(p + Vector3(cos(a), 0, sin(a)) * r)
			if c.y < 0.6 and walkable(heart(), c):
				return Vector3(c.x, 0.05, c.z)
	return Vector3.INF


## Somewhere certainly on the main ground.
func heart() -> Vector3:
	return Vector3(0, 0.05, 10.0)


# ------------------------------------------------------------ hits
## Closest approach of a ray to a point: returns [distance along ray, miss distance]
static func _ray_point(o: Vector3, d: Vector3, p: Vector3) -> Vector2:
	var t := maxf(0.0, (p - o).dot(d))
	return Vector2(t, (o + d * t).distance_to(p))


## Tests the body as a segment from shin to chest. Returns ray distance or -1.
func _body_hit(o: Vector3, d: Vector3, a: Node3D) -> float:
	var top: Vector3 = a.chest_position()
	var low := a.global_position + Vector3.UP * 0.35
	var best := -1.0
	for i in 5:
		var r := _ray_point(o, d, low.lerp(top, i / 4.0))
		if r.y < a.hit_radius() and (best < 0.0 or r.x < best):
			best = r.x
	return best


func shoot(from: Vector3, dir: Vector3, d: WeaponData, mult: float, effects := true, impact := true, by: Player = null, view := -1.0) -> Dictionary:
	var who_shot := by if by else player
	var out := {"point": from + dir * d.range_m, "enemy": false, "head": false, "killed": false}
	var start := from + dir * maxf(0.0, (who_shot.global_position + Vector3.UP * 1.4 - from).dot(dir))
	var q := PhysicsRayQueryParameters3D.create(start, from + dir * (d.range_m + 4.0), 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	var limit := d.range_m + 4.0
	if h:
		limit = from.distance_to(h.position)
		out.point = h.position
	var who: Node3D = null
	var best := limit + 0.15
	var head := false
	var floor_t := from.distance_to(start) - 0.3
	for a: Node3D in targets(who_shot):
		var eye := from - _stood(a, view)          # moving the ray back is moving the target back
		var r := _ray_point(eye, dir, a.head_position())
		if r.y < 0.17 * a.body_height() / 1.75 and r.x < best and r.x > floor_t:
			best = r.x
			who = a
			head = true
		var b := _body_hit(eye, dir, a)
		if b > floor_t and b < best - (0.25 if who == a else 0.0):
			best = b
			who = a
			head = false
	if who:
		out.point = from + dir * best
		out.enemy = true
		out.head = head
		var fall := 1.0 - 0.65 * smoothstep(d.falloff_start, d.range_m, best)
		if referee:
			out.killed = who.take_hit(d.damage * mult * fall * (d.head_multiplier if head else 1.0), dir, out.point, head, d.knockback, who_shot)
		elif who is Ashen:
			(who as Ashen).show_hit(dir, out.point)
	elif h:
		if referee and h.collider is ExplosiveBarrel:
			(h.collider as ExplosiveBarrel).hurt(d.damage * mult, who_shot)
		if impact:
			fx.impact(h.position, h.normal)
	return out


## Gentle bullet magnetism: pulls the shot toward the nearest visible target inside a small cone.
func assist(from: Vector3, dir: Vector3, cone: float, reach: float) -> Vector3:
	var best := cone
	var out := dir
	for a: Node3D in targets(player):
		var head: Vector3 = a.head_position()
		var chest: Vector3 = a.chest_position()
		var to_h := (head - from).normalized()
		var aim_at := head if dir.angle_to(to_h) < 0.022 else chest
		var to := aim_at - from
		var l := to.length()
		if l > reach:
			continue
		var ang := dir.angle_to(to / l)
		if ang < best and _clear(from, aim_at):
			best = ang
			out = to / l
	return dir.slerp(out, Difficulty.now().pull) if best < cone else dir


## How far the view should turn to stay on the target nearest the sights: x yaw, y pitch. Zero when nothing is close.
func pull_view(from: Vector3, dir: Vector3, cone: float, reach: float) -> Vector2:
	var best := cone
	var out := Vector2.ZERO
	for a: Node3D in targets(player):
		if a is Ashen and a.state == Ashen.SPAWN:
			continue
		var at: Vector3 = a.chest_position().lerp(a.head_position(), 0.35)
		var to := at - from
		var l := to.length()
		if l > reach:
			continue
		var ang := dir.angle_to(to / l)
		if ang < best and _clear(from, at):
			best = ang
			var t := to / l
			out = Vector2(angle_difference(atan2(-dir.x, -dir.z), atan2(-t.x, -t.z)), asin(t.y) - asin(dir.y))
	return out


func _clear(a: Vector3, b: Vector3) -> bool:
	var s := a + (b - a).normalized() * maxf(0.0, (player.global_position + Vector3.UP * 1.4 - a).dot((b - a).normalized()))
	return sees(s, b)


## Nothing solid between two points.
func sees(a: Vector3, b: Vector3) -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()


func _update_target() -> void:
	is_on_target = false
	if not player.camera.current or not player.alive:
		return
	var o := player.camera.global_position
	var d := player.forward()
	var reach := player.arsenal.current().data.range_m * 0.8
	for a: Node3D in targets(player):
		if a is Ashen and a.state == Ashen.SPAWN:
			continue
		var t := _body_hit(o, d, a)
		var r := _ray_point(o, d, a.head_position())
		if r.y < 0.2:
			t = r.x
		if t > 0.0 and t < reach and _clear(o, o + d * t):
			is_on_target = true
			return
	var near: float = Difficulty.now().trigger       # close enough for the assist to land the shot
	if near > 0.0 and Settings.aim_assist and pull_view(o, d, near, reach) != Vector2.ZERO:
		is_on_target = true


## A guest hears from the host that a barrel went up.
func show_boom(i: int) -> void:
	if i < 0 or i >= harbor.barrels.size():
		return
	var b: ExplosiveBarrel = harbor.barrels[i]
	b.burst()
	fx.explode(b.global_position, 4.6)


func _on_barrel(at: Vector3, barrel: ExplosiveBarrel) -> void:
	var radius := 4.6 * (1.0 + (blast_mult - 1.0) * 0.6)
	fx.explode(at, radius)
	noise(at, 45.0, null)
	_blast(at, radius, barrel.last_by)
	for b: ExplosiveBarrel in harbor.barrels:
		if not b.dead and b.global_position.distance_to(at) < radius:
			b.hurt(100.0, barrel.last_by)


## Who a blast reaches and how hard is up to the mode.
func _blast(_at: Vector3, _radius: float, _by: Player) -> void:
	pass
