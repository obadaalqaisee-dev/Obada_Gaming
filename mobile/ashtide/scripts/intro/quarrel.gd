class_name Quarrel
extends StoryScene
## Chapter one opens here: Obada and Younis fall out on the quay and go separate ways.

const GAP := 0.62                           ## half the distance between them


static func create(w: GameWorld) -> Quarrel:
	var q := Quarrel.new()
	q.world = w
	return q


func _stage() -> void:
	spot = Vector3(-2.2, 0.0, 12.6)          # seen against the sea and the light
	_actor("faris", spot + Vector3(-GAP, 0, 0), PI * 0.5)
	_actor("ziad", spot + Vector3(GAP, 0, 0), -PI * 0.5)
	_lamp(spot + Vector3(0.0, 2.3, -2.2), Color(1.0, 0.66, 0.38), 1.8, 6.0)
	Sfx.score({&"music_menu": 0.22}, 1.0)


## One pushes, the other is thrown back a step.
func _shove(from: String, to: String, dir: float) -> void:
	(cast[from].anim as AnimationPlayer).play(&"shove", 0.15)
	var t := _tw()
	t.tween_interval(0.40)
	t.tween_callback(func() -> void:
		(cast[to].anim as AnimationPlayer).play(&"reel", 0.06)
		Sfx.at(&"punch_1", spot + Vector3.UP, 0.0, 0.8)
		_shake = 0.55)
	t.tween_property(cast[to].root, "position:x", (cast[to].root as Node3D).position.x + dir * 0.42, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _leave(who: String, yaw: float, dir: Vector3) -> void:
	var m: Node3D = cast[who].root
	(cast[who].anim as AnimationPlayer).play(&"walk", 0.3)
	_tw().tween_property(m, "rotation:y", yaw, 0.7).set_trans(Tween.TRANS_SINE)
	_tw().tween_property(m, "position", m.position + dir * 7.4, 5.6)


func _script() -> void:
	shot(Vector3(-0.5, 1.9, -7.4), Vector3(0.1, 1.55, -4.6), Vector3(0, 1.15, 0), Vector3(0, 1.3, 0), 3.6, 42.0)
	fade(0.0, 1.2)
	wait(0.4)
	cue(func() -> void: get_tree().create_timer(2.1, false).timeout.connect(func() -> void:
		if not done:
			_shot = [spot + Vector3(1.25, 1.66, -0.75), spot + Vector3(1.05, 1.66, -0.62), spot + Vector3(-0.62, 1.60, 0), spot + Vector3(-0.62, 1.62, 0), _t, 3.2]
			_cam.fov = 32.0))
	line("Q_1", "faris")
	shot(Vector3(-1.25, 1.66, -0.75), Vector3(-1.05, 1.66, -0.62), Vector3(0.62, 1.60, 0), Vector3(0.62, 1.62, 0), 5.8, 32.0)
	line("Q_2", "ziad")
	shot(Vector3(0.2, 1.6, -3.4), Vector3(0.35, 1.55, -3.0), Vector3(0, 1.35, 0), Vector3(0.2, 1.3, 0), 3.4, 38.0)
	line("Q_3", "faris", -0.6)
	cue(func() -> void: _shove("faris", "ziad", 1.0), 2.3)
	shot(Vector3(-1.0, 1.5, -1.5), Vector3(-0.75, 1.56, -1.1), Vector3(0.95, 1.52, 0), Vector3(0.95, 1.58, 0), 5.8, 34.0)
	line("Q_4", "ziad", 0.8)
	shot(Vector3(1.7, 1.55, -1.0), Vector3(1.5, 1.6, -0.8), Vector3(-0.62, 1.58, 0), Vector3(-0.62, 1.62, 0), 5.8, 32.0)
	line("Q_5", "faris")
	shot(Vector3(0.1, 1.2, -4.2), Vector3(0.1, 2.0, -6.4), Vector3(0.15, 1.3, 0), Vector3(0.1, 1.2, 0), 7.5, 40.0)
	cue(func() -> void: get_tree().create_timer(1.6, false).timeout.connect(func() -> void:
		if not done:
			_leave("faris", -PI * 0.5, Vector3(-1, 0, 0))))
	line("Q_6", "ziad", 0.2)
	cue(func() -> void: _leave("ziad", PI * 0.5, Vector3(1, 0, 0)), 1.6)
	cue(func() -> void: Sfx.at(&"wail_3", spot + Vector3(4, 0, -26), 4.0, 0.7), 1.2)
	fade(1.0, 1.0)
	card("Q_CARD")
	end()


func _strike() -> void:
	Settings.seen_story = true
	Settings.save_file()
