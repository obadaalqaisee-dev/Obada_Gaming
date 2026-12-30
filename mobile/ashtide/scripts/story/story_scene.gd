class_name StoryScene
extends Node
## Base for acted scenes in the harbour. A scene lists its cues once; lines take as long as their recording.
## Spoken in English with Arabic subtitles whatever the menu language is.
## Contract: skip() any time, finished once, and the harbour is put back.

signal finished

const NORA := "nora"
const KANAN := "kanan"

var world: GameWorld
var spot := Vector3.ZERO                    ## camera moves are relative to this
var done := false
var cast := {}                              ## name -> {root, anim, gun}
var _t := 0.0
var _cur := 0.0                             ## where the next cue goes while the script is written
var _cues: Array = []
var _cam: Camera3D
var _black: ColorRect
var _box: PanelContainer
var _who: Label
var _line: Label
var _small: Label                           ## the English words, for English menus
var _card: Label
var _voice: AudioStreamPlayer
var _shot := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.0, 1.0]
var _tweens: Array[Tween] = []
var _shake := 0.0
var _ghosts: Array[Ashen] = []
var _env := {}
var _box_tw: Tween
var _lines := 0                             ## how many the script holds


# ------------------------------------------------------------ for each scene to fill in
func _stage() -> void:
	pass


func _script() -> void:
	pass


func _strike() -> void:
	pass


# ------------------------------------------------------------ set
func _ready() -> void:
	var e := world.harbor.environment
	for k: String in ["ambient_light_energy", "ambient_light_color", "fog_density", "fog_light_color", "tonemap_exposure"]:
		_env[k] = e.get(k)
	_env.sun = world.harbor.sun.light_energy
	_env.hall = world.harbor.hall.map(func(f: Array) -> float: return f[1])
	_cam = Camera3D.new()
	_cam.far = 260.0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cam)
	_cam.current = true
	for p in world.people:
		p.visible = false
	world.player.visible = false
	var layer := CanvasLayer.new()
	add_child(layer)
	for top: bool in [true, false]:           # film bars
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
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_who = UIKit.label("", 23, UIKit.EMBER, 800)
	_line = UIKit.label("", 23)
	_small = UIKit.label("", 16, UIKit.DIM, 500)
	for l: Label in [_who, _line, _small]:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_small.visible = not Loc.rtl()
	row.add_child(_who)
	row.add_child(_line)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.add_child(row)
	col.add_child(_small)
	_box.add_child(col)
	layer.add_child(_box)
	_black = ColorRect.new()
	_black.color = Color.BLACK
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	_card = UIKit.label("", 38, UIKit.PALE, 800)
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_card.modulate.a = 0.0
	layer.add_child(_card)
	var hint := UIKit.label("SKIP", 16, UIKit.DIM, 500)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -44
	layer.add_child(hint)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"Effects"
	_voice.volume_db = 3.0
	add_child(_voice)
	world.harbor.ambience_level(-5.0)
	_stage()
	_script()


## A hero on set. armed puts the rifle in his hands.
func _actor(look: String, at: Vector3, yaw: float, armed := false) -> Dictionary:
	var m: Node3D = (load("res://assets/characters/%s.glb" % look) as PackedScene).instantiate()
	add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		Player.finish_material(mi)
	m.position = at
	m.rotation.y = yaw
	m.reset_physics_interpolation()
	var an: AnimationPlayer = m.find_child("AnimationPlayer", true, false)
	for n: StringName in [&"argue", &"listen", &"walk", &"idle", &"aim_rifle", &"low_rifle"]:
		an.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	an.play(&"low_rifle" if armed else &"listen")
	var gun: Node3D = null
	if armed:
		var hold := BoneAttachment3D.new()
		hold.bone_name = "weapon_r"
		(m.find_child("Skeleton3D", true, false) as Skeleton3D).add_child(hold)
		gun = Node3D.new()
		gun.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), Vector3.ZERO)
		gun.add_child((load("res://assets/models/rifle.glb") as PackedScene).instantiate())
		hold.add_child(gun)
	var a := {"root": m, "anim": an, "gun": gun}
	cast[look] = a
	return a


func _ghost(kind: String, model: String, pos: Vector3, face: Vector3, anim: StringName, at := 0.0, speed := 1.0) -> Ashen:
	var d := (load("res://data/enemies/%s.tres" % kind) as EnemyData).duplicate() as EnemyData
	d.models = [load("res://assets/characters/%s.glb" % model)] as Array[PackedScene]
	var a := Ashen.create(d)
	a.fx = world.fx
	add_child(a)
	a.set_physics_process(false)
	a.collision_layer = 0
	a.global_position = pos
	a.reset_physics_interpolation()
	var to := face - pos
	a._model.rotation.y = atan2(to.x, to.z)
	a._anim.play(anim, 0.0, speed)
	a._anim.seek(at, true)
	_ghosts.append(a)
	return a


func _lamp(at: Vector3, color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.position = at
	add_child(l)
	return l


# ------------------------------------------------------------ writing the timeline
func cue(what: Callable, then := 0.0) -> void:
	_cues.append([_cur, what])
	_cur += then


func wait(secs: float) -> void:
	_cur += secs


## A spoken line. Later cues start after it, plus gap; a negative gap lets them overlap its end.
func line(key: String, who: String, gap := 0.45, clip := &"argue") -> void:
	_lines += 1
	var secs := 2.5
	var s := Sfx.voice(key)
	if s:
		secs = s.get_length() - 0.7        # recordings carry a tail of echo
	cue(func() -> void: _say(key, who, s, secs + 0.5, clip))
	_cur += secs + gap


func shot(p0: Vector3, p1: Vector3, a0: Vector3, a1: Vector3, secs: float, fov := 36.0) -> void:
	cue(func() -> void:
		_shot = [spot + p0, spot + p1, spot + a0, spot + a1, _t, secs]
		_cam.fov = fov)


func fade(to: float, secs: float) -> void:
	cue(func() -> void: _tw().tween_property(_black, "modulate:a", to, secs), secs)


func card(key: String, hold := 2.0) -> void:
	cue(func() -> void:
		_card.text = key
		var t := _tw()
		t.tween_property(_card, "modulate:a", 1.0, 0.5)
		t.tween_interval(hold)
		t.tween_property(_card, "modulate:a", 0.0, 0.5), hold + 1.1)


func play(who: String, clip: StringName, blend := 0.3, speed := 1.0) -> void:
	cue(func() -> void: (cast[who].anim as AnimationPlayer).play(clip, blend, speed))


func end() -> void:
	cue(finish)


# ------------------------------------------------------------ running it
func _tw() -> Tween:
	var t := create_tween()
	_tweens.append(t)
	return t


func _say(key: String, who: String, s: AudioStream, secs: float, clip: StringName) -> void:
	if cast.has(who) and clip != &"":
		(cast[who].anim as AnimationPlayer).play(clip, 0.35)
		if clip == &"argue":
			for o: String in cast:
				if o != who and (cast[o].anim as AnimationPlayer).current_animation == "argue":
					(cast[o].anim as AnimationPlayer).play(&"listen", 0.35)
	var name_key := "NORA" if who == NORA else ("KANAN" if who == KANAN else Heroes.name_key(who))
	_who.text = Loc.T[name_key][0] + ":"
	_who.add_theme_color_override("font_color", {NORA: UIKit.EMBER, KANAN: UIKit.BAD, "faris": ArenaMatch.COLORS[0]}.get(who, ArenaMatch.COLORS[1]))
	_line.text = Loc.T[key][0]
	_small.text = Loc.T[key][1]
	if s:
		_voice.stream = s
		_voice.play()
	_box.reset_size()
	_box.modulate.a = 1.0
	if _box_tw:                                # the line before must not fade this one out
		_box_tw.kill()
	_box_tw = _tw()
	var t := _box_tw
	t.tween_interval(secs)
	t.tween_property(_box, "modulate:a", 0.0, 0.25)


func _process(delta: float) -> void:
	if done:
		return
	_t += delta
	while not _cues.is_empty() and _t >= float(_cues[0][0]):
		(_cues.pop_front()[1] as Callable).call()
		if done:
			return
	var k := smoothstep(0.0, 1.0, clampf((_t - float(_shot[4])) / float(_shot[5]), 0.0, 1.0))
	_shake = maxf(0.0, _shake - delta * 1.3)
	var o := (_shot[0] as Vector3).lerp(_shot[1], k) + Vector3(sin(_t * 1.3) * 0.010, sin(_t * 1.7) * 0.008, 0)
	var at := (_shot[2] as Vector3).lerp(_shot[3], k)
	if o.distance_to(at) > 0.05:
		_cam.look_at_from_position(o + Vector3(sin(_t * 41.0), cos(_t * 37.0), 0) * 0.05 * _shake * _shake * Settings.camera_shake, at)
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
	_voice.stop()
	_black.modulate.a = 1.0
	_card.modulate.a = 0.0
	for g in _ghosts:
		g.queue_free()
	_ghosts.clear()
	_strike()
	var e := world.harbor.environment
	for k: String in ["ambient_light_energy", "ambient_light_color", "fog_density", "fog_light_color", "tonemap_exposure"]:
		e.set(k, _env[k])
	world.harbor.sun.light_energy = _env.sun
	for i in world.harbor.hall.size():
		world.harbor.hall[i][1] = _env.hall[i]
	world.harbor.ambience_level(0.0)
	for p in world.people:
		p.visible = true
	world.player.visible = true
	finished.emit()
