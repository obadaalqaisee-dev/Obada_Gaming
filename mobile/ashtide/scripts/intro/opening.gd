class_name Opening
extends Node
## The opening: the presenter's name over the night sea, a cut to silence, shapes in the warehouse, one scare.
## It borrows the menu's live harbour, so nothing extra is loaded and the title follows without a break.

signal finished

const WALK := 7.2          ## seconds the name part lasts
const EYE_Z := -20.8       ## centre line of the warehouse hall

var world: GameWorld
var calm := false
var done := false
var beat := ""             ## current part, for tests and tools
var _t := 0.0
var _cam: Camera3D
var _black: ColorRect
var _hint: Label
var _line: Label
var _name: MeshInstance3D
var _mat: ShaderMaterial
var _glint: OmniLight3D
var _loop: AudioStreamPlayer
var _ghosts: Array[Ashen] = []
var _env := {}
var _hall: Array = []
var _cues: Array = []      ## [time, Callable], in order
var _from := Vector3.ZERO
var _shake := 0.0
var _far: SpotLight3D       ## cold light on the far wall that turns figures into silhouettes
var _lunge := 0.0
var _tweens: Array[Tween] = []


static func create(w: GameWorld) -> Opening:
	var o := Opening.new()
	o.world = w
	return o


func _ready() -> void:
	calm = Settings.calm_scares
	_cam = Camera3D.new()
	_cam.fov = 48.0
	_cam.far = 260.0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_cam)
	_cam.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	_black = ColorRect.new()
	_black.color = Color(0.0, 0.0, 0.0)
	_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	_line = UIKit.label(Branding.current().line_key, 24, UIKit.EMBER, 700)
	_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_line.offset_top = 150
	_line.modulate.a = 0.0
	layer.add_child(_line)
	_hint = UIKit.label("SKIP", 17, UIKit.DIM, 500)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -52
	_hint.offset_bottom = -20
	_hint.modulate.a = 0.0
	layer.add_child(_hint)
	_loop = AudioStreamPlayer.new()
	_loop.stream = Sfx.loop(&"dread_loop")
	_loop.bus = &"Effects"
	_loop.volume_db = -60.0
	add_child(_loop)
	_loop.play()
	_store()
	_build_name()
	_script()
	_place_camera()


# ------------------------------------------------------------ set
func _store() -> void:
	var e := world.harbor.environment
	_env = {"ambient_light_energy": e.ambient_light_energy, "fog_density": e.fog_density, "fog_light_color": e.fog_light_color, "tonemap_exposure": e.tonemap_exposure}
	_env.sun = world.harbor.sun.light_energy
	_hall = world.harbor.hall
	_env.hall = _hall.map(func(f: Array) -> float: return f[1])
	e.ambient_light_energy = 0.45
	e.fog_density = 0.028
	world.harbor.sun.light_energy = 0.9
	world.harbor.ambience_level(-10.0)
	for f: Array in _hall:                      # paler lamps: shapes read better than in pure red
		(f[0] as Light3D).light_color = Color(1.0, 0.34, 0.20)
	world.player.visible = false
	Sfx.score({}, 0.1)


func _restore() -> void:
	var e := world.harbor.environment
	for k: String in ["ambient_light_energy", "fog_density", "fog_light_color", "tonemap_exposure"]:
		e.set(k, _env[k])
	world.harbor.sun.light_energy = _env.sun
	for i in _hall.size():
		_hall[i][1] = _env.hall[i]
		(_hall[i][0] as Light3D).light_color = Color(1.0, 0.10, 0.05)
	world.player.visible = true
	world.harbor.ambience_level(0.0)
	world.harbor.apply_quality()


func _build_name() -> void:
	var text := Label.new()
	text.text = Branding.current().presenter
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.add_theme_font_override("font", UIKit.figures(800))
	text.add_theme_font_size_override("font_size", 150)
	var px := text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 150)
	var vp := SubViewport.new()                  # drawn once, then only a texture
	vp.size = Vector2i(px) + Vector2i(40, 20)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.size = vp.size
	vp.add_child(back)
	text.position = Vector2(20, 10)
	vp.add_child(text)
	add_child(vp)
	_name = MeshInstance3D.new()
	var q := QuadMesh.new()
	var ratio := float(vp.size.x) / vp.size.y
	q.size = Vector2(9.4, 9.4 / ratio)           # any name fills the same width
	_name.mesh = q
	_name.rotation.y = PI
	_name.position = Vector3(0.0, 2.6, 15.6)
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/name.gdshader")
	_mat.set_shader_parameter("mask", vp.get_texture())
	_mat.set_shader_parameter("noise_tex", load("res://assets/textures/noise.png"))
	_mat.set_shader_parameter("aspect", ratio)
	_name.material_override = _mat
	_name.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_name)
	_glint = OmniLight3D.new()                   # a lamp carried past the letters
	_glint.light_color = Color(1.0, 0.72, 0.44)
	_glint.light_energy = 5.0
	_glint.omni_range = 5.0
	add_child(_glint)


func _ghost(kind: String, model: String, pos: Vector3, face: Vector3, anim: StringName, at := 0.0, speed := 1.0) -> Ashen:
	var d := (load("res://data/enemies/%s.tres" % kind) as EnemyData).duplicate() as EnemyData
	d.models = [load("res://assets/characters/%s.glb" % model)] as Array[PackedScene]
	var a := Ashen.create(d)
	a.fx = world.fx
	add_child(a)
	a.set_physics_process(false)
	a.global_position = pos
	a.reset_physics_interpolation()
	var to := face - pos
	a._model.rotation.y = atan2(to.x, to.z)
	a._anim.play(anim, 0.0, speed)
	a._anim.seek(at, true)
	_ghosts.append(a)
	return a


func _tw() -> Tween:
	var t := create_tween()
	_tweens.append(t)
	return t


func _dim_hall(i: int, to: float, time: float) -> void:
	_tw().tween_method(func(v: float) -> void: _hall[i][1] = v, float(_hall[i][1]), to, time)


# ------------------------------------------------------------ timeline
func _script() -> void:
	_cues = [
		[0.0, func() -> void:
			beat = "name"
			_tw().tween_property(_loop, "volume_db", -14.0, 2.0)
			_tw().tween_property(_black, "modulate:a", 0.0, 2.2)
			_tw().tween_property(_hint, "modulate:a", 0.8, 0.8).set_delay(0.8)],
		[0.5, func() -> void: Sfx.play(&"name_swell", -3.0)],
		[1.5, func() -> void:
			_tw().tween_method(func(v: float) -> void: _mat.set_shader_parameter("reveal", v), -0.3, 1.4, 2.7).set_trans(Tween.TRANS_SINE)],
		[2.8, func() -> void: _tw().tween_property(_line, "modulate:a", 0.9, 1.2)],
		# the sound is cut, not faded: the name falls apart in silence
		[5.6, func() -> void:
			beat = "silence"
			Sfx.hush()
			_loop.volume_db = -60.0
			world.harbor.ambience_level(-60.0)
			_tw().tween_property(_line, "modulate:a", 0.0, 0.25)
			_tw().tween_property(_hint, "modulate:a", 0.0, 0.4)
			_tw().tween_method(func(v: float) -> void: _mat.set_shader_parameter("crumble", v), 0.0, 1.0, 1.3)
			for i in 5:
				world.fx.burst("ember", _name.position + Vector3(-2.6 + i * 1.3, 0, -0.2), Vector3.UP)],
		[6.6, func() -> void: _tw().tween_property(_black, "modulate:a", 1.0, 0.45)],
		[WALK + 0.5, _enter_hall],
		[8.0, func() -> void: _tw().tween_property(_black, "modulate:a", 0.0, 1.1)],
		[8.9, func() -> void: Sfx.at(&"creak", Vector3(-6, 2, -20), -3.0, 0.9)],
		# first shape: far left, there for a moment, gone when its lamp recovers
		[9.7, func() -> void: _ghost("drifter", "ashen_drifter", Vector3(-3.6, 0, -22.5), Vector3(16, 0, EYE_Z), &"idle", 0.4, 0.5)],
		[10.7, func() -> void: _dim_hall(1, 0.0, 0.35)],
		[11.15, func() -> void:
			_clear_ghosts()
			_dim_hall(1, 2.6, 0.7)
			Sfx.at(&"drag_step", Vector3(8, 0, -19), -4.0, 0.9)],
		# second: something crosses the far doorway light
		[11.9, func() -> void:
			var g := _ghost("drifter", "ashen_docker", Vector3(-6.5, 0, -23.2), Vector3(-6.5, 0, -10), &"walk_a", 0.0, 1.5)
			_tw().tween_property(g, "global_position:z", -18.2, 2.9)
			Sfx.at(&"drag_step", g.global_position, 0.0, 0.8)],
		[12.8, func() -> void: Sfx.at(&"drag_step", Vector3(-7, 0, -19), 0.0, 0.75)],
		# third: much nearer on the right, turned away
		[13.5, func() -> void: _ghost("drifter", "ashen_stray", Vector3(2.7, 0, -18.7), Vector3(-6, 0, -20.0), &"idle", 1.6, 0.6)],
		[14.3, func() -> void: Sfx.at(&"zombie_3", Vector3(9, 1.5, -18.5), -8.0, 0.6)],
		# the lamps die from the far end toward the camera
		[14.9, func() -> void:
			beat = "dark"
			_tw().tween_property(_loop, "volume_db", -60.0, 1.2)
			_dim_hall(0, 0.0, 0.2)
			_tw().tween_property(_far, "light_energy", 0.0, 0.25)
			Sfx.at(&"lights_out", Vector3(-12, 2, -20), 0.0, 1.0)],
		[15.6, func() -> void:
			_dim_hall(1, 0.0, 0.2)
			Sfx.at(&"lights_out", Vector3(3, 2, -20), 1.0, 0.92)],
		[16.3, func() -> void:
			_dim_hall(2, 0.0, 0.2)
			Sfx.at(&"lights_out", Vector3(12, 2, -20), 2.0, 0.85)
			_tw().tween_property(_black, "modulate:a", 0.86, 0.5)],
		[16.7, func() -> void:
			_clear_ghosts()
			Sfx.play(&"near_breath", 1.0)],
		[18.5, _scare],
		[19.25 if not calm else 20.6, func() -> void:
			_black.modulate.a = 1.0
			_clear_ghosts()],
		[20.3 if not calm else 21.4, finish],
	]


func _enter_hall() -> void:
	beat = "hall"
	_far = SpotLight3D.new()
	_far.light_color = Color(0.62, 0.78, 0.92)
	_far.light_energy = 9.0
	_far.spot_range = 11.0
	_far.spot_angle = 62.0
	add_child(_far)
	_far.look_at_from_position(Vector3(-13.2, 2.8, EYE_Z), Vector3(-18.0, 1.3, EYE_Z))
	_name.visible = false
	_glint.visible = false
	_cam.fov = 54.0
	var e := world.harbor.environment
	e.ambient_light_energy = 0.16
	e.fog_density = 0.035
	e.fog_light_color = Color(0.075, 0.06, 0.065)
	world.harbor.sun.light_energy = 0.25
	for f: Array in _hall:
		f[1] = 2.6
	_loop.volume_db = -30.0
	_tw().tween_property(_loop, "volume_db", -7.0, 6.5)


func _scare() -> void:
	beat = "scare"
	var o := _cam.global_position
	var f := -_cam.global_basis.z
	var at := o + Vector3(f.x, 0, f.z).normalized() * (0.95 if not calm else 2.7)
	at.y = 0.0
	var g := _ghost("drifter", "ashen_drifter", at, o, &"walk_b" if not calm else &"idle", 0.3, 1.6 if not calm else 0.4)
	for m in g._meshes:
		m.set_instance_shader_parameter("heat", 0.55)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.45, 0.22)
	l.omni_range = 5.0
	l.position = o + Vector3(0.0, -0.45, -0.35)          # from below, like a dropped torch
	add_child(l)
	if calm:
		_tw().tween_property(_black, "modulate:a", 0.0, 1.0)
		l.light_energy = 0.0
		_tw().tween_property(l, "light_energy", 1.6, 1.2)
		Sfx.play(&"scare", -20.0, 0.6)
		return
	_black.modulate.a = 0.0
	l.light_energy = 3.4
	_shake = 1.0
	_lunge = 1.0
	Sfx.play(&"scare", 1.0)
	Settings.buzz(180)


func _clear_ghosts() -> void:
	for g in _ghosts:
		g.queue_free()
	_ghosts.clear()


func _process(delta: float) -> void:
	if done:
		return
	_t += delta
	while not _cues.is_empty() and _t >= float(_cues[0][0]):
		(_cues.pop_front()[1] as Callable).call()
		if done:
			return
	_shake = maxf(0.0, _shake - delta * 1.3)
	_place_camera()
	if beat == "scare" and not calm and not _ghosts.is_empty():
		# the face is carried to the lens: position follows the head, so the pose never misses the frame
		_lunge = maxf(0.0, _lunge - delta * 2.4)
		var f := -_cam.global_basis.z
		var want := _cam.global_position + f * lerpf(0.50, 1.7, _lunge * _lunge) + Vector3(0, 0.05, 0)
		_ghosts[0].global_position += want - _ghosts[0].head_position()
		_ghosts[0].reset_physics_interpolation()
	if world.harbor:
		world.harbor.follow(_cam.global_position)


func _place_camera() -> void:
	if beat != "hall" and beat != "dark" and beat != "scare":
		var k := smoothstep(0.0, 1.0, clampf(_t / WALK, 0.0, 1.0))
		_cam.look_at_from_position(Vector3(-1.5, 1.55, 6.6).lerp(Vector3(0.7, 1.95, 7.8), k), Vector3(0.0, 2.55, 15.6))
		_glint.position = Vector3(lerpf(5.6, -5.6, clampf((_t - 1.4) / 4.2, 0.0, 1.0)), 2.9, 13.9)
		return
	var k := (_t - WALK) / 11.0
	var sway := Vector3(0, sin(_t * 1.9) * 0.018, sin(_t * 0.95) * 0.03)
	var o := Vector3(8.2 - 2.0 * k, 1.58, EYE_Z) + sway
	_cam.look_at_from_position(o, o + Vector3(-6.0, -0.12, 0.35 * sin(_t * 0.5)))
	var s := _shake * _shake * Settings.camera_shake * (0.0 if calm else 1.0)
	_cam.rotate_object_local(Vector3.FORWARD, sin(_t * 41.0) * 0.035 * s)
	_cam.rotate_object_local(Vector3.RIGHT, sin(_t * 33.0) * 0.03 * s)


func skip() -> void:
	if _t > 0.35:
		finish()


## Puts the harbour back exactly as it was, whether the opening ended or was skipped.
func finish() -> void:
	if done:
		return
	done = true
	beat = ""
	for t in _tweens:
		t.kill()
	_cues.clear()
	_clear_ghosts()
	_black.modulate.a = 1.0
	_hint.visible = false
	_line.visible = false
	_loop.stop()
	Sfx.hush()
	_restore()
	finished.emit()
