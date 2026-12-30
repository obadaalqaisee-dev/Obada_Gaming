class_name Match
extends GameWorld
## One night on Quay 7: intro, five waves with supplies and perks between them, extraction, result.

signal wave_started(index: int, final: bool)
signal wave_cleared(rest: float)
signal remaining_changed(n: int)
signal perk_offer(ids: Array[String])
signal boss_spawned(who: Ashen)
signal fallen(who: Player)
signal raised(who: Player)
signal bark(key: String, hero: String)
signal finished(won: bool, stats: Dictionary)

const CRATES: Array[String] = ["smg", "shotgun", "marksman", "lmg"]     ## what turns up by the generator from the second tide on

const BLEED := 28.0
const LIFT := 2.4               ## seconds beside a fallen friend to get them up
const LIFT_REACH := 1.8

enum Phase { INTRO, REST, WAVE, BOARDING, OVER }

var phase := Phase.INTRO
var wave := -1
var alive: Array[Ashen] = []
var queue: Array[StringName] = []
var kills := 0
var headshots := 0
var score := 0
var leech := 0.0
var perks: Array[String] = []
var skip_intro := false
var coop := false               ## set before the scene enters the tree: the old friend fights beside the player
var story := ""                 ## "", "night" or "finale"; story fights end in a scene instead of the tug
var plan: Array[Dictionary] = Waves.LIST
var partner: Player
var bleed := {}                 ## someone down -> seconds left
var lift := {}                  ## someone down -> 0..1, how far the friend has got them up
var partner_kills := 0
var rest_left := 0.0

var _spawn_t := 0.0
var _trickle := 0.0
var _data := {}
var _calm := 0.0
var _awaiting_perk := false
var _drops := 0
var _met_spitter := false
var _terror := 0.0
var _stock_t := 0.0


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
	people = [player] as Array[Player]
	player.regen_cap = Difficulty.now().regen
	player.died.connect(_on_fallen.bind(player))
	if coop:
		_add_partner()
	player.arsenal.reset_kit(["pistol", Settings.primary])
	if story == "finale":
		plan = Waves.FINALE
		if Settings.primary != "shotgun":
			player.arsenal.give("shotgun")
	if story != "":
		harbor.mood(story)


func _add_partner() -> void:
	partner = Player.new()
	partner.fx = fx
	partner.match_ref = self
	partner.local = false
	partner.look = Heroes.rival(player.look)
	partner.position = Vector3(2.2, 0.05, 11.8)
	partner.control = false
	add_child(partner)
	partner.arsenal.damage_mult = 0.75       # a real help, but the night is still the player's
	partner.max_health = 130.0
	partner.health = 130.0
	partner.regen_cap = 0.7
	people.append(partner)
	partner.died.connect(_on_fallen.bind(partner))
	var b := AllyBrain.new()
	b.me = partner
	b.world = self
	b.leader = player
	b.skill = load("res://data/bots/normal.tres")
	partner.add_child(b)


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
	if partner:
		partner.control = true
	phase = Phase.REST
	rest_left = 6.0
	objective.emit({"": "OBJ_SURVIVE", "night": "OBJ_TOGETHER", "finale": "OBJ_GATE"}[story])
	if story == "":
		say.emit("SAY_INTRO_2", 6.0)
	wave_cleared.emit(rest_left)


func in_intro() -> bool:
	return phase == Phase.INTRO


func skip() -> void:
	if phase == Phase.INTRO and _cine_t > 0.4:
		_start_play()


# ------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	if phase in [Phase.REST, Phase.WAVE, Phase.BOARDING]:
		_lives_step(delta)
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
	_stock_t -= delta
	if _stock_t <= 0.0:
		_stock_t = 0.12
		Ashen.stock_up(_data.values())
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
	queue = Waves.order(i, plan, (1.2 if coop and story != "finale" else 1.0) * float(Difficulty.now().crowd))
	_spawn_t = 0.6
	wave_started.emit(i, i == plan.size() - 1)
	say.emit(plan[i].say, 5.0)
	Sfx.play(&"wave_start", -1.0)
	_war_cry(i)
	Sfx.score({&"music_menu": 0.25, &"music_combat": 0.55 + 0.1 * i}, 3.0)
	if i > 0 and i <= CRATES.size():
		_leave_gun(CRATES[i - 1], Vector3(3.6, 0.05, 6.0))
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
	var w := plan[wave]
	_spawn_t = float(w.gap) * randf_range(0.6, 1.3)
	_spawn(queue.pop_front(), w.rise)


func _spawn(kind: StringName, rise_chance: float) -> void:
	var a := Ashen.create(_data[kind])
	a.target = player if partner == null or randf() < 0.6 or not partner.alive else partner
	a.prey = people
	a.fx = fx
	a.others = alive
	add_child(a)
	var hm: float = plan[maxi(0, wave)].health
	a.health *= hm * Difficulty.now().enemy_health
	a.damage_scale = Difficulty.now().enemy_damage
	a.full_health = a.health
	a.called.connect(_on_called)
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
	var mine := who.last_by != partner or partner == null
	if mine:
		kills += 1
	else:
		partner_kills += 1
	if head and mine:
		headshots += 1
		if leech > 0.0:
			player.heal(leech)
	score += int(who.data.score * (1.5 if head else 1.0) * (1.0 if mine else 0.5))
	remaining_changed.emit(queue.size() + alive.size())
	_drops += 1
	var low := player.health < player.max_health * 0.4
	if who.data.calls:
		_silence()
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


func _leave_gun(id: String, at: Vector3) -> void:
	if player.arsenal.has(id):                    # already carried: the next best thing is ammunition
		_drop("ammo", at)
		return
	var d: WeaponData = load("res://data/weapons/%s.tres" % id)
	var w := WeaponDrop.create(StringName(id), d.magazine, d.reserve, people)
	w.life = INF
	add_child(w)
	w.global_position = at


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
	if wave >= plan.size() - 1:
		if story == "":
			_boarding()
		else:
			_story_end()
		return
	for p: Player in bleed.keys():              # quiet water: everyone gets up
		_raise(p)
	if partner and not partner.alive:
		_raise(partner)
	phase = Phase.REST
	rest_left = plan[wave].rest
	wave_cleared.emit(rest_left)
	Sfx.score({&"music_menu": 0.8}, 3.5)
	player.arsenal.refill(0.25)
	if partner:
		partner.arsenal.refill(0.6)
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
	if partner:
		if not partner.alive:
			partner.revive(partner.global_position, 0.0, 9.0, false)
		partner.control = false
		partner.reparent(harbor.tug)
		partner.position = Vector3(-2.3, -0.42, 0.35)
		partner.rotation = Vector3.ZERO
		partner.set_physics_process(false)
		partner.velocity = Vector3.ZERO
		(partner._model as Node3D).rotation.y = -0.3
		partner.celebrate()
		partner.reset_physics_interpolation()
	_cine_t = 0.0
	_cine.current = true
	harbor.depart_tug()
	Sfx.play(&"ship_horn", 0.0, 1.05)
	Sfx.score({&"music_menu": 1.0})
	_finish(true, 4.5)


# ------------------------------------------------------------ two against the tide
func _friend(p: Player) -> Player:
	return partner if p == player else player


func _on_fallen(p: Player) -> void:
	var f := _friend(p)
	if not coop or f == null or not f.alive:
		_lose()
		return
	bleed[p] = BLEED
	lift[p] = 0.0
	Sfx.play(&"sting", -8.0)
	fallen.emit(p)
	bark.emit("BK_DOWN", p.look)


## Standing by a fallen friend gets them up; leaving them too long loses them.
func _lives_step(delta: float) -> void:
	for p: Player in bleed.keys():
		var f := _friend(p)
		if f.alive and f.global_position.distance_to(p.global_position) < LIFT_REACH:
			lift[p] += delta / LIFT
			if lift[p] >= 1.0:
				_raise(p)
				bark.emit("BK_UP", f.look)
			continue
		lift[p] = maxf(0.0, lift[p] - delta * 0.6)
		bleed[p] -= delta
		if bleed[p] <= 0.0:
			bleed.erase(p)
			lift.erase(p)
			if p == player:
				_lose()
				return


func _raise(p: Player) -> void:
	bleed.erase(p)
	lift.erase(p)
	if p.alive:
		return
	p.revive(p.global_position, p.yaw, 1.8, false, 0.5)
	Sfx.play(&"confirm", -6.0)
	raised.emit(p)


## The caller's cry: more of them claw up, and the ones already here quicken.
func _on_called(_who: Ashen) -> void:
	fx.add_shake(0.5)
	Sfx.play(&"horde", -6.0, 1.05)
	for a in alive:
		if not a.data.boss:
			a.speed = minf(a.speed * 1.12, a.data.speed * 1.5)
	for i in 4:
		if alive.size() < int(Settings.preset().alive):
			_spawn(&"sprinter" if i == 0 else &"drifter", 1.0)


## When the voice stops, so do the ones it was holding up.
func _silence() -> void:
	queue.clear()
	for a: Ashen in alive.duplicate():
		if a.state != Ashen.DEAD:
			a.take_hit(99999.0, Vector3.FORWARD, a.chest_position(), false, 0.0, partner if partner else player)


func _story_end() -> void:
	phase = Phase.OVER
	for p: Player in bleed.keys():
		_raise(p)
	for p in people:
		p.control = false
		p.input.move = Vector2.ZERO
		p.input.fire = false
	score += int(player.health) * 10
	Sfx.score({&"music_menu": 0.6}, 3.0)
	_finish(true, 2.4)


func _lose() -> void:
	if phase == Phase.OVER:
		return
	phase = Phase.OVER
	Sfx.score({&"music_menu": 0.7})
	Sfx.play(&"sting", -4.0)
	Engine.time_scale = minf(Engine.time_scale, 1.0) * 0.45
	get_tree().create_timer(1.6, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)
	_finish(false, 2.6)


func _finish(won: bool, wait: float) -> void:
	var best := score > Settings.best_score
	var stats := {"score": score, "kills": kills, "headshots": headshots, "time": time, "wave": wave + 1, "waves": plan.size(), "partner_kills": partner_kills if partner else -1, "best": best,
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
	for p in people:
		var pd := p.global_position.distance_to(at)
		if pd < radius * 0.8:
			p.hurt(42.0 * (1.0 - pd / radius), at)
