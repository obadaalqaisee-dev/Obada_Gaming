class_name Souk
extends Harbor
## The Old Souk of Marsa Nour: a fountain court inside a ring of alleys, under ash-coloured dusk.
## Every piece is placed twice, turned half a circle, so neither crew has a better side.

const WIDE := 21.0
const DEEP := 16.0

var _plaster: Material
var _stone: Material
var _panels := {}
var _dark := StandardMaterial3D.new()
var _lit := StandardMaterial3D.new()
var _wood := StandardMaterial3D.new()


func _twice(n: String, x: float, z: float, yaw := 0.0, solid := true, scl := 1.0, y := 0.0) -> void:
	prop(n, Vector3(x, y, z), yaw, solid, scl)
	prop(n, Vector3(-x, y, -z), yaw + 180.0, solid, scl)


func _sky_and_light() -> void:
	super()
	environment.ambient_light_color = Color(0.74, 0.66, 0.58)
	environment.ambient_light_energy = 1.25
	environment.fog_light_color = Color(0.34, 0.25, 0.18)
	environment.fog_density = 0.014
	environment.fog_sky_affect = 0.55
	sun.light_color = Color(1.0, 0.72, 0.46)
	sun.light_energy = 1.9
	sun.look_at_from_position(Vector3(0.62, 0.55, 0.42), Vector3.ZERO)
	bounds = Rect2(-19.6, -14.8, 39.2, 29.6)


func _ground() -> void:
	_floor(Vector2(46, 36), _surface("cobble", 0.30, Color(0.80, 0.74, 0.66)))


## A house: plastered walls on a stone foot, a parapet, and dark windows with a lit one here and there.
func _house(cx: float, cz: float, sx: float, sz: float, h: float, tone: Color) -> void:
	var wall := _surface("plaster", 0.28, tone)
	_block(Vector3(cx, h * 0.5, cz), Vector3(sx, h, sz), wall)
	_block(Vector3(cx, 0.45, cz), Vector3(sx + 0.14, 0.9, sz + 0.14), _stone, false)
	_block(Vector3(cx, h + 0.10, cz), Vector3(sx + 0.24, 0.20, sz + 0.24), _stone, false)
	var n := 0
	for side: Array in [[Vector3(0, 0, 1), sx], [Vector3(0, 0, -1), sx], [Vector3(1, 0, 0), sz], [Vector3(-1, 0, 0), sz]]:
		var out: Vector3 = side[0]
		var along := Vector3(absf(out.z), 0, absf(out.x))
		var face := Vector3(cx, 0, cz) + out * ((sz if out.z != 0.0 else sx) * 0.5)
		var count := int(float(side[1]) / 2.6)
		for i in count:
			n += 1
			var at := face + along * ((i + 0.5) / count - 0.5) * float(side[1]) + Vector3.UP * (h - 1.5)
			var turn := 0.0 if out.z != 0.0 else PI * 0.5
			_panel(at + out * 0.03, Vector2(0.72, 1.15), turn, _lit if (n * 7) % 5 == 0 else _dark)
			for bar in 4:                                 # lattice, the way the coast builds its windows
				_panel(at + out * 0.06 + along * (bar * 0.19 - 0.285), Vector2(0.035, 1.15), turn, _wood)
			for bar in 3:
				_panel(at + out * 0.06 + Vector3.UP * (bar * 0.36 - 0.36), Vector2(0.72, 0.035), turn, _wood)


## Window parts are only noted here and drawn together: one draw call per material instead of a thousand.
func _panel(at: Vector3, size: Vector2, turn: float, m: Material) -> void:
	(_panels.get_or_add(m, []) as Array).append(Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(size.x, size.y, 0.05)), at))


func _draw_panels() -> void:
	for m: Material in _panels:
		var box := BoxMesh.new()
		box.material = m
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = _panels[m].size()
		for i in _panels[m].size():
			mm.set_instance_transform(i, _panels[m][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Cloth stretched over an alley, sagging in the middle. Nothing collides with it.
func _awning(at: Vector3, size: Vector2, color: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = color * 0.5
	m.normal_enabled = true
	m.normal_texture = load(TX + "plaster_n.jpg")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	for i in n + 1:
		for j in 2:
			var u := float(i) / n
			st.set_uv(Vector2(u * 3.0, j * 2.0))
			st.add_vertex(Vector3((u - 0.5) * size.x, -sin(u * PI) * 0.42, (j - 0.5) * size.y))
	for i in n:
		for k: int in [0, 1, 2, 1, 3, 2]:
			st.add_index(i * 2 + k)
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.position = at
	add_child(mi)


func _buildings() -> void:
	_plaster = _surface("plaster", 0.28, Color(0.86, 0.72, 0.54))
	_stone = _surface("blocks", 0.42, Color(0.72, 0.62, 0.50))
	_dark.albedo_color = Color(0.03, 0.025, 0.02)
	_dark.roughness = 0.35
	_lit.albedo_color = Color(0.9, 0.5, 0.2)
	_lit.emission_enabled = true
	_lit.emission = Color(1.0, 0.55, 0.2)
	_lit.emission_energy_multiplier = 1.2
	_wood.albedo_color = Color(0.22, 0.13, 0.07)
	_wood.roughness = 0.85
	# outer walls: houses whose backs close the souk
	for s: float in [-1.0, 1.0]:
		_house(0.0, s * (DEEP + 1.6), 44.0, 3.2, 6.4, Color(0.92, 0.84, 0.72))
		_house(s * (WIDE + 0.6), 0.0, 3.2, 32.0, 5.6, Color(0.96, 0.88, 0.78))
		_house(s * -9.0, s * -8.0, 8.0, 6.0, 4.8, Color(1.0, 0.92, 0.78))
		_house(s * 8.2, s * -9.4, 7.0, 5.0, 5.4, Color(0.92, 0.80, 0.68))
		_house(s * -13.6, s * 2.6, 4.4, 6.0, 4.4, Color(0.98, 0.90, 0.84))
	_draw_panels()
	# minaret and domes beyond the roofs
	var tower := Vector3(-27, 0, -27)
	for p: Array in [[4.0, 11.0, 0.0], [3.2, 7.0, 11.0], [4.2, 0.6, 18.0], [2.0, 5.0, 18.6]]:
		_block(tower + Vector3(0, p[2] + p[1] * 0.5, 0), Vector3(p[0], p[1], p[0]), _plaster, false)
	for d: Array in [[tower + Vector3(0, 23.6, 0), 1.2], [Vector3(25, 6.2, -24), 4.5], [Vector3(-30, 5.6, 22), 3.6]]:
		var mi := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = d[1]
		sp.height = float(d[1]) * 2.1
		sp.radial_segments = 24
		sp.rings = 12
		sp.material = _surface("plaster", 0.28, Color(0.42, 0.62, 0.60))
		mi.mesh = sp
		mi.position = d[0]
		add_child(mi)
	# the fountain: a stone ring to fight around
	for i in 8:
		var a := i * TAU / 8.0
		var seg := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.62, 0.78, 0.42)
		b.material = _stone
		seg.mesh = b
		seg.position = Vector3(sin(a) * 1.9, 0.39, cos(a) * 1.9)
		seg.rotation.y = a
		add_child(seg)
		var sh := BoxShape3D.new()
		sh.size = b.size
		_collider(nav, sh, seg.position).rotation.y = a
	_block(Vector3(0, 0.95, 0), Vector3(0.6, 1.9, 0.6), _stone)
	_block(Vector3(0, 1.95, 0), Vector3(1.3, 0.16, 1.3), _stone, false)
	var w := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.75
	disc.bottom_radius = 1.75
	disc.height = 0.05
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.05, 0.06, 0.06)
	wm.metallic = 0.4
	wm.roughness = 0.08
	disc.material = wm
	w.mesh = disc
	w.position.y = 0.5
	add_child(w)


func _props() -> void:
	# doors into the houses
	for d: Array in [[-9.0, -4.92, 0.0], [-4.92, -8.0, 90.0], [8.2, -6.82, 0.0], [-13.6, 5.68, 0.0]]:
		_twice("big_door", d[0], d[1], d[2], false, 0.86)
	# stalls along the alleys: tables and shelves with goods, all of it cover
	for s: Array in [[-6.4, -3.9, 4.0], [-11.0, -3.7, -6.0], [2.6, -6.4, 88.0], [-18.0, 5.0, 92.0], [-6.0, -13.0, 2.0]]:
		_twice("old_table", s[0], s[1], s[2], true, 1.25)
		_twice("basket", s[0] - 0.35, s[1], s[2] + 20.0, false, 1.1, 1.0)
		_twice("clay_jar", s[0] + 0.38, s[1] + 0.05, 0.0, false, 0.9, 1.0)
	for s: Array in [[-10.6, 7.7, 180.0], [-6.9, 5.1, 90.0], [2.0, -14.9, 0.0], [-19.0, -5.6, 90.0]]:
		_twice("shelves", s[0], s[1], s[2], true, 1.15)
	for s: Array in [[-4.0, -10.4], [-3.6, -9.6], [-15.9, -0.9], [12.4, -11.2], [-18.9, 13.6]]:
		_twice("wood_barrel", s[0], s[1], s[0] * 40.0)
	for s: Array in [[-3.3, 3.6, 1.5], [-3.9, 3.0, 1.2], [-11.1, 0.2, 1.4], [5.2, -5.9, 1.4], [-16.0, 6.3, 1.5], [-1.6, -14.8, 1.3]]:
		_twice("clay_jar", s[0], s[1], s[0] * 70.0, false, s[2])
	for s: Array in [[-4.9, -4.4], [-11.0, 6.0]]:
		_twice("brass_vase", s[0], s[1], 0.0, false, 1.1)
		_twice("clay_pot", s[0] + 0.6, s[1] - 0.2, 0.0, false, 1.4)
	for s: Array in [[-7.6, -1.0, 14.0], [-1.0, -10.2, 82.0], [-14.2, 12.8, 70.0], [-17.4, 9.9, -10.0]]:
		_twice("crate_a", s[0], s[1], s[2], true, 1.25)
		_twice("crate_b", s[0] + 0.12, s[1] - 0.05, s[2] + 24.0, false, 1.0, 0.46)
	for s: Array in [[-4.4, 0.6, 96.0], [-11.4, 11.4, 88.0]]:
		_twice("road_barrier", s[0], s[1], s[2])
	for b: Vector3 in [Vector3(-7.4, 0, -14.6), Vector3(-19.0, 0, 3.0), Vector3(-9.4, 0, 0.6), Vector3(-12.2, 0, 9.0)]:
		_fuel(b)
		_fuel(Vector3(-b.x, 0, -b.z))
	# cloth over the alleys
	var dyes := [Color(0.62, 0.16, 0.10), Color(0.70, 0.46, 0.14), Color(0.12, 0.36, 0.38), Color(0.62, 0.56, 0.44)]
	var i := 0
	for a: Array in [[-0.2, -9.0, 9.4, 1.7], [-0.4, -6.8, 9.4, 1.5], [-17.8, -4.0, 4.6, 1.7], [-17.8, 7.4, 4.6, 1.8], [-8.6, 1.6, 5.6, 1.6], [-0.3, -11.2, 9.4, 1.5]]:
		_awning(Vector3(a[0], 3.75 + 0.15 * (i % 3), a[1]), Vector2(a[2], a[3]), dyes[i % 4])
		_awning(Vector3(-a[0], 3.75 + 0.15 * (i % 3), -a[1]), Vector2(a[2], a[3]), dyes[(i + 2) % 4])
		i += 1


func _arena_dressing() -> void:
	pass


func _lamps() -> void:
	var warm := Color(1.0, 0.66, 0.32)
	for p: Array in [[-2.6, -8.0, 3.0], [-17.8, -6.2, 2.9], [-15.6, 11.6, 2.9], [-9.0, -1.6, 2.9]]:
		for s: float in [1.0, -1.0]:
			var at := Vector3(p[0] * s, p[2], p[1] * s)
			prop("lantern", at - Vector3.UP * 0.1, 0, false, 1.9)
			_flicker.append([_omni(at + Vector3.UP * 0.2, warm, 3.0, 9.5, absf(p[0]) < 10.0), 3.0, at.x])
	_fire_drum(Vector3(-3.4, 0, -4.4))
	_fire_drum(Vector3(3.4, 0, 4.4))
	_omni(Vector3(0, 2.6, 0), Color(0.75, 0.85, 1.0), 1.4, 7.0)
	_bed(&"wind_loop", -13.0)


func _sea() -> void:
	pass


func _boundary() -> void:
	for b: Array in [[Vector3(0, 3, 16.1), Vector3(46, 8, 0.4)], [Vector3(0, 3, -16.1), Vector3(46, 8, 0.4)], [Vector3(20.2, 3, 0), Vector3(0.4, 8, 34)], [Vector3(-20.2, 3, 0), Vector3(0.4, 8, 34)]]:
		_box_collider(b[0], b[1])
