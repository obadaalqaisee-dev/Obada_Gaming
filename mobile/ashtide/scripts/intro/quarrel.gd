class_name Quarrel
extends Node
## The scene the story starts from: Obada and Younis fall out on the quay and go separate ways.
## Same contract as Opening: skip() any time, and finished once, with the harbour put back.

signal finished

const SPOT := Vector3(-2.2, 0.0, 12.6)      ## where they stand, seen against the sea and the light
const GAP := 0.62                           ## half the distance between them

var world: GameWorld
var done := false
var _t := 0.0
var _cam: Camera3D
var _black: ColorRect
var _box: PanelContainer
var _who: Label
var _line: Label
var _card: Label
var _a := {}                                ## Obada: {root, anim}
var _b := {}                                ## Younis
var _cues: Array = []
var _shot := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0, 1.0]
var _tweens: Array[Tween] = []
var _shake := 0.0
var _key: OmniLight3D


static func create(w: GameWorld) -> Quarrel:
	var q := Quarrel.new()
	q.world = w
	return q


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_cam.far = 260.0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cam)
	_cam.current = true
	world.player.visible = false
	_a = _actor("faris", SPOT + Vector3(-GAP, 0, 0), PI * 0.5)
	_b = _actor("ziad", SPOT + Vector3(GAP, 0, 0), -PI * 0.5)
	_key = OmniLight3D.new()                 # firelight from the drum side, so both faces read
	_key.light_color = Color(1.0, 0.66, 0.38)
	_key.light_energy = 1.8
	_key.omni_range = 6.0
	_key.position = SPOT + Vector3(0.0, 2.3, -2.2)
	add_child(_key)
	var layer := CanvasLayer.new()
	add_child(layer)
	for top: bool in [true, false]:          # film bars
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		if top:
			bar.offset_bottom = 62
		else:
			bar.offset_top = -62
		layer.add_child(bar)
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", UIKit.box(Color(0.02, 0.03, 0.04, 0.66), 8, Color.TRANSPARENT, 0, 14))
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.modulate.a = 0.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.rtl() else Control.LAYOUT_DIRECTION_LTR
	_who = UIKit.label("", 23, UIKit.EMBER, 800)
	_line = UIKit.label("", 23)
	row.add_child(_who)
	row.add_child(_line)
	_box.add_child(row)
	layer.add_child(_box)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	_card = UIKit.label("Q_CARD", 40, UIKit.PALE, 800)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.modulate.a = 0.0
	layer.add_child(_card)
	var hint := UIKit.label("SKIP", 16, UIKit.DIM, 500)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -44
	layer.add_child(hint)
	Sfx.score({&"music_menu": 0.45}, 1.0)
	_script()


func _actor(look: String, at: Vector3, yaw: float) -> Dictionary:
	var m: Node3D = (load("res://assets/characters/%s.glb" % look) as PackedScene).instantiate()
	add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		Player.finish_material(mi)
	m.position = at
	m.rotation.y = yaw
	m.reset_physics_interpolation()
	var an: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	for n: StringName in [&"argue", &"listen", &"walk", &"idle"]:
		an.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	an.play(&"listen")
	return {"root": m, "anim": an}


func _tw() -> Tween:
	var t := create_tween()
	_tweens.append(t)
	return t


## Camera move relative to the spot: from, to, target from, target to, seconds.
func _cut(p0: Vector3, p1: Vector3, a0: Vector3, a1: Vector3, secs: float, fov := 40.0) -> void:
	_shot = [SPOT + p0, SPOT + p1, SPOT + a0, SPOT + a1, _t, secs]
	_cam.fov = fov


func _say(key: String, hero: String, secs: float) -> void:
	var by: Dictionary = _a if hero == "faris" else _b
	var other: Dictionary = _b if hero == "faris" else _a
	(by.anim as AnimationPlayer).play(&"argue", 0.35)
	(other.anim as AnimationPlayer).play(&"listen", 0.35)
	_who.text = tr(Heroes.name_key(hero)) + ":"
	_who.add_theme_color_override("font_color", ArenaMatch.COLORS[0 if hero == "faris" else 1])
	_line.text = tr(key)
	_box.reset_size()
	_box.modulate.a = 1.0
	var t := _tw()
	t.tween_interval(secs - 0.3)
	t.tween_property(_box, "modulate:a", 0.0, 0.25)


## One pushes, the other is thrown back a step.
func _shove(from: Dictionary, to: Dictionary, dir: float) -> void:
	(from.anim as AnimationPlayer).play(&"shove", 0.15)
	var t := _tw()
	t.tween_interval(0.40)
	t.tween_callback(func() -> void:
		(to.anim as AnimationPlayer).play(&"reel", 0.06)
		Sfx.at(&"punch_1", SPOT + Vector3.UP, 0.0, 0.8)
		_shake = 0.55 * Settings.camera_shake)
	t.tween_property(to.root, "position:x", (to.root as Node3D).position.x + dir * 0.42, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


func _leave(who: Dictionary, yaw: float, dir: Vector3) -> void:
	var m: Node3D = who.root
	(who.anim as AnimationPlayer).play(&"walk", 0.3)
	_tw().tween_property(m, "rotation:y", yaw, 0.7).set_trans(Tween.TRANS_SINE)
	_tw().tween_property(m, "position", m.position + dir * 7.4, 5.6)


func _script() -> void:
	_cues = [
		[0.0, func() -> void:
			_cut(Vector3(-0.5, 1.9, -7.4), Vector3(0.1, 1.55, -4.6), Vector3(0, 1.15, 0), Vector3(0, 1.3, 0), 3.4, 42.0)
			_tw().tween_property(_black, "modulate:a", 0.0, 1.2)],
		[1.6, func() -> void: _say("Q_1", "faris", 4.2)],
		[3.4, func() -> void: _cut(Vector3(1.25, 1.66, -0.75), Vector3(1.05, 1.66, -0.62), Vector3(-0.62, 1.60, 0), Vector3(-0.62, 1.62, 0), 2.6, 32.0)],
		[6.0, func() -> void:
			_say("Q_2", "ziad", 4.4)
			_cut(Vector3(-1.25, 1.66, -0.75), Vector3(-1.05, 1.66, -0.62), Vector3(0.62, 1.60, 0), Vector3(0.62, 1.62, 0), 4.4, 32.0)],
		[10.5, func() -> void:
			_say("Q_3", "faris", 3.0)
			_cut(Vector3(0.2, 1.6, -3.4), Vector3(0.35, 1.55, -3.0), Vector3(0, 1.35, 0), Vector3(0.2, 1.3, 0), 3.4, 38.0)],
		[12.2, func() -> void: _shove(_a, _b, 1.0)],
		[14.0, func() -> void:
			_say("Q_4", "ziad", 3.8)
			_cut(Vector3(-1.0, 1.5, -1.5), Vector3(-0.8, 1.55, -1.2), Vector3(0.95, 1.52, 0), Vector3(0.95, 1.58, 0), 3.8, 34.0)],
		[17.9, func() -> void:
			_say("Q_5", "faris", 4.4)
			_cut(Vector3(1.7, 1.55, -1.0), Vector3(1.5, 1.6, -0.8), Vector3(-0.62, 1.58, 0), Vector3(-0.62, 1.62, 0), 4.2, 32.0)],
		[22.4, func() -> void:
			_say("Q_6", "ziad", 3.8)
			_cut(Vector3(0.1, 1.2, -4.2), Vector3(0.1, 2.0, -6.4), Vector3(0.15, 1.3, 0), Vector3(0.1, 1.2, 0), 7.0, 40.0)],
		[24.0, func() -> void: _leave(_a, -PI * 0.5, Vector3(-1, 0, 0))],
		[25.0, func() -> void: _leave(_b, PI * 0.5, Vector3(1, 0, 0))],
		[27.2, func() -> void: Sfx.at(&"zombie_2", SPOT + Vector3(4, 0, -26), 0.0, 0.6)],
		[27.8, func() -> void: _tw().tween_property(_black, "modulate:a", 1.0, 1.0)],
		[28.9, func() -> void: _tw().tween_property(_card, "modulate:a", 1.0, 0.5)],
		[30.8, func() -> void: _tw().tween_property(_card, "modulate:a", 0.0, 0.5)],
		[31.4, finish],
	]


func _process(delta: float) -> void:
	if done:
		return
	_t += delta
	while not _cues.is_empty() and _t >= float(_cues[0][0]):
		(_cues.pop_front()[1] as Callable).call()
		if done:
			return
	var k := smoothstep(0.0, 1.0, clampf((_t - float(_shot[4])) / float(_shot[5]), 0.0, 1.0))
	_shake = maxf(0.0, _shake - delta * 1.6)
	var o := (_shot[0] as Vector3).lerp(_shot[1], k) + Vector3(sin(_t * 1.3) * 0.010, sin(_t * 1.7) * 0.008, 0)
	_cam.look_at_from_position(o + Vector3(sin(_t * 41.0), cos(_t * 37.0), 0) * 0.03 * _shake * _shake, (_shot[2] as Vector3).lerp(_shot[3], k))
	var size := _box.get_viewport_rect().size
	_box.position = Vector2((size.x - _box.size.x) * 0.5, size.y - 128)
	world.harbor.follow(_cam.global_position)


func skip() -> void:
	if _t > 0.35:
		finish()


func finish() -> void:
	if done:
		return
	done = true
	for t in _tweens:
		t.kill()
	_cues.clear()
	_black.modulate.a = 1.0
	_card.modulate.a = 0.0
	world.player.visible = true
	Settings.seen_story = true
	Settings.save_file()
	finished.emit()
