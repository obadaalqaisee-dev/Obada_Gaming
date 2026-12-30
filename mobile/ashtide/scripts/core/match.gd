class_name Match
extends GameWorld
## One night on Quay 7: intro, five waves with supplies and perks between them, extraction, result.

signal wave_started(index: int, final: bool)
signal wave_cleared(rest: float)
signal remaining_changed(n: int)
signal perk_offer(ids: Array[String])
signal boss_spawned(who: Ashen)
signal finished(won: bool, stats: Dictionary)

enum Phase { INTRO, REST, WAVE, BOARDING, OVER }

var phase := Phase.INTRO
var wave := -1
var alive: Array[Ashen] = []
var queue: Array[StringName] = []
var kills := 0
var headshots := 0
var score := 0
var time := 0.0
var leech := 0.0
var perks: Array[String] = []
var skip_intro := false
var rest_left := 0.0

var _spawn_t := 0.0
var _trickle := 0.0
var _data := {}
var _calm := 0.0
var _awaiting_perk := false
var _drops := 0
var _met_spitter := false
var _terror := 0.0


func _ready() -> void:
	for k: String in Waves.KINDS:
		_data[StringName(k)] = load("res://data/enemies/%s.tres" % k)
	_build(false)
	player = Player.new()
	player.look = Heroes.valid(Settings.hero)
	player.fx = fx
	player.match_ref = self
	player.position = Vector3(0.0, 0.05, 11.2)
	add_child(player)
	fx.camera = player.camera
	player.died.connect(_on_player_died)


## Called once the menu fades. The menu itself uses the same scene as a live backdrop.
func begin() -> void:
	phase = Phase.INTRO
	_cine_t = 0.0
	player.control = false
	Sfx.score({&"music_menu": 0.55})
	Sfx.play(&"ship_horn", -12.0, 0.9)
	if skip_intro:
		_start_play()
		return
	_cine.current = true
	say.emit("SAY_INTRO_1", 4.0)


func menu_mode() -> void:
	player.control = false
	_cine.current = true
	Sfx.score({&"music_menu": 1.0})


func _start_play() -> void:
	player.camera.current = true
	player.control = true
	phase = Phase.REST
	rest_left = 6.0
	objective.emit("OBJ_SURVIVE")
	say.emit("SAY_INTRO_2", 6.0)
	wave_cleared.emit(rest_left)


func in_intro() -> bool:
	return phase == Phase.INTRO


func skip() -> void:
	if phase == Phase.INTRO and _cine_t > 0.4:
		_start_play()


# ------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	match phase:
		Phase.REST:
			time += delta
			if not _awaiting_perk:
				rest_left -= delta
				if rest_left <= 0.0:
					_start_wave(wave + 1)
		Phase.WAVE:
			time += delta
			_spawn_step(delta)
			_terror_step(delta)
			if queue.is_empty() and alive.is_empty():
				_end_wave()
		Phase.BOARDING:
			time += delta
			_trickle -= delta
			if _trickle <= 0.0 and alive.size() < 8:
				_trickle = 1.8
				_spawn(&"sprinter" if randf() < 0.6 else &"drifter", 0.35)
			if harbor.zone.visible and player.alive:
				var d := player.global_position - harbor.zone.global_position
				if Vector2(d.x, d.z).length() < 2.2:
					_win()
	_update_target()


func _process(delta: float) -> void:
	harbor.follow(player.global_position if player.camera.current else _cine.global_position)
	if _cine.current:
		_cine_t += delta
		_cinematic()
	if phase == Phase.WAVE or phase == Phase.BOARDING:
		_calm = 0.0


func _cinematic() -> void:
	match phase:
		Phase.INTRO when player.control == false and get_meta("menu", false):
			var a := _cine_t * 0.045
			var p := Vector3(-6.2 + sin(a) * 1.6, 1.75 + sin(a * 1.7) * 0.25, 13.6 + cos(a * 1.3) * 0.5)
			_cine.look_at_from_position(p, Vector3(1.4 + sin(a * 0.8) * 1.2, 1.35, 6.4))
		Phase.INTRO:
			# two shots: across the water past the light, then down to Layth
			var k := _cine_t
			if k < 3.6:
				var t := smoothstep(0.0, 1.0, k / 3.6)
				_cine.look_at_from_position(Vector3(-15.0, 7.5, 31.0).lerp(Vector3(-9.0, 5.0, 27.0), t), Vector3(6.0, 3.4, -6.0))
			else:
				var t := smoothstep(0.0, 1.0, (k - 3.6) / 3.4)
				_cine.look_at_from_position(Vector3(-2.6, 1.0, 8.2).lerp(Vector3(-1.0, 1.75, 14.2), t), player.global_position + Vector3(0, 1.35, 0))
			if k > 7.0:
				_start_play()
		Phase.OVER:
			var t := _cine_t
			_cine.look_at_from_position(Vector3(-7.0 - t * 0.5, 2.6 + t * 0.12, 25.0 + t * 0.4), harbor.tug.global_position + Vector3(0, 2.0, 0))


func _start_wave(i: int) -> void:
	wave = i
	phase = Phase.WAVE
	queue = Waves.order(i)
	_spawn_t = 0.6
	wave_started.emit(i, i == Waves.LIST.size() - 1)
	say.emit(Waves.LIST[i].say, 5.0)
	Sfx.play(&"wave_start", -1.0)
	_war_cry(i)
	Sfx.score({&"music_menu": 0.25, &"music_combat": 0.55 + 0.1 * i}, 3.0)
	if i == 2 and player.arsenal.slots.size() < 3:
		_drop("shotgun", Vector3(3.6, 0.05, 6.0))
	remaining_changed.emit(queue.size())


## The harbour answers each tide: a siren on the first, then a horde that sounds closer every time.
func _war_cry(i: int) -> void:
	var soft := -8.0 if Settings.calm_scares else 0.0
	Sfx.play(&"drum_hit", -3.0 + soft)
	if i == 0:
		Sfx.play(&"siren", -9.0 + soft)
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if phase == Phase.WAVE:
			Sfx.play(&"horde", -9.0 + 1.6 * i + soft, 1.0 - 0.04 * i))
	_terror = 7.0


## Between shots: wails from the dark around the player and whispers in the ear, more often as the night goes on.
func _terror_step(delta: float) -> void:
	_terror -= delta
	if _terror > 0.0:
		return
	_terror = randf_range(9.0, 16.0) / (1.0 + 0.22 * maxi(0, wave))
	var soft := -8.0 if Settings.calm_scares else 0.0
	if randf() < 0.35 and alive.size() < 6:
		Sfx.play(Sfx.variant("whisper", 3), -13.0 + soft, randf_range(0.85, 1.0))
		return
	var a := randf() * TAU
	Sfx.at(Sfx.variant("wail", 3), player.global_position + Vector3(cos(a), 0.1, sin(a)) * randf_range(16.0, 30.0), 3.0 + soft, randf_range(0.7, 1.05))


func _spawn_step(delta: float) -> void:
	_spawn_t -= delta
	if _spawn_t > 0.0 or queue.is_empty() or alive.size() >= int(Settings.preset().alive):
		return
	var w := Waves.LIST[wave]
	_spawn_t = float(w.gap) * randf_range(0.6, 1.3)
	_spawn(queue.pop_front(), w.rise)


func _spawn(kind: StringName, rise_chance: float) -> void:
	var a := Ashen.create(_data[kind])
	a.target = player
	a.fx = fx
	a.others = alive
	add_child(a)
	var hm: float = Waves.LIST[maxi(0, wave)].health
	a.health *= hm
	var rise := kind != &"hulk" and randf() < rise_chance
	var pos := Vector3.ZERO
	if rise:
		pos = _rise_point()
		rise = pos != Vector3.ZERO
	if not rise:
		var pts := harbor.spawns.duplicate()
		pts.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.distance_squared_to(player.global_position) > y.distance_squared_to(player.global_position))
		pos = harbor.spawns[1] if kind == &"hulk" else pts[randi() % (pts.size() - 1)]
		pos += Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
	a.killed.connect(_on_killed)
	alive.append(a)
	a.enter(pos, rise)
	if a.data.boss:
		boss_spawned.emit(a)
	if a.data.ranged and not _met_spitter:
		_met_spitter = true
		say.emit("SPITTER_SAY", 5.0)
	remaining_changed.emit(queue.size() + alive.size())


## A free navmesh point 7 to 15 m away, so nothing claws up under the player's feet.
func _rise_point() -> Vector3:
	var map := get_world_3d().navigation_map
	for i in 8:
		var ang := randf() * TAU
		var p := player.global_position + Vector3(cos(ang), 0, sin(ang)) * randf_range(7.0, 15.0)
		if absf(p.x) > Harbor.HALF.x - 2.0 or p.z > Harbor.HALF.y - 2.0 or p.z < -Harbor.HALF.y + 2.0:
			continue
		var c := NavigationServer3D.map_get_closest_point(map, p)
		if c.distance_to(p) < 1.0 and c.y < 0.6:
			return Vector3(c.x, 0.05, c.z)
	return Vector3.ZERO


func noise(at: Vector3, radius: float, _by: Player) -> void:
	for a in alive:
		if a.global_position.distance_to(at) < radius * a.data.hearing:
			a.hear(at)


func _on_killed(who: Ashen, head: bool) -> void:
	alive.erase(who)
	kills += 1
	if head:
		headshots += 1
		if leech > 0.0:
			player.heal(leech)
	score += int(who.data.score * (1.5 if head else 1.0))
	remaining_changed.emit(queue.size() + alive.size())
	_drops += 1
	var low := player.health < player.max_health * 0.4
	if who.data.boss:
		_drop("health", who.global_position + Vector3(0.8, 0.05, 0))
		_drop("ammo", who.global_position + Vector3(-0.8, 0.05, 0))
	elif _drops >= 5 and randf() < 0.45:
		_drops = 0
		_drop("health" if low or randf() < 0.3 else "ammo", who.global_position)


func _drop(kind: String, pos: Vector3) -> void:
	var p := Pickup.create(kind, player)
	add_child(p)
	pos.x = clampf(pos.x, -20.5, 21.0)
	pos.z = clampf(pos.z, -15.8, 15.5)
	p.global_position = Vector3(pos.x, 0.05, pos.z)
	p.taken.connect(_on_pickup)


func _on_pickup(kind: String) -> void:
	Sfx.play(&"pickup", -4.0)
	match kind:
		"ammo":
			player.arsenal.refill(0.4)
			toast.emit("PICK_AMMO")
		"health":
			player.heal(40.0)
			toast.emit("PICK_HEALTH")
		"shotgun":
			player.arsenal.give("shotgun")
			player.arsenal.select(player.arsenal.slots.size() - 1)
			toast.emit("PICK_SHOTGUN")


func _end_wave() -> void:
	score += 250 * (wave + 1)
	Sfx.play(&"wave_clear", -4.0)
	if wave >= Waves.LIST.size() - 1:
		_boarding()
		return
	phase = Phase.REST
	rest_left = Waves.LIST[wave].rest
	wave_cleared.emit(rest_left)
	Sfx.score({&"music_menu": 0.8}, 3.5)
	player.arsenal.refill(0.25)
	_drop("ammo", Vector3(2.2, 0, 2.0))
	_drop("health", Vector3(0.2, 0, 5.8))
	for b: ExplosiveBarrel in harbor.barrels:
		if b.global_position.distance_to(player.global_position) > 3.0:
			b.respawn()
	_awaiting_perk = true
	get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if phase == Phase.REST:
			perk_offer.emit(Perks.roll(perks)))


func choose_perk(id: String) -> void:
	if not _awaiting_perk:
		return
	_awaiting_perk = false
	perks.append(id)
	Perks.apply(id, self)
	Sfx.play(&"confirm", -4.0)


func _boarding() -> void:
	phase = Phase.BOARDING
	_trickle = 5.0
	say.emit("SAY_BOAT", 5.0)
	objective.emit("OBJ_BOARD")
	Sfx.play(&"ship_horn", 2.0)
	remaining_changed.emit(0)
	harbor.dock_tug().finished.connect(func() -> void: harbor.zone.visible = phase == Phase.BOARDING)


func _win() -> void:
	score += int(player.health) * 10 + maxi(0, 900 - int(time)) * 2
	phase = Phase.OVER
	harbor.zone.visible = false
	player.control = false
	player.reparent(harbor.tug)
	player.position = Vector3(-3.5, -0.42, 0.0)      # foredeck, in view of the ending camera
	player.rotation = Vector3.ZERO
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	(player._model as Node3D).visible = true
	(player._model as Node3D).rotation.y = -0.6
	player.celebrate()
	player.reset_physics_interpolation()
	_cine_t = 0.0
	_cine.current = true
	harbor.depart_tug()
	Sfx.play(&"ship_horn", 0.0, 1.05)
	Sfx.score({&"music_menu": 1.0})
	_finish(true, 4.5)


func _on_player_died() -> void:
	phase = Phase.OVER
	Sfx.score({&"music_menu": 0.7})
	Sfx.play(&"sting", -4.0)
	Engine.time_scale = minf(Engine.time_scale, 1.0) * 0.45
	get_tree().create_timer(1.6, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)
	_finish(false, 2.6)


func _finish(won: bool, wait: float) -> void:
	var best := score > Settings.best_score
	var stats := {"score": score, "kills": kills, "headshots": headshots, "time": time, "wave": wave + 1, "best": best,
		"accuracy": float(player.hits) / maxf(1.0, player.shots)}
	Settings.best_score = maxi(Settings.best_score, score)
	Settings.best_wave = maxi(Settings.best_wave, wave + 1)
	Settings.wins += int(won)
	Settings.save_file()
	get_tree().create_timer(wait, true, false, true).timeout.connect(func() -> void: finished.emit(won, stats))


# ------------------------------------------------------------ hits
func targets(_shooter: Player) -> Array:
	return alive


func _blast(at: Vector3, radius: float, by: Player) -> void:
	for a: Ashen in alive.duplicate():
		var d := a.global_position.distance_to(at)
		if d < radius:
			var dir := (a.global_position - at).normalized()
			a.take_hit(260.0 * blast_mult * (1.0 - 0.6 * d / radius), dir, a.chest_position(), false, 7.0, by)
	var pd := player.global_position.distance_to(at)
	if pd < radius * 0.8:
		player.hurt(42.0 * (1.0 - pd / radius), at)
