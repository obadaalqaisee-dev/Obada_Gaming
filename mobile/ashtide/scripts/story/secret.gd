class_name Secret
extends StoryScene
## Chapter four: a dead brother's voice from under the warehouse, and what Younis never said.

const GAP := 0.66


static func create(w: GameWorld) -> Secret:
	var s := Secret.new()
	s.world = w
	return s


func _stage() -> void:
	spot = Vector3(3.0, 0.0, -11.6)            # facing the warehouse door that glows red
	_actor("faris", spot + Vector3(-GAP, 0, 0), PI * 0.8)
	_actor("ziad", spot + Vector3(GAP, 0, 0), -PI * 0.8)
	_lamp(spot + Vector3(0, 2.4, 2.2), Color(0.66, 0.78, 1.0), 1.5, 7.0)
	_lamp(spot + Vector3(0, 2.0, -5.0), Color(1.0, 0.18, 0.08), 3.0, 9.0)
	world.harbor.environment.ambient_light_energy = 0.5
	world.harbor.environment.fog_density = 0.024
	Sfx.score({}, 1.0)
	world.harbor.ambience_level(-14.0)


func _script() -> void:
	shot(Vector3(-1.6, 1.7, 5.6), Vector3(-0.6, 1.65, 4.0), Vector3(0, 1.35, 0), Vector3(0, 1.45, -1.0), 6.0, 40.0)
	fade(0.0, 1.4)
	line("S_1", KANAN, 0.9, &"")
	shot(Vector3(0.35, 1.66, -1.15), Vector3(0.2, 1.66, -1.0), Vector3(-GAP, 1.6, 0), Vector3(-GAP, 1.62, 0), 3.0, 32.0)
	line("S_2", "faris", 0.3)
	shot(Vector3(-0.35, 1.66, -1.15), Vector3(-0.25, 1.66, -1.0), Vector3(GAP, 1.6, 0), Vector3(GAP, 1.62, 0), 5.0, 32.0)
	line("S_3", "ziad", 0.4)
	cue(func() -> void:                                 # they turn to each other
		_tw().tween_property(cast.faris.root, "rotation:y", PI * 0.5, 0.6)
		_tw().tween_property(cast.ziad.root, "rotation:y", -PI * 0.5, 0.9))
	shot(Vector3(0.1, 1.55, 3.2), Vector3(0.0, 1.55, 2.8), Vector3(0, 1.4, 0), Vector3(0, 1.45, 0), 3.0, 36.0)
	line("S_4", "faris", 0.7)
	shot(Vector3(-0.95, 1.68, 0.85), Vector3(-0.55, 1.66, 0.75), Vector3(GAP, 1.6, 0), Vector3(GAP, 1.62, 0), 12.0, 30.0)
	line("S_5", "ziad", 0.9)
	shot(Vector3(1.05, 1.66, 0.75), Vector3(0.75, 1.64, 0.7), Vector3(-GAP, 1.6, 0), Vector3(-GAP, 1.6, 0), 6.5, 28.0)   # on the one who has to hear it
	line("S_6", "ziad", 1.2, &"listen")
	line("S_7", "faris", 0.7, &"listen")
	shot(Vector3(-0.8, 1.62, 0.75), Vector3(-0.7, 1.62, 0.7), Vector3(GAP, 1.56, 0), Vector3(GAP, 1.58, 0), 3.0, 28.0)
	line("S_8", "ziad", 1.0, &"listen")
	cue(func() -> void:
		_tw().tween_property(cast.faris.root, "rotation:y", PI, 0.9)
		_tw().tween_property(cast.ziad.root, "rotation:y", -PI, 1.4))
	shot(Vector3(-0.4, 1.5, -2.6), Vector3(0.0, 1.45, -3.2), Vector3(0, 1.5, 0), Vector3(0, 1.5, 0), 6.0, 38.0)
	line("S_9", "faris", 0.6, &"listen")
	cue(func() -> void:
		for w: String in cast:
			(cast[w].anim as AnimationPlayer).play(&"walk", 0.3)
			_tw().tween_property(cast[w].root, "position:z", spot.z - 5.0, 4.2)
		Sfx.at(&"wail_2", spot + Vector3(0, 1, -10), 4.0, 0.6))
	shot(Vector3(0.0, 1.5, 4.2), Vector3(0.0, 1.9, 5.4), Vector3(0, 1.4, -2.0), Vector3(0, 1.4, -5.0), 4.2, 40.0)
	wait(2.8)
	fade(1.0, 1.0)
	end()
