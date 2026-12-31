class_name Harbor
extends Node3D
## Builds Quay 7 of Marsa Nour: layout, lighting, colliders, navigation and scripted set pieces.

const M := "res://assets/models/"
const TX := "res://assets/textures/"
const HALF := Vector2(22.0, 17.0)      ## playable half extents (x, z)
const BAYS := [-12.0, 3.0, 12.0]       ## open warehouse doors, zombie entrances
const BOARD := Vector3(1.0, 0.0, 14.6) ## boarding zone for the finale

var arena := false                     ## rooms: outer gates shut, warehouse open as a second route
var bounds := Rect2(-20.5, -15.5, 41.0, 31.0)   ## walkable area (x, z), used to keep goals on the map
var spawns: Array[Vector3] = []
var environment: Environment
var sun: DirectionalLight3D
var tug: Node3D
var zone: Node3D
var nav: NavigationRegion3D
var barrels: Array[Node3D] = []
var _beam: Node3D
var _flicker: Array = []
var _optional_lights: Array[Light3D] = []
var hall: Array = []                   ## entries of _flicker for the warehouse lamps, west to east
var _ambience: Array[AudioStreamPlayer] = []
var _probe: ReflectionProbe
var _ash: CPUParticles3D
var _noise: Texture2D
var _cache := {}
static var _scenes := {}             ## models stay loaded between matches: rebuilding the harbour is then quick
static var _baked := {}              ## navigation per layout, baked once
var _time := 0.0
var _beams: Array[MeshInstance3D] = []
var sea_from := INF                  ## where the water begins; INF when nobody can get into it
var sea_level := -1.35
var reach := Rect2()                 ## how far a guest's phone may say its player has gone
var nav_box := AABB(Vector3(-31, -0.6, -24), Vector3(63, 2.4, 41))


func _ready() -> void:
	if arena and get_script() == Harbor:
		bounds = Rect2(-20.5, -23.0, 41.0, 38.5)
	if reach.size == Vector2.ZERO:
		reach = bounds.grow(2.5)
	_noise = load(TX + "noise.png")
	nav = NavigationRegion3D.new()
	add_child(nav)
	_sky_and_light()
	_ground()
	_buildings()
	_props()
	if arena:
		_arena_dressing()
	_lamps()
	_sea()
	_boundary()
	_bake_navigation()
	Settings.changed.connect(apply_quality)
	apply_quality()


# ------------------------------------------------------------ helpers
static var _sizes := {}


## Longest side of a model in metres, measured once.
func _size_of(n: String) -> float:
	if not _sizes.has(n):
		var v: Node3D = _scene(n).instantiate()
		_sizes[n] = _aabb(v).get_longest_axis_size()
		v.free()
	return _sizes[n]


func _scene(n: String) -> PackedScene:
	if not _scenes.has(n):
		_scenes[n] = load(M + n + ".glb")
	return _scenes[n]


func _aabb(n: Node, xf := Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var t: Transform3D = c.transform
		var p := c.get_parent()
		while p != n and p is Node3D:
			t = p.transform * t
			p = p.get_parent()
		var b: AABB = xf * t * (c as MeshInstance3D).get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## Places a prop with a box collider taken from its bounds. solid=false skips the collider.
func prop(n: String, pos: Vector3, yaw := 0.0, solid := true, scl := 1.0, tilt := Vector3.ZERO) -> Node3D:
	var root := Node3D.new()
	var vis: Node3D = _scene(n).instantiate()
	root.add_child(vis)
	vis.scale = Vector3.ONE * scl
	root.position = pos
	root.rotation_degrees = Vector3(tilt.x, yaw, tilt.z)
	# little things stop drawing where nobody could make them out, and the smallest never cast shadows
	var span := _size_of(n) * scl
	if span < 2.2:
		for mi: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_end = 18.0 if span < 0.9 else 30.0
			if span < 0.9:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if solid:
		var b := _aabb(vis, Transform3D(Basis.from_scale(Vector3.ONE * scl)))
		var s := BoxShape3D.new()
		s.size = b.size * Vector3(0.94, 1.0, 0.94)
		_collider(root, s, b.get_center())
	nav.add_child(root)
	return root


func _collider(parent: Node3D, shape: Shape3D, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	body.position = pos
	parent.add_child(body)
	return body


func _box_collider(pos: Vector3, size: Vector3) -> void:
	var s := BoxShape3D.new()
	s.size = size
	_collider(nav, s, pos)


func _tint(n: Node3D, match_name: String, color: Color) -> void:
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m and match_name in m.resource_name:
				var key := match_name + str(color)
				if not _cache.has(key):
					var d := m.duplicate() as BaseMaterial3D
					d.albedo_color = color
					_cache[key] = d
				mi.set_surface_override_material(i, _cache[key])


# ------------------------------------------------------------ atmosphere
func _sky_and_light() -> void:
	environment = Environment.new()
	var sky := Sky.new()
	var pm := PanoramaSkyMaterial.new()
	pm.panorama = load(TX + "sky.jpg")
	pm.energy_multiplier = 1.0
	sky.sky_material = pm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.sky_rotation = Vector3(0, PI, 0)      # burning city behind the warehouse, moon over the sea
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.42, 0.47, 0.56)
	environment.ambient_light_energy = 1.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.12
	environment.tonemap_white = 5.0
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_light_color = Color(0.105, 0.125, 0.155)
	environment.fog_density = 0.0125
	environment.fog_sky_affect = 0.12
	environment.fog_sun_scatter = 0.1
	environment.fog_height = 0.6
	environment.fog_height_density = 0.09
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.05
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.06
	environment.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = environment
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(0.70, 0.80, 1.0)
	sun.light_energy = 1.5
	sun.light_specular = 0.7
	sun.look_at_from_position(Vector3(0.45, 0.62, 0.64), Vector3.ZERO)
	sun.directional_shadow_max_distance = 34.0
	sun.directional_shadow_fade_start = 0.85
	sun.shadow_blur = 1.3
	add_child(sun)
	_probe = ReflectionProbe.new()
	_probe.size = Vector3(60, 24, 52)
	_probe.position = Vector3(0, 4, 0)
	_probe.origin_offset = Vector3(0, -1.6, 2)
	_probe.box_projection = true
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_probe.max_distance = 90.0
	_probe.intensity = 0.9
	add_child(_probe)
	_ash = CPUParticles3D.new()
	_ash.amount = 110
	_ash.lifetime = 7.0
	_ash.preprocess = 7.0
	_ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_ash.emission_box_extents = Vector3(13, 4.5, 13)
	_ash.local_coords = false
	_ash.direction = Vector3(-1, -0.35, 0.3)
	_ash.spread = 25.0
	_ash.gravity = Vector3(-0.05, -0.06, 0)
	_ash.initial_velocity_min = 0.3
	_ash.initial_velocity_max = 1.0
	_ash.angle_min = -180.0
	_ash.angle_max = 180.0
	_ash.scale_amount_min = 0.4
	_ash.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load(TX + "glow.png")
	m.albedo_color = Color(0.62, 0.62, 0.66, 0.75)
	q.material = m
	_ash.mesh = q
	_ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ash)


func _ground() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/ground.gdshader")
	m.set_shader_parameter("albedo_tex", load(TX + "asphalt_d.jpg"))
	m.set_shader_parameter("normal_tex", load(TX + "asphalt_n.jpg"))
	m.set_shader_parameter("orm_tex", load(TX + "asphalt_orm.jpg"))
	m.set_shader_parameter("noise_tex", _noise)
	# Tiles keep every patch under the renderer's per-mesh light limit.
	var tile := PlaneMesh.new()
	tile.size = Vector2(9, 9)
	tile.material = m
	_pave(tile, -4)
	var g := BoxShape3D.new()
	g.size = Vector3(100, 1, 54)
	_collider(nav, g, Vector3(0, -0.5, -10.0))
	_quay_wall(22)


## Tiles of ground from the given row to the water.
func _pave(tile: PlaneMesh, from: int) -> void:
	for ix in range(-5, 6):
		for iz in range(from, 2):
			var t := MeshInstance3D.new()
			t.mesh = tile
			t.position = Vector3(ix * 9.0, 0, iz * 9.0 + 3.5)
			t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(t)


func _quay_wall(stones: int) -> void:
	var wall := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(99, 3.4, 0.6)
	wall.mesh = wm
	wall.position = Vector3(0, -1.62, 16.75)
	wall.material_override = _surface("concrete", 0.4, Color(0.55, 0.55, 0.56))
	add_child(wall)
	for i in stones:
		var c := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(1.9, 0.26, 0.42)
		c.mesh = cm
		c.position = Vector3((i - (stones - 1) * 0.5) * 2.0, 0.13, 16.78)
		c.material_override = wall.material_override
		add_child(c)


func _surface(n: String, uv: float, color := Color.WHITE) -> StandardMaterial3D:
	var key := n + str(uv) + str(color)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TX + n + "_d.jpg")
	m.albedo_color = color
	m.normal_enabled = true
	m.normal_texture = load(TX + n + "_n.jpg")
	m.roughness_texture = load(TX + n + "_orm.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv
	_cache[key] = m
	return m


func _buildings() -> void:
	var w := prop("warehouse", Vector3(0, 0, -17), 0, false)
	_tint(w, "brick", Color(0.62, 0.55, 0.52))
	# interiors behind the three open bays
	var dark := _surface("wall", 0.35, Color(0.30, 0.31, 0.33))
	for part: Array in [[Vector3(0, 1.5, -24.0), Vector3(36, 3.4, 0.3)], [Vector3(0, 3.05, -20.5), Vector3(36, 0.15, 7)], [Vector3(-18.1, 1.5, -20.5), Vector3(0.3, 3.4, 7)], [Vector3(18.1, 1.5, -20.5), Vector3(0.3, 3.4, 7)]]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		b.mesh = bm
		b.position = part[0]
		b.material_override = dark
		add_child(b)
		_box_collider(part[0], part[1])
	# facade colliders between the bays
	var x := -18.0
	for bay: float in BAYS:
		_box_collider(Vector3((x + bay - 1.66) * 0.5, 2.5, -17.1), Vector3(bay - 1.66 - x, 5, 0.5))
		x = bay + 1.66
	_box_collider(Vector3((x + 18.0) * 0.5, 2.5, -17.1), Vector3(18.0 - x, 5, 0.5))
	for bay: float in BAYS:
		spawns.append(Vector3(bay, 0.05, -21.5))
	_skyline()


## The city, the cranes and the turning light beyond the walls.
func _skyline() -> void:
	var a := prop("apartments", Vector3(36.5, 0, -4), -90, false)
	_tint(a, "plaster", Color(0.42, 0.38, 0.38))
	var a2 := prop("apartments", Vector3(-46, 0, -16), 62, false)
	_tint(a2, "plaster", Color(0.40, 0.42, 0.46))
	prop("crane", Vector3(-42, 0, 9), 12, false)
	prop("crane", Vector3(60, 0, -34), -32, false)
	var lh := prop("lighthouse", Vector3(46, -1.2, 62), 0, false)
	for mi in lh.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).extra_cull_margin = 20
	_beam = Node3D.new()
	_beam.position = Vector3(46, 20.4, 62)
	add_child(_beam)
	for i in 2:
		var c := _shaft(1.2, 9.0, 85.0, Color(1.0, 0.86, 0.60), 0.30)
		c.rotation = Vector3(PI * 0.5, i * PI, 0)
		c.position = Basis(Vector3.UP, i * PI) * Vector3(0, 0, -42.5)
		_beam.add_child(c)


## Additive cone used for light shafts; local +Y is the source end.
func _shaft(r0: float, r1: float, length: float, color: Color, strength: float) -> MeshInstance3D:
	var c := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r0
	cm.bottom_radius = r1
	cm.height = length
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 24
	cm.rings = 1
	c.mesh = cm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/beam.gdshader")
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", strength)
	c.material_override = m
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_beams.append(c)
	return c


# ------------------------------------------------------------ dressing
func _container(pos: Vector3, yaw: float, color: Color) -> void:
	var c := prop("container", pos, yaw)
	_tint(c, "container_side", color)


func _props() -> void:
	var rust := Color(0.62, 0.27, 0.18)
	var blue := Color(0.24, 0.34, 0.48)
	var teal := Color(0.28, 0.44, 0.40)
	var pale := Color(0.62, 0.58, 0.50)
	# west wall of containers with one alley
	_container(Vector3(-23.4, 0, -12.6), 90, rust)
	_container(Vector3(-23.4, 0, -6.3), 90, blue)
	_container(Vector3(-23.4, 2.6, -9.6), 92, teal)
	_container(Vector3(-23.4, 0, 4.6), 90, pale)
	_container(Vector3(-23.4, 0, 10.9), 90, rust)
	_container(Vector3(-23.3, 2.6, 10.3), 88, blue)
	_container(Vector3(-26.2, 0, 13.5), 90, teal)
	spawns.append(Vector3(-27.5, 0.05, -0.8))
	# cover inside the arena
	_container(Vector3(-10.2, 0, 2.6), 24, teal)
	_container(Vector3(10.6, 0, -5.8), -68, rust)
	prop("covered_car", Vector3(-3.6, 0, -8.6), 72)
	prop("covered_car", Vector3(14.6, 0, 6.4), 14)
	prop("covered_car", Vector3(28.6, 0, -8.5), 4)
	prop("covered_car", Vector3(29.0, 0, 9.0), -170)
	for b: Array in [[-1.5, 8.6, 6], [0.4, 8.9, -4], [4.9, 1.2, 86], [5.2, -0.8, 97], [-15.6, 9.4, 38], [-14.2, 10.4, 34], [15.8, -11.4, -12], [-9.4, -11.8, 4], [-7.6, -11.9, -3], [19.6, 4.4, 90]]:
		prop("road_barrier", Vector3(b[0], 0, b[1]), b[2])
	# generator camp in the middle of the quay
	prop("generator", Vector3(1.3, 0, 3.4), 24)
	prop("military_crate", Vector3(3.2, 0, 4.6), -18)
	prop("military_crate", Vector3(3.15, 0.31, 4.6), -8)
	prop("cement_bag", Vector3(-0.4, 0, 4.7), 35, false)
	prop("cement_bag", Vector3(-0.45, 0.17, 4.75), 52, false)
	prop("crate_a", Vector3(-13.2, 0, -2.0), 12)
	prop("crate_b", Vector3(-13.1, 0, -1.2), -8)
	prop("crate_a", Vector3(-13.15, 0.37, -1.7), 40)
	prop("crate_b", Vector3(7.4, 0, 11.4), 30)
	prop("crate_a", Vector3(8.4, 0, 11.7), -14)
	prop("crate_b", Vector3(17.4, 0, -3.2), 80)
	prop("utility_box", Vector3(-17.2, 0, -16.2), 0)
	prop("utility_box", Vector3(7.0, 0, -16.3), 0)
	for t: Array in [[-6.4, -15.9, 0], [-5.7, -16.1, 70], [-6.1, -15.3, 140], [16.7, -15.8, 20], [17.3, -15.2, 200], [-20.9, 7.4, 30]]:
		prop("trashbag", Vector3(t[0], 0, t[1]), t[2], false)
	prop("trash_can", Vector3(8.6, 0, -15.8), 15)
	prop("trash_can", Vector3(-20.6, 0, 8.6), 80)
	for t: Array in [[-17.8, 13.9, 0], [-17.7, 14.0, 40], [12.2, 13.6, 0]]:
		prop("tyre", Vector3(t[0], 0.0 if t[2] == 0 else 0.17, t[1]), t[2], false)
	for h: Array in [[-5.2, -3.4], [8.2, 7.6], [-16.4, 5.0]]:
		prop("manhole", Vector3(h[0], 0.005, h[1]), 25, false)
	for b: Array in [[-6.3, -0.6, 0], [-5.6, -0.2, 50], [13.6, -8.4, 0], [-19.6, -14.6, 0], [-19.0, -13.9, 80]]:
		prop("barrel_blue", Vector3(b[0], 0, b[1]), b[2])
	# east fence with a gate gap onto the street
	for i in 17:
		var z := -16.0 + i * 2.0
		if absf(z + 2.0) < 2.5:
			continue
		var f := prop("fence", Vector3(22.4, 0, z), 90, false)
		for mi in f.find_children("*", "MeshInstance3D", true, false):
			for s in (mi as MeshInstance3D).mesh.get_surface_count():
				var m := (mi as MeshInstance3D).mesh.surface_get_material(s) as BaseMaterial3D
				if m and "wire" in m.resource_name:
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					m.alpha_scissor_threshold = 0.35
					m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_box_collider(Vector3(22.4, 1.5, -11.0), Vector3(0.2, 3, 13.0))
	_box_collider(Vector3(22.4, 1.5, 8.6), Vector3(0.2, 3, 17.0))
	spawns.append(Vector3(27.0, 0.05, -2.0))
	# explosive barrels sit where crowds funnel
	for b: Vector3 in [Vector3(-9.6, 0, -14.2), Vector3(5.6, 0, -12.4), Vector3(17.6, 0, -8.4), Vector3(-18.6, 0, -3.6), Vector3(-4.6, 0, 4.8), Vector3(9.2, 0, 2.2), Vector3(18.8, 0, 1.6), Vector3(-12.4, 0, 12.6)]:
		_fuel(b)


## Shuts the outer gates with containers and furnishes the warehouse hall, which joins the two flanks.
func _arena_dressing() -> void:
	_container(Vector3(-23.9, 0, -0.8), 90, Color(0.28, 0.44, 0.40))
	_container(Vector3(24.2, 0, -2.0), 90, Color(0.62, 0.58, 0.50))
	for c: Array in [["military_crate", -5.4, -19.4, 12], ["military_crate", -5.6, -21.9, -20], ["crate_a", -8.6, -20.2, 30], ["crate_b", -8.4, -21.0, 5],
			["military_crate", 5.6, -21.7, 24], ["military_crate", 5.2, -19.2, -6], ["crate_b", 8.7, -20.9, 65], ["crate_a", 8.5, -20.0, -12]]:
		prop(c[0], Vector3(c[1], 0, c[2]), c[3])
		if c[0] == "military_crate":
			prop(c[0], Vector3(c[1], 0.31, c[2]), c[3] + 9)
			prop(c[0], Vector3(c[1], 0.62, c[2]), c[3] - 5)
	for b: Array in [[-1.9, -22.9, 0], [2.0, -18.6, 4], [-14.6, -20.6, 88], [14.7, -20.4, 92]]:
		prop("road_barrier", Vector3(b[0], 0, b[1]), b[2])
	prop("barrel_blue", Vector3(-17.2, 0, -23.0), 0)
	prop("barrel_blue", Vector3(17.2, 0, -23.0), 40)
	_omni(Vector3(0, 2.5, -20.8), Color(1.0, 0.74, 0.44), 2.6, 8.0)


func _fuel(at: Vector3) -> void:
	var n := ExplosiveBarrel.new()
	n.position = at
	n.rotation.y = randf() * TAU
	n.add_child(_scene("explosive_barrel").instantiate())
	nav.add_child(n)
	barrels.append(n)


## A solid block with a tiled surface, cut into pieces short enough for the per-mesh light limit.
func _block(centre: Vector3, size: Vector3, m: Material, solid := true) -> void:
	var nx := maxi(1, ceili(size.x / 9.0))
	var nz := maxi(1, ceili(size.z / 9.0))
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x / nx, size.y, size.z / nz)
	bm.material = m
	for i in nx:
		for j in nz:
			var mi := MeshInstance3D.new()
			mi.mesh = bm
			mi.position = centre + Vector3((i + 0.5) / nx - 0.5, 0, (j + 0.5) / nz - 0.5) * Vector3(size.x, 0, size.z)
			add_child(mi)
	if solid:
		_box_collider(centre, size)


## Floor tiles over a collider for a map of the given size.
func _floor(size: Vector2, m: Material) -> void:
	_block(Vector3(0, -0.25, 0), Vector3(size.x, 0.5, size.y), m)


## A burning drum with its light and crackle.
func _fire_drum(p: Vector3) -> void:
	prop("barrel_blue", p)
	var fl := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.85, 1.25)
	q.center_offset = Vector3(0, 0.55, 0)
	fl.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/flame.gdshader")
	m.set_shader_parameter("noise_tex", _noise)
	fl.material_override = m
	fl.position = p + Vector3(0, 0.84, 0)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fl)
	_flicker.append([_omni(p + Vector3(0, 1.55, 0), Color(1.0, 0.46, 0.14), 3.4, 9.0), 3.4, randf() * 9.0])
	_sound_at(&"fire_loop", p, 2.2, 16.0, 0.0)


func _sound_at(n: StringName, p: Vector3, size: float, reach: float, db: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = Sfx.loop(n)
	a.bus = &"Effects"
	a.unit_size = size
	a.max_distance = reach
	a.volume_db = db
	a.position = p
	a.autoplay = not Sfx.silent
	add_child(a)


func _bed(n: StringName, db: float) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = Sfx.loop(n)
	a.volume_db = db
	a.set_meta("base", db)
	a.bus = &"Effects"
	a.autoplay = not Sfx.silent
	add_child(a)
	_ambience.append(a)


func _omni(pos: Vector3, color: Color, energy: float, radius: float, optional := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.omni_attenuation = 1.2
	l.distance_fade_enabled = true
	l.distance_fade_begin = 38.0
	l.distance_fade_length = 8.0
	add_child(l)
	if optional:
		_optional_lights.append(l)
	return l


func _lamps() -> void:
	var warm := Color(1.0, 0.72, 0.40)
	for p: Array in [[-15.5, 15.4, 0], [15.5, 15.4, 0], [-19.6, -9.6, 90], [19.6, -13.6, 90], [0.0, -14.9, 0]]:
		prop("street_lamp", Vector3(p[0], 0, p[1]), p[2], false)
		_box_collider(Vector3(p[0], 1.5, p[1]), Vector3(0.3, 3, 0.3))
		_omni(Vector3(p[0], 3.55, p[1]), warm, 3.0, 11.5)
		var s := _shaft(0.15, 2.3, 3.3, warm, 0.075)
		s.position = Vector3(p[0], 1.95, p[1])
		add_child(s)
	# two work lights cross over the generator camp
	for f: Array in [[Vector3(-2.6, 0, 1.6), 205.0], [Vector3(4.6, 0, 6.4), 20.0]]:
		prop("flood_light", f[0], f[1], false)
		_box_collider(f[0] + Vector3(0, 0.9, 0), Vector3(0.5, 1.8, 0.5))
		var l := SpotLight3D.new()
		var fwd := Basis(Vector3.UP, deg_to_rad(f[1])) * Vector3(0, 0, 1)
		l.light_color = Color(0.90, 0.95, 1.0)
		l.light_energy = 9.0
		l.spot_range = 21.0
		l.spot_angle = 42.0
		l.spot_attenuation = 0.9
		l.spot_angle_attenuation = 0.7
		l.look_at_from_position(f[0] + Vector3(0, 1.62, 0), f[0] + fwd * 9.0 + Vector3(0, 0.3, 0))
		l.set_meta("shadow", true)
		add_child(l)
		_optional_lights.append(l)
		var s := _shaft(0.18, 3.0, 8.0, Color(0.8, 0.9, 1.0), 0.07)
		s.look_at_from_position(f[0] + Vector3(0, 1.62, 0) + fwd * 4.0, f[0] + Vector3(0, 1.62, 0) + fwd * 9.0)
		s.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		add_child(s)
	# burning drums
	for p: Vector3 in [Vector3(-7.2, 0, 7.4), Vector3(11.6, 0, -12.8), Vector3(-17.4, 0, 0.8)]:
		_fire_drum(p)
	# emergency lights inside the warehouse
	for i in BAYS.size():
		var l := _omni(Vector3(BAYS[i], 2.4, -20.6), Color(1.0, 0.10, 0.05), 3.6, 8.5, i == 1)
		_flicker.append([l, 3.6, 20.0 + i * 3.0])
		hall.append(_flicker[-1])
	_omni(Vector3(26.5, 3.2, -2.0), Color(1.0, 0.62, 0.32), 2.4, 10.0, true)
	var g := AudioStreamPlayer3D.new()
	g.stream = Sfx.loop(&"generator_loop")
	g.bus = &"Effects"
	g.unit_size = 1.6
	g.volume_db = -8.0
	g.max_distance = 14.0
	g.position = Vector3(1.3, 0.4, 3.4)
	g.autoplay = not Sfx.silent
	add_child(g)
	_bed(&"wind_loop", -17.0)
	_bed(&"sea_loop", -15.0)


func _sea() -> void:
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1000, 420)
	w.mesh = pm
	w.position = Vector3(0, -1.35, 17.0 + 210.0)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader")
	m.set_shader_parameter("noise_tex", _noise)
	w.material_override = m
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(w)
	_floater("sea_marker", Vector3(-17, -1.35, 34), Color(1, 0.15, 0.08))
	_floater("buoy", Vector3(13, -1.3, 27), Color(0.2, 1.0, 0.4))
	tug = Node3D.new()
	var v: Node3D = _scene("tug").instantiate()
	v.rotation.y = -PI * 0.5
	v.position.y = -1.3
	tug.add_child(v)
	tug.position = Vector3(70, 0, 40)
	tug.visible = false
	var tl := SpotLight3D.new()
	tl.light_color = Color(1, 0.93, 0.78)
	tl.light_energy = 10.0
	tl.spot_range = 26.0
	tl.spot_angle = 38.0
	tl.position = Vector3(-1.5, 3.4, -0.6)
	tl.rotation_degrees = Vector3(-14, 0, 0)
	tug.add_child(tl)
	add_child(tug)
	zone = Node3D.new()
	zone.position = BOARD
	zone.visible = false
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 2.2
	cm.bottom_radius = 2.2
	cm.height = 2.6
	cm.cap_top = false
	cm.cap_bottom = false
	ring.mesh = cm
	ring.position.y = 1.3
	var zm := ShaderMaterial.new()
	zm.shader = load("res://shaders/zone.gdshader")
	ring.material_override = zm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(ring)
	add_child(zone)


func _floater(n: String, pos: Vector3, color: Color) -> void:
	var p := prop(n, pos, 20, false)
	p.set_meta("float", pos.y)
	p.add_to_group("floaters")
	var g := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = load(TX + "glow.png")
	m.albedo_color = color
	m.disable_fog = true
	q.material = m
	g.mesh = q
	g.position.y = _aabb(p).end.y + 0.1
	g.name = "Blink"
	p.add_child(g)


func _boundary() -> void:
	for b: Array in [[Vector3(-22.0, 2, -10.2), Vector3(0.4, 4, 14.0)], [Vector3(-22.0, 2, 9.2), Vector3(0.4, 4, 15.6)], [Vector3(0, 2, 16.7), Vector3(46, 4, 0.6)],
			[Vector3(-29.0, 2, -0.8), Vector3(0.4, 4, 5)], [Vector3(-25.6, 2, -3.1), Vector3(7, 4, 0.4)], [Vector3(-25.6, 2, 1.5), Vector3(7, 4, 0.4)],
			[Vector3(31, 2, -2), Vector3(0.4, 4, 30)], [Vector3(26.5, 2, -15), Vector3(9, 4, 0.4)], [Vector3(26.5, 2, 14), Vector3(9, 4, 0.4)],
			[Vector3(-20.2, 2, -17.1), Vector3(4, 4, 0.5)], [Vector3(20.2, 2, -17.1), Vector3(4.6, 4, 0.5)]]:
		_box_collider(b[0], b[1])
	# rooms close these with containers; otherwise every open doorway can be walked through
	for b: Array in [[Vector3(-22.2, 2, -0.8), Vector3(0.4, 4, 5)], [Vector3(22.6, 2, -2.0), Vector3(0.4, 4, 6)], [Vector3(0, 2, -17.6), Vector3(37, 4, 0.4)]]:
		if not arena or b[0].x == 0.0:
			continue
		var s := BoxShape3D.new()
		s.size = b[1]
		var body := _collider(self, s, b[0])
		body.collision_layer = 1 << 4


func _layout() -> String:
	return "%s%s" % [get_script().get_global_name(), arena]


func _bake_navigation() -> void:
	if _baked.has(_layout()):
		nav.navigation_mesh = _baked[_layout()]
		return
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.filter_baking_aabb = nav_box
	nav.navigation_mesh = nm
	nav.bake_navigation_mesh(false)
	_baked[_layout()] = nm


# ------------------------------------------------------------ runtime
func apply_quality() -> void:
	var p := Settings.preset()
	sun.shadow_enabled = p.shadow > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if p.shadow >= 2048 else DirectionalLight3D.SHADOW_ORTHOGONAL
	environment.glow_enabled = p.glow
	environment.tonemap_exposure = 1.3 * Settings.brightness
	_probe.visible = p.probe
	_ash.amount = maxi(24, int(110 * p.particles))
	for i in _optional_lights.size():
		var l := _optional_lights[i]
		l.visible = p.lights >= 6 or i < 2
		if l.has_meta("shadow"):
			l.shadow_enabled = p.shadow >= 2048
	for b in _beams:
		b.visible = p.beams or b.get_parent() == _beam


## Wind and sea, relative to their normal level in decibels.
func ambience_level(db: float) -> void:
	for a in _ambience:
		a.volume_db = float(a.get_meta("base")) + db


## Story weather: "night" burns after the explosion, "finale" is the red dark around the second gate.
func mood(name: String) -> void:
	match name:
		"night":
			environment.fog_light_color = Color(0.20, 0.10, 0.06)
			environment.fog_density = 0.017
			environment.ambient_light_color = Color(0.52, 0.44, 0.44)
		"finale":
			environment.fog_light_color = Color(0.17, 0.045, 0.04)
			environment.fog_density = 0.023
			environment.ambient_light_color = Color(0.46, 0.34, 0.38)
			environment.background_energy_multiplier = 0.55
			for f: Array in hall:
				f[1] = 6.5


func follow(pos: Vector3) -> void:
	_ash.global_position = pos + Vector3(0, 2.5, 0)


## Brings the tug alongside. Returns the tween so the match can wait for it.
func dock_tug() -> Tween:
	tug.visible = true
	tug.position = Vector3(62, 0, 34)
	tug.rotation.y = 0.25
	tug.reset_physics_interpolation()
	var t := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	t.set_parallel(true)
	t.tween_property(tug, "position", Vector3(1.0, 0, 19.6), 13.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(tug, "rotation:y", 0.0, 13.0).set_trans(Tween.TRANS_SINE)
	return t


func depart_tug() -> void:
	var t := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	t.tween_property(tug, "position", Vector3(-46, 0, 44), 16.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _process(delta: float) -> void:
	_time += delta
	if _beam:
		_beam.rotation.y = _time * 0.42
	for f: Array in _flicker:
		var t: float = _time * 7.0 + f[2]
		(f[0] as Light3D).light_energy = f[1] * (0.80 + 0.14 * sin(t) + 0.10 * sin(t * 2.7) + 0.06 * sin(t * 5.3))
	for n: Node3D in get_tree().get_nodes_in_group("floaters"):
		n.position.y = float(n.get_meta("float")) + sin(_time * 0.9 + n.position.x) * 0.09
		n.rotation.z = sin(_time * 0.7 + n.position.x) * 0.05
		(n.get_node("Blink") as Node3D).visible = fmod(_time + n.position.x, 2.0) < 0.8
	if tug and tug.visible:
		tug.get_child(0).position.y = -1.3 + sin(_time * 0.8) * 0.06
