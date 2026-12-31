class_name LastGate
extends StoryScene
## After the caller falls: Younis on the wrong side of the second gate, and Obada's hand on it.
## ending "" stops at the question; "close" and "enter" play what follows the answer.

const DOOR := Vector3(3.0, 0.0, -17.1)

var ending := ""
var _gate: Node3D


static func create(w: GameWorld, how := "") -> LastGate:
	var s := LastGate.new()
	s.world = w
	s.ending = how
	return s


func _stage() -> void:
	spot = DOOR
	_gate = Node3D.new()
	var slab := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(3.5, 3.2, 0.14)
	slab.mesh = b
	slab.material_override = world.harbor._surface("plate", 0.5, Color(0.42, 0.40, 0.40))
	_gate.add_child(slab)
	add_child(_gate)
	_gate.position = DOOR + Vector3(0, 4.1, 0.2)
	_gate.reset_physics_interpolation()
	_actor("faris", DOOR + Vector3(-0.5, 0, 2.3), PI)
	_actor("ziad", DOOR + Vector3(0.35, 0, -1.5), 0.0)
	var k := _ghost("caller", "ashen_caller", DOOR + Vector3(-0.75, 0, -2.4), DOOR + Vector3(0, 0, 4), &"rise", 1.02)
	k._anim.pause()                                  # on his knees
	_lamp(DOOR + Vector3(0.0, 2.6, -3.0), Color(1.0, 0.16, 0.07), 4.0, 9.0)
	_lamp(DOOR + Vector3(-1.6, 2.4, 3.6), Color(0.70, 0.80, 1.0), 1.8, 7.0)
	world.harbor.environment.ambient_light_energy = 0.42
	world.harbor.environment.fog_density = 0.022
	Sfx.score({&"music_menu": 0.25}, 2.0)
	world.harbor.ambience_level(-12.0)


func _script() -> void:
	match ending:
		"close": _close()
		"enter": _enter()
		_: _question()


func _question() -> void:
	shot(Vector3(-0.2, 1.7, 5.4), Vector3(-0.1, 1.6, 4.0), Vector3(0, 1.1, -1.5), Vector3(-0.2, 1.0, -1.8), 5.0, 42.0)
	fade(0.0, 1.4)
	shot(Vector3(0.35, 1.0, -0.8), Vector3(0.1, 0.95, -1.0), Vector3(-0.75, 0.75, -2.4), Vector3(-0.75, 0.8, -2.4), 5.0, 34.0)
	line("G_1", KANAN, 0.8, &"")
	shot(Vector3(-0.35, 1.68, 0.4), Vector3(-0.1, 1.66, 0.1), Vector3(0.35, 1.6, -1.5), Vector3(0.35, 1.62, -1.5), 9.0, 32.0)
	line("G_2", "ziad", 0.7)
	shot(Vector3(0.2, 1.66, 0.5), Vector3(0.0, 1.66, 0.8), Vector3(-0.5, 1.6, 2.3), Vector3(-0.5, 1.62, 2.3), 5.0, 30.0)
	line("G_3", "ziad", 0.9, &"listen")
	fade(1.0, 0.8)
	end()


## Wrath: the gate comes down, and the light keeps one man.
func _close() -> void:
	shot(Vector3(0.2, 1.66, 0.5), Vector3(0.1, 1.66, 0.7), Vector3(-0.5, 1.6, 2.3), Vector3(-0.5, 1.6, 2.3), 4.0, 28.0)
	fade(0.0, 0.8)
	line("A_1", "faris", 0.6, &"listen")
	shot(Vector3(-0.9, 1.6, 4.6), Vector3(-0.6, 1.5, 4.0), Vector3(0.1, 1.2, -1.5), Vector3(0.1, 1.2, -1.0), 4.0, 38.0)
	cue(func() -> void:
		Sfx.at(&"creak", DOOR + Vector3.UP * 2, 6.0, 0.8)
		_tw().tween_property(_gate, "position:y", 1.55, 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN), 2.6)
	cue(func() -> void:
		Sfx.at(&"drum_hit", DOOR, 6.0)
		_shake = 0.8
		Sfx.score({}, 0.3), 2.0)
	fade(1.0, 1.2)
	cue(func() -> void:                                 # alone on the quay
		spot = Vector3(-6.0, 0, 14.4)
		(cast.faris.root as Node3D).position = spot
		(cast.faris.root as Node3D).rotation.y = 0.0
		(cast.faris.root as Node3D).reset_physics_interpolation()
		(cast.faris.anim as AnimationPlayer).play(&"listen")
		(cast.ziad.root as Node3D).visible = false
		world.harbor.environment.ambient_light_energy = 0.7
		world.harbor.ambience_level(0.0)
		Sfx.score({&"music_menu": 0.6}, 3.0)
		_shot = [spot + Vector3(1.2, 1.9, -5.2), spot + Vector3(0.6, 1.7, -3.2), spot + Vector3(0, 1.4, 0), spot + Vector3(0.4, 1.6, 4), _t, 8.0]
		_cam.fov = 40.0, 0.2)
	fade(0.0, 1.6)
	wait(2.6)
	_last_words("END_CLOSE")


## The promise: he goes in after him.
func _enter() -> void:
	shot(Vector3(0.2, 1.66, 0.5), Vector3(0.1, 1.66, 0.7), Vector3(-0.5, 1.6, 2.3), Vector3(-0.5, 1.6, 2.3), 4.0, 28.0)
	fade(0.0, 0.8)
	line("B_1", "faris", 0.3)
	shot(Vector3(-1.5, 1.6, 4.4), Vector3(-1.0, 1.6, 3.0), Vector3(0, 1.3, 0), Vector3(0, 1.3, -1.4), 3.6, 38.0)
	cue(func() -> void:
		(cast.faris.anim as AnimationPlayer).play(&"walk", 0.25)
		_tw().tween_property(cast.faris.root, "position", DOOR + Vector3(-0.35, 0, -0.75), 2.6), 2.7)
	cue(func() -> void:
		(cast.faris.anim as AnimationPlayer).play(&"listen", 0.3)
		_tw().tween_property(cast.faris.root, "rotation:y", PI * 0.82, 0.5))
	shot(Vector3(-1.1, 1.66, 0.25), Vector3(-0.9, 1.66, 0.1), Vector3(0.35, 1.6, -1.5), Vector3(0.35, 1.62, -1.5), 3.0, 32.0)
	line("B_2", "ziad", 0.5, &"listen")
	line("B_3", "faris", 0.6, &"")
	cue(func() -> void: Sfx.play(&"ship_horn", -4.0), 1.0)
	shot(Vector3(0.4, 1.9, 9.0), Vector3(0.2, 2.2, 10.5), Vector3(0, 1.4, 0), Vector3(0, 1.8, 0), 4.5, 46.0)
	cue(func() -> void:
		cast.faris.root.visible = false
		cast.ziad.root.visible = false
		world.fx.camera = _cam
		world.fx.explode(DOOR + Vector3(-0.6, 0.4, -1.5), 7.0)
		world.fx.explode(DOOR + Vector3(1.2, 0.2, 0.4), 6.0)
		_shake = 1.0
		Sfx.score({}, 0.2)
		for g in _ghosts:
			g.visible = false, 2.2)
	cue(func() -> void:                                 # two shapes out of the smoke
		for p: Array in [["faris", -0.55], ["ziad", 0.55]]:
			var m: Node3D = cast[p[0]].root
			m.visible = true
			m.position = DOOR + Vector3(p[1], 0, 0.4)
			m.rotation.y = 0.0
			m.reset_physics_interpolation()
			(cast[p[0]].anim as AnimationPlayer).play(&"walk", 0.0, 0.9)
			_tw().tween_property(m, "position:z", DOOR.z + 6.0, 5.2)
		Sfx.score({&"music_menu": 0.7}, 3.0), 4.4)
	fade(1.0, 1.0)
	cue(func() -> void:
		spot = Vector3(-6.0, 0, 14.4)
		for p: Array in [["faris", -0.5], ["ziad", 0.5]]:
			var m: Node3D = cast[p[0]].root
			m.position = spot + Vector3(p[1], 0, 0)
			m.rotation.y = 0.0
			m.reset_physics_interpolation()
			(cast[p[0]].anim as AnimationPlayer).play(&"listen")
		_shot = [spot + Vector3(1.2, 1.9, -5.4), spot + Vector3(0.4, 1.7, -3.6), spot + Vector3(0, 1.4, 0), spot + Vector3(0.4, 1.6, 4), _t, 8.0]
		_cam.fov = 40.0, 0.3)
	fade(0.0, 1.6)
	wait(1.6)
	_last_words("END_ENTER")


## Both endings stop on the same radio.
func _last_words(key: String) -> void:
	cue(func() -> void: Sfx.score({}, 0.1), 0.9)
	line("Z_1", KANAN, 0.5, &"")
	cue(func() -> void:
		_black.modulate.a = 1.0
		Sfx.play(&"drum_hit", 0.0), 0.8)
	card(key, 3.6)
	end()
