class_name Eruption
extends StoryScene
## Chapter three: the last stand-off between the two crews, the shot that lights the tanks, and what climbs out.

const FAR := 3.4


static func create(w: GameWorld) -> Eruption:
	var s := Eruption.new()
	s.world = w
	return s


func _stage() -> void:
	spot = Vector3(-1.0, 0.0, 10.4)
	_actor("faris", spot + Vector3(-FAR, 0, 0), PI * 0.5, true)
	_actor("ziad", spot + Vector3(FAR, 0, 0), -PI * 0.5, true)
	_lamp(spot + Vector3(0, 3.0, 2.6), Color(0.72, 0.82, 1.0), 2.0, 9.0)
	_lamp(spot + Vector3(0, 2.2, -3.0), Color(1.0, 0.62, 0.34), 1.6, 8.0)
	Sfx.score({&"music_menu": 0.18, &"music_combat": 0.22}, 1.0)


func _shot_from(who: String, at: Vector3) -> void:
	(cast[who].anim as AnimationPlayer).play(&"fire_rifle", 0.02)
	var from: Vector3 = (cast[who].gun as Node3D).global_transform * Vector3(0, 0.069, 0.67)
	world.fx.muzzle(from, 1.1)
	world.fx.camera = _cam
	world.fx.tracer(from, at)
	Sfx.at(&"gun_rifle", from, 3.0)


func _blast(at: Vector3, size: float) -> void:
	world.fx.explode(at, size)
	_shake = 1.0


func _script() -> void:
	shot(Vector3(-6.5, 2.6, -5.0), Vector3(-1.5, 1.7, -5.6), Vector3(0, 1.2, 0), Vector3(0, 1.3, 0), 6.0, 44.0)
	fade(0.0, 1.0)
	line("E_1", NORA, 0.5, &"")
	play("faris", &"aim_rifle")
	play("ziad", &"aim_rifle")
	shot(Vector3(-2.2, 1.65, -0.85), Vector3(-2.35, 1.65, -0.75), Vector3(-FAR, 1.58, 0), Vector3(-FAR, 1.6, 0), 3.0, 30.0)
	line("E_2", "faris", 0.5, &"")
	shot(Vector3(2.2, 1.65, -0.85), Vector3(2.35, 1.65, -0.75), Vector3(FAR, 1.58, 0), Vector3(FAR, 1.6, 0), 3.0, 30.0)
	line("E_3", "ziad", 0.9, &"")
	# one shot goes wide, into the fuel
	shot(Vector3(-4.6, 1.75, -1.3), Vector3(-4.4, 1.75, -1.2), Vector3(3.0, 1.3, -0.6), Vector3(3.0, 1.3, -1.6), 1.6, 38.0)
	cue(func() -> void: _shot_from("faris", spot + Vector3(9.0, 1.0, -5.0)), 0.7)
	cue(func() -> void:
		Sfx.hush()
		_blast(spot + Vector3(8.0, 0, -7.0), 6.0), 0.5)
	shot(Vector3(0.0, 1.5, 4.8), Vector3(0.0, 1.9, 5.4), Vector3(0, 1.6, -8.0), Vector3(0, 1.8, -10.0), 4.0, 50.0)
	cue(func() -> void: _blast(spot + Vector3(-6.0, 0, -11.0), 7.0), 0.45)
	cue(func() -> void:
		_blast(spot + Vector3(2.0, 0, -15.0), 8.0)
		play_now("faris", &"reel")
		play_now("ziad", &"reel"), 0.8)
	cue(func() -> void:                                 # the glow dies and nothing makes a sound
		var e := world.harbor.environment
		_tw().tween_property(e, "ambient_light_energy", 0.35, 0.8)
		_tw().tween_property(e, "fog_density", 0.045, 1.2)
		_tw().tween_property(e, "fog_light_color", Color(0.17, 0.075, 0.045), 1.2)
		Sfx.score({}, 0.2)
		world.harbor.ambience_level(-60.0), 1.4)
	cue(func() -> void:
		var models := ["ashen_drifter", "ashen_docker", "ashen_clerk", "ashen_stray", "ashen_spitter"]
		for i in 11:
			var at := spot + Vector3(-7.5 + i * 1.5, 0, -5.5 - (i * 7 % 5) * 1.3)
			world.fx.burst("rise", at + Vector3.UP * 0.1)
			_ghost("drifter", models[i % 5], at, spot, &"rise", 0.0, randf_range(0.55, 0.8))
		Sfx.play(&"horde", -2.0, 0.9)
		Sfx.play(&"siren", -11.0), 3.6)
	# he raises the rifle at his friend, and fires past him
	cue(func() -> void:
		(cast.faris.root as Node3D).position = spot + Vector3(-1.5, 0, 0)
		(cast.ziad.root as Node3D).position = spot + Vector3(1.5, 0, 0)
		play_now("faris", &"aim_rifle")
		play_now("ziad", &"low_rifle")
		_ghost("drifter", "ashen_docker", spot + Vector3(2.75, 0, 0.25), spot, &"walk_b", 0.2, 0.9))
	shot(Vector3(-2.3, 1.72, -0.6), Vector3(-2.2, 1.72, -0.5), Vector3(1.6, 1.45, 0.1), Vector3(1.6, 1.45, 0.1), 2.0, 34.0)
	wait(1.5)
	cue(func() -> void:
		_shot_from("faris", spot + Vector3(2.75, 1.6, 0.25))
		var g := _ghosts[-1]
		world.fx.burst("ember", g.head_position())
		g._anim.play(&"death_back", 0.05), 1.3)
	shot(Vector3(-0.4, 1.6, -1.7), Vector3(-0.5, 1.6, -1.5), Vector3(-1.5, 1.55, 0), Vector3(-1.5, 1.55, 0), 2.4, 32.0)
	line("E_4", "faris", 0.5, &"")
	shot(Vector3(0.4, 1.6, -1.7), Vector3(0.5, 1.6, -1.5), Vector3(1.5, 1.55, 0), Vector3(1.5, 1.55, 0), 2.4, 32.0)
	line("E_5", "ziad", 0.5, &"")
	# back to back, and the whole city walking in
	cue(func() -> void:
		for p: Array in [["faris", -0.24, -PI * 0.5], ["ziad", 0.24, PI * 0.5]]:
			var m: Node3D = cast[p[0]].root
			m.position = spot + Vector3(p[1], 0, 0)
			m.rotation.y = p[2]
			play_now(p[0], &"aim_rifle")
		for g in _ghosts:
			if g._anim.current_animation != "death_back":
				g._anim.play(&"walk_b", 0.3)
				_tw().tween_property(g, "global_position", g.global_position.lerp(spot, 0.35), 5.0))
	shot(Vector3(0.0, 1.5, 3.4), Vector3(0.0, 4.6, 6.2), Vector3(0, 1.4, 0), Vector3(0, 0.8, -3.5), 4.4, 44.0)
	wait(3.4)
	fade(1.0, 1.0)
	end()


func play_now(who: String, clip: StringName) -> void:
	(cast[who].anim as AnimationPlayer).play(clip, 0.15)
