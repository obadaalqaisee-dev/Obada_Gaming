class_name FX
extends Node3D
## Pooled combat effects: sparks, ash bursts, tracers, muzzle flashes, explosions, decals.

const TEX := "res://assets/textures/"

var camera: Camera3D
var shake := 0.0
var _pools := {}
var _lights: Array[OmniLight3D] = []
var _li := 0
var _tracers: Array[MeshInstance3D] = []
var _ti := 0
var _decals: Array[Decal] = []
var _di := 0
var _flashes: Array[MeshInstance3D] = []
var _fi := 0


func _ready() -> void:
	var q: float = Settings.preset().particles
	_pools["spark"] = _pool(8, func() -> CPUParticles3D: return _burst("streak", maxi(4, int(9 * q)), 0.32, 7.0, 55.0, Vector3(0, -14, 0), 0.10, 0.02, Color(1, 0.75, 0.35), Color(1, 0.25, 0.05, 0), true, true))
	_pools["dust"] = _pool(8, func() -> CPUParticles3D: return _burst("puff", maxi(2, int(4 * q)), 0.65, 1.4, 45.0, Vector3(0, 0.5, 0), 0.28, 0.75, Color(0.36, 0.36, 0.37, 0.5), Color(0.3, 0.3, 0.3, 0), false, false))
	_pools["ash"] = _pool(10, func() -> CPUParticles3D: return _burst("puff", maxi(3, int(7 * q)), 0.55, 2.4, 60.0, Vector3(0, -3.0, 0), 0.16, 0.42, Color(0.07, 0.065, 0.065, 0.9), Color(0.05, 0.05, 0.05, 0), false, false))
	_pools["ember"] = _pool(10, func() -> CPUParticles3D: return _burst("glow", maxi(5, int(12 * q)), 0.8, 3.0, 75.0, Vector3(0, -3.5, 0), 0.055, 0.01, Color(1, 0.45, 0.1), Color(1, 0.12, 0.0, 0), true, false))
	_pools["rise"] = _pool(6, func() -> CPUParticles3D: return _burst("puff", maxi(6, int(16 * q)), 1.4, 1.8, 80.0, Vector3(0, 0.3, 0), 0.5, 1.6, Color(0.16, 0.155, 0.155, 0.6), Color(0.1, 0.1, 0.1, 0), false, false))
	_pools["fireball"] = _pool(4, func() -> CPUParticles3D: return _burst("puff", maxi(9, int(20 * q)), 0.65, 6.5, 180.0, Vector3(0, 4, 0), 0.9, 3.0, Color(1, 0.62, 0.2, 0.95), Color(0.5, 0.06, 0.0, 0), true, false))
	_pools["smoke"] = _pool(4, func() -> CPUParticles3D: return _burst("puff", maxi(6, int(14 * q)), 2.6, 3.0, 70.0, Vector3(0, 1.8, 0), 1.2, 3.8, Color(0.05, 0.05, 0.055, 0.75), Color(0.05, 0.05, 0.05, 0), false, false))
	for i in 4:
		var l := OmniLight3D.new()
		l.light_energy = 0.0
		l.omni_range = 9.0
		l.visible = false
		add_child(l)
		_lights.append(l)
	var tm := _mat("streak", true)
	tm.albedo_color = Color(1, 0.78, 0.45, 0.8)
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	qm.orientation = PlaneMesh.FACE_Y
	for i in 18:
		var t := MeshInstance3D.new()
		t.mesh = qm
		t.material_override = tm
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.visible = false
		t.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(t)
		_tracers.append(t)
	for i in 14:
		var d := Decal.new()
		d.texture_albedo = load(TEX + "scorch.png")
		d.cull_mask = 1
		d.visible = false
		add_child(d)
		_decals.append(d)
	var fm := QuadMesh.new()
	fm.size = Vector2(0.5, 0.5)
	var m := _mat("muzzle", true)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_color = Color(1, 0.72, 0.36)
	for i in 4:                            # several people can fire in the same instant
		var f := MeshInstance3D.new()
		f.mesh = fm
		f.material_override = m
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visible = false
		f.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(f)
		_flashes.append(f)


func _mat(tex: String, add: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if add else BaseMaterial3D.BLEND_MODE_MIX
	m.albedo_texture = load(TEX + tex + ".png")
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	m.disable_fog = add
	return m


func _pool(n: int, make: Callable) -> Dictionary:
	var a: Array[CPUParticles3D] = []
	for i in n:
		var p: CPUParticles3D = make.call()
		add_child(p)
		a.append(p)
	return {"list": a, "next": 0}


func _burst(tex: String, amount: int, life: float, speed: float, spread: float, grav: Vector3, s0: float, s1: float, c0: Color, c1: Color, add: bool, align: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = spread
	p.gravity = grav
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.damping_min = 1.0
	p.damping_max = 3.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.3
	var c := Curve.new()
	c.max_value = maxf(s0, s1)
	c.add_point(Vector2(0, s0))
	c.add_point(Vector2(1, s1))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := _mat(tex, add)
	if align:
		q.size = Vector2(0.25, 1.8)
		p.particle_flag_align_y = true
		m.albedo_texture = load(TEX + "glow.png")
	else:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		p.angle_min = -180.0
		p.angle_max = 180.0
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func burst(kind: String, pos: Vector3, dir := Vector3.UP) -> void:
	var o: Dictionary = _pools[kind]
	var p: CPUParticles3D = o.list[o.next]
	o.next = (o.next + 1) % o.list.size()
	p.global_position = pos
	p.direction = dir
	p.reset_physics_interpolation()
	p.restart()


func light(pos: Vector3, color: Color, energy: float, radius: float, time: float) -> void:
	var l := _lights[_li]
	_li = (_li + 1) % _lights.size()
	l.global_position = pos
	l.light_color = color
	l.omni_range = radius
	l.light_energy = energy
	l.visible = true
	l.reset_physics_interpolation()
	var t := create_tween()
	t.tween_property(l, "light_energy", 0.0, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(l.hide)


func muzzle(pos: Vector3, size: float) -> void:
	var f := _flashes[_fi]
	_fi = (_fi + 1) % _flashes.size()
	f.global_position = pos
	f.scale = Vector3.ONE * size * randf_range(0.8, 1.25)
	f.visible = true
	get_tree().create_timer(0.045, false).timeout.connect(f.hide)
	light(pos, Color(1, 0.68, 0.36), 3.2 * size, 8.0, 0.09)


func tracer(from: Vector3, to: Vector3) -> void:
	var d := to - from
	var n := d.length()
	if n < 1.5 or camera == null:
		return
	var t := _tracers[_ti]
	_ti = (_ti + 1) % _tracers.size()
	var x := d / n
	var len := minf(n * 0.6, 7.0)
	var start := from + x * minf(0.6, n * 0.1)
	t.visible = true
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		var mid := start.lerp(to, k)
		var up := (camera.global_position - mid).normalized()
		var side := x.cross(up).normalized()
		t.global_transform = Transform3D(Basis(x * len, up, side * 0.05), mid), 0.05, 0.95, clampf(n / 260.0, 0.03, 0.12))
	tw.tween_callback(t.hide)


func impact(pos: Vector3, normal: Vector3) -> void:
	burst("spark", pos + normal * 0.03, normal)
	burst("dust", pos + normal * 0.08, normal)
	Sfx.at(Sfx.variant("metal", 3, 0), pos, -10.0, randf_range(0.9, 1.3), 0.05)


func scorch(pos: Vector3, size: float) -> void:
	var d := _decals[_di]
	_di = (_di + 1) % _decals.size()
	d.size = Vector3(size, 1.2, size)
	d.global_position = pos
	d.rotation.y = randf() * TAU
	d.modulate = Color.WHITE
	d.visible = true


func explode(pos: Vector3, radius: float) -> void:
	burst("fireball", pos + Vector3.UP * 0.6)
	burst("smoke", pos + Vector3.UP * 1.2)
	burst("ember", pos + Vector3.UP * 0.8)
	burst("spark", pos + Vector3.UP * 0.5)
	light(pos + Vector3.UP * 1.6, Color(1, 0.5, 0.16), 14.0, radius * 3.4, 0.7)
	scorch(pos, radius * 1.3)
	Sfx.at(&"explosion_a", pos, 8.0, randf_range(0.9, 1.05))
	Sfx.at(&"explosion_b", pos, 4.0, randf_range(0.8, 0.95))
	if camera:
		add_shake(clampf(1.4 - camera.global_position.distance_to(pos) / 24.0, 0.0, 1.0))
	Settings.buzz(110)


func add_shake(v: float) -> void:
	shake = minf(1.0, shake + v * Settings.camera_shake * (0.4 if Settings.calm_scares else 1.0))


func _process(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 1.7)
