class_name Terminal
extends Harbor
## The ferry terminal of Marsa Nour in the rain: a dark customs hall, a container yard, and the quay where the tug
## comes in. Three zones in a row, each behind a shutter. Everything is built at the start; a closed zone is only
## hidden and unlit, so opening it reads no file and bakes nothing.

const TOP := 4.7                        ## ceiling of the hall
const WALL := 4.0                       ## height of the yard walls
const BORDERS := [-18.5, -0.5]          ## z where one zone ends and the next begins
const INDOORS := 2                      ## visual layer the moon does not reach, for phones without shadows
const POWER := Vector3(-3.0, 0, -9.4)   ## the generator
const RADIO := Vector3(8.4, 0, 12.6)
## Where they come in: [spot in the dark behind the opening, zone]
const WAYS := [
	[Vector3(-16.6, 0.05, -30.0), 0], [Vector3(16.6, 0.05, -24.0), 0], [Vector3(5.0, 0.05, -38.0), 0],
	[Vector3(-22.6, 0.05, -14.0), 1], [Vector3(22.6, 0.05, -4.6), 1],
	[Vector3(-24.6, 0.05, 6.0), 2], [Vector3(24.6, 0.05, 3.0), 2],
]
## What is for sale: [kind, spot, facing in degrees, zone]
const SHOPS := [
	["ammo", Vector3(-11.3, 0, -24.4), 90.0, 0], ["shotgun", Vector3(11.3, 0, -29.6), -90.0, 0], ["bandage", Vector3(-6.4, 0, -19.55), 180.0, 0],
	["rifle", Vector3(17.25, 0, -12.6), -90.0, 1], ["smg", Vector3(-17.25, 0, -6.4), 90.0, 1], ["ammo", Vector3(3.6, 0, -1.55), 180.0, 1], ["bandage", Vector3(12.6, 0, -17.45), 0.0, 1],
	["lmg", Vector3(-19.25, 0, 11.4), 90.0, 2], ["marksman", Vector3(19.25, 0, 9.6), -90.0, 2], ["ammo", Vector3(3.0, 0, 0.55), 0.0, 2], ["bandage", Vector3(-4.6, 0, 0.55), 0.0, 2],
]
const RALLY := [Vector3(0, 0.05, -26.0), Vector3(1.6, 0.05, -10.0), Vector3(1.0, 0.05, 9.0)]

var gates: Array[ZoneGate] = []
var shops: Array[BuyPoint] = []
var opened: Array = [true, false, false]
var open_zones: int:                       ## how many are open
	get: return opened.count(true)
var _borders: Array[Array] = [[], []]      ## walls between two zones, there as soon as either side is open
var powered := false
var _sets: Array[Array] = [[], [], []]     ## what belongs to each zone, shown and lit with it
var _dark_lamps: Array = []                ## [light, energy] waiting for the generator
var _tubes: StandardMaterial3D
var _flash := 0.0
var _next_flash := 14.0
var _moon := 1.9
var _rain: MultiMeshInstance3D


static func zone_at(p: Vector3) -> int:
	return 0 if p.z < BORDERS[0] else (1 if p.z < BORDERS[1] else 2)


func _ready() -> void:
	nav_box = AABB(Vector3(-27, -0.6, -40), Vector3(54, 2.4, 57))
	bounds = Rect2(-19.0, -33.2, 38.0, 48.8)
	super()
	for w: Array in WAYS:
		spawns.append(w[0])
	_raining()
	_sort_zones()


# ------------------------------------------------------------ zones
## Notes which zone every lamp and prop stands in. The ground, sky, sea and skyline belong to all of them.
func _sort_zones() -> void:
	for c: Node in get_children() + nav.get_children():
		var n := c as Node3D
		if n == null or n is StaticBody3D or n is DirectionalLight3D or n is ZoneGate or n is ReflectionProbe or n in [nav, _ash, _beam, tug, zone, _rain] or n.has_meta("always"):
			continue
		if absf(n.position.x) > 27.0 or n.position.z > 16.0 or n.position.z < -40.0:
			continue
		var b := BORDERS.find_custom(func(z: float) -> bool: return absf(n.position.z - z) < 0.7)
		if b >= 0:
			(_borders[b] as Array).append(n)
		else:
			(_sets[zone_at(n.position)] as Array).append(n)


func is_open(zone: int) -> bool:
	return opened[zone]


## Something a mode has placed: hidden and shown with that zone.
func belongs(n: Node3D, zone: int) -> void:
	(_sets[zone] as Array).append(n)


## Closed zones stop costing anything. Called once the loading screen has shown everything to the graphics chip.
func close_zones() -> void:
	for i in 3:
		for n: Node3D in _sets[i]:
			n.visible = opened[i]
	for b in 2:
		for n: Node3D in _borders[b]:
			n.visible = opened[b] or opened[b + 1]


## Opens zone i. Its pieces appear a few a frame while the shutter is still moving.
func open_zone(i: int, gate := i - 1) -> void:
	opened[i] = true
	gates[gate].open()
	var k := 0
	for n: Node3D in (_borders[0] if i < 2 else []) + (_borders[1] if i > 0 else []) + _sets[i]:
		if not is_instance_valid(n):
			continue
		n.visible = true
		k += 1
		if k % 12 == 0:
			await get_tree().process_frame
			if not is_inside_tree():
				return
	apply_quality()


## The lights of the yard and the quay come back, one after another.
func power_on() -> void:
	powered = true
	_tubes.emission_energy_multiplier = 2.4
	for d: Array in _dark_lamps:
		var l: Light3D = d[0]
		var t := create_tween()
		t.tween_interval(randf_range(0.1, 1.4))
		t.tween_property(l, "light_energy", float(d[1]) * 1.6, 0.05)
		t.tween_property(l, "light_energy", 0.2, 0.08)
		t.tween_property(l, "light_energy", d[1], 0.25)


## The generator is gone, and every lamp it fed.
func black_out() -> void:
	powered = false
	_tubes.emission_energy_multiplier = 0.05
	for d: Array in _dark_lamps:
		create_tween().tween_property(d[0], "light_energy", 0.0, randf_range(0.1, 0.9))


# ------------------------------------------------------------ weather
func _sky_and_light() -> void:
	super()
	environment.background_energy_multiplier = 0.75
	environment.ambient_light_color = Color(0.46, 0.58, 0.68)
	environment.ambient_light_energy = 1.45
	environment.fog_light_color = Color(0.105, 0.150, 0.185)
	environment.fog_density = 0.022
	environment.fog_height_density = 0.05
	environment.adjustment_contrast = 1.05
	environment.adjustment_saturation = 1.02
	sun.light_color = Color(0.58, 0.74, 1.0)
	sun.light_energy = _moon
	sun.light_cull_mask = 0xFFFFFFFF ^ INDOORS
	sun.look_at_from_position(Vector3(-0.5, 0.66, 0.5), Vector3.ZERO)
	_probe.size = Vector3(56, 24, 60)
	_probe.position = Vector3(0, 4, -8)
	_probe.origin_offset = Vector3(0, -1.4, 14)


func _raining() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var q := QuadMesh.new()
	mm.mesh = q
	mm.instance_count = 900
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	mm.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 40, 120))
	_rain = MultiMeshInstance3D.new()
	_rain.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/rain.gdshader")
	_rain.material_override = m
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)


func apply_quality() -> void:
	super()
	_ash.amount = 24
	if _rain:
		_rain.multimesh.visible_instance_count = clampi(int(700 * float(Settings.preset().particles)), 200, 900)


func _process(delta: float) -> void:
	super(delta)
	_next_flash -= delta
	_flash = maxf(0.0, _flash - delta * 3.2)
	if _next_flash <= 0.0 and not Settings.calm_scares:
		_next_flash = randf_range(22.0, 48.0)
		_flash = 1.0
		get_tree().create_timer(randf_range(0.5, 1.6), false).timeout.connect(func() -> void: Sfx.play(&"thunder", -9.0, randf_range(0.8, 1.0)))
	sun.light_energy = _moon + (4.5 * _flash * _flash if fmod(_flash, 0.4) > 0.12 else 0.0)


# ------------------------------------------------------------ building
func _in(from: int) -> void:
	for i in range(from, get_child_count()):
		for g: Node in [get_child(i)] + get_child(i).find_children("*", "GeometryInstance3D", true, false):
			if g is GeometryInstance3D:
				(g as GeometryInstance3D).layers = INDOORS


## The dark place they come out of: walls, a lid and a red lamp at the back. dir points into the map.
func _mouth(at: Vector3, dir: Vector3, wide: float, m: Material) -> void:
	var along := dir.cross(Vector3.UP).abs()
	var deep := 6.0
	var c := at - dir * deep * 0.5
	for s: float in [-1.0, 1.0]:
		_block(c + along * s * (wide * 0.5 + 0.15) + Vector3.UP * 1.6, dir.abs() * deep + along * 0.3 + Vector3.UP * 3.2, m)
	_block(at - dir * (deep + 0.15) + Vector3.UP * 1.6, dir.abs() * 0.3 + along * (wide + 0.6) + Vector3.UP * 3.2, m)
	_block(c + Vector3.UP * 3.3, dir.abs() * deep + along * (wide + 0.6) + Vector3.UP * 0.2, m, false)
	var l := _omni(at - dir * 2.6 + Vector3.UP * 2.6, Color(1.0, 0.10, 0.05), 3.2, 7.0)
	_flicker.append([l, 3.2, at.x + at.z])
	# people stop here; the Ashen walk through
	var s := BoxShape3D.new()
	s.size = dir.abs() * 0.3 + along * wide + Vector3.UP * 5.0
	_collider(self, s, at + Vector3.UP * 2.0).collision_layer = 1 << 4


## A wall along x or z from a to b with openings [centre, width] left in it, closed above 3.2 m.
func _wall_run(a: Vector3, b: Vector3, h: float, thick: float, m: Material, gaps: Array = []) -> void:
	var dir := (b - a).normalized()
	var size := func(l: float, y: float) -> Vector3: return dir.abs() * l + dir.cross(Vector3.UP).abs() * thick + Vector3.UP * y
	var at := 0.0
	for g: Array in gaps:
		var g0: float = g[0] - g[1] * 0.5
		_block(a + dir * (at + g0) * 0.5 + Vector3.UP * h * 0.5, size.call(g0 - at, h), m)
		_block(a + dir * g[0] + Vector3.UP * (3.2 + h) * 0.5, size.call(g[1], h - 3.2), m)
		at = g[0] + g[1] * 0.5
	var l := a.distance_to(b)
	_block(a + dir * (at + l) * 0.5 + Vector3.UP * h * 0.5, size.call(l - at, h), m)


func _buildings() -> void:
	var wall := _surface("wall", 0.30, Color(0.60, 0.64, 0.66))
	var tile := _surface("concrete", 0.5, Color(0.40, 0.56, 0.57))
	var slab := _surface("slab", 0.34, Color(0.66, 0.68, 0.68))
	var tunnel := _surface("tunnel", 0.30, Color(0.44, 0.47, 0.49))
	var concrete := _surface("concrete", 0.32, Color(0.56, 0.60, 0.63))
	# --- the customs hall, x -12..12, z -34..-19
	var from := get_child_count()
	_wall_run(Vector3(-12.3, 0, -34), Vector3(-12.3, 0, -18), TOP, 0.6, wall, [[4.0, 2.8]])
	_wall_run(Vector3(12.3, 0, -34), Vector3(12.3, 0, -18), TOP, 0.6, wall, [[10.0, 2.8]])
	_wall_run(Vector3(-12.6, 0, -34.3), Vector3(12.6, 0, -34.3), TOP, 0.6, wall, [[17.6, 2.8]])
	_block(Vector3(0, TOP + 0.15, -26.4), Vector3(25.2, 0.3, 16.4), tunnel, false)
	_block(Vector3(0, 0.012, -26.4), Vector3(24, 0.02, 15.2), slab, false)
	for s: float in [-1.0, 1.0]:                               # tiled foot of the long walls, broken by the openings
		_block(Vector3(s * 11.97, 0.8, -20.6 if s < 0 else -31.0), Vector3(0.06, 1.6, 4.2), tile, false)
	for x: float in [-6.0, 6.0]:
		for z: float in [-30.2, -23.2]:
			_block(Vector3(x, TOP * 0.5, z), Vector3(0.75, TOP, 0.75), tile)
	for z: float in [-31.0, -26.4, -21.8]:
		_block(Vector3(0, TOP - 0.2, z), Vector3(24, 0.4, 0.4), tunnel, false)
	# the inspection counters: low cover in two rows with a way through
	for c: Array in [[-3.6, -27.6, 3.4], [2.8, -25.4, 3.0], [-9.0, -28.4, 2.2], [8.8, -22.2, 2.4]]:
		_block(Vector3(c[0], 0.5, c[1]), Vector3(c[2], 1.0, 0.8), tile)
		_block(Vector3(c[0], 1.03, c[1]), Vector3(float(c[2]) + 0.2, 0.07, 1.0), _surface("plate", 0.8, Color(0.5, 0.52, 0.54)), false)
	_mouth(Vector3(-12.6, 0, -30.0), Vector3.RIGHT, 2.8, tunnel)
	_mouth(Vector3(12.6, 0, -24.0), Vector3.LEFT, 2.8, tunnel)
	_mouth(Vector3(5.0, 0, -34.6), Vector3.BACK, 2.8, tunnel)
	_block(Vector3(5.0, -0.25, -38.5), Vector3(4.0, 0.5, 5.0), slab)      # the ground ends before this way in does
	_in(from)
	# --- the yard, x -18..18, z -18..-1
	_wall_run(Vector3(-20.6, 0, BORDERS[0]), Vector3(20.6, 0, BORDERS[0]), TOP, 1.0, wall, [[20.6, 5.0]])
	_wall_run(Vector3(-18.3, 0, -18), Vector3(-18.3, 0, 0), WALL, 0.6, concrete, [[4.0, 3.0]])
	_wall_run(Vector3(18.3, 0, -18), Vector3(18.3, 0, 0), WALL, 0.6, concrete, [[13.4, 3.0]])
	_mouth(Vector3(-18.6, 0, -14.0), Vector3.RIGHT, 3.0, tunnel)
	_mouth(Vector3(18.6, 0, -4.6), Vector3.LEFT, 3.0, tunnel)
	# --- the quay, x -20..20, z 0..16.5
	_wall_run(Vector3(-20.6, 0, BORDERS[1]), Vector3(20.6, 0, BORDERS[1]), WALL, 1.0, concrete, [[10.6, 5.0]])
	_wall_run(Vector3(-20.3, 0, 0), Vector3(-20.3, 0, 16.6), WALL, 0.6, concrete, [[6.0, 3.0]])
	_wall_run(Vector3(20.3, 0, 0), Vector3(20.3, 0, 16.6), WALL, 0.6, concrete, [[3.0, 3.0]])
	_mouth(Vector3(-20.6, 0, 6.0), Vector3.RIGHT, 3.0, tunnel)
	_mouth(Vector3(20.6, 0, 3.0), Vector3.LEFT, 3.0, tunnel)
	# the ticket booth
	_block(Vector3(9.6, 1.4, 6.6), Vector3(4.2, 2.8, 2.6), _surface("plaster", 0.3, Color(0.42, 0.55, 0.58)))
	_block(Vector3(9.6, 2.9, 6.6), Vector3(4.8, 0.2, 3.2), _surface("rust", 0.5, Color(0.6, 0.5, 0.45)), false)
	for i in 2:
		gates.append(ZoneGate.create(i, Vector3([0.0, -10.0][i], 0, BORDERS[i])))
		add_child(gates[i])
	_skyline()


func _props() -> void:
	# hall
	for p: Array in [[-10.9, -21.0, 90], [10.9, -32.4, -90], [-2.0, -33.6, 0]]:
		prop("metal_rack", Vector3(p[0], 0, p[1]), p[2])
	prop("tool_chest", Vector3(11.3, 0, -20.4), -90, true, 1.2)
	for p: Array in [[-8.6, -32.4, 14], [7.8, -26.8, -30], [1.0, -20.8, 70]]:
		prop("crate_a", Vector3(p[0], 0, p[1]), p[2], true, 1.3)
		prop("crate_b", Vector3(p[0] + 0.1, 0.48, p[1]), float(p[2]) + 25.0, false)
	for p: Array in [[-9.8, -33.0], [-10.6, -32.6], [3.4, -29.8], [9.4, -20.0]]:
		prop("trashbag", Vector3(p[0], 0, p[1]), p[0] * 50.0, false)
	prop("trash_can", Vector3(-5.0, 0, -31.0), 20)
	prop("power_box", Vector3(3.4, 1.5, -19.05), 180, false, 1.5)
	# yard: two lanes and a loop around the generator
	var rust := Color(0.62, 0.27, 0.18)
	var blue := Color(0.24, 0.34, 0.48)
	var teal := Color(0.28, 0.44, 0.40)
	var pale := Color(0.62, 0.58, 0.50)
	_container(Vector3(7.4, 0, -13.6), 90, rust)
	_container(Vector3(7.4, 2.6, -13.4), 92, teal)
	_container(Vector3(9.8, 0, -6.0), 8, blue)
	_container(Vector3(-11.4, 0, -9.2), 82, teal)
	_container(Vector3(-6.6, 0, -4.4), 0, pale)
	for c: Array in [[-24.0, -8.0, 90, blue], [-24.0, -1.6, 88, rust], [24.0, -12.0, 90, pale], [24.0, -18.0, 92, teal], [-24.0, 12.8, 90, pale], [24.4, 10.0, 90, rust]]:
		_container(Vector3(c[0], 0, c[1]), c[2], c[3])
		_container(Vector3(c[0], 2.6, c[1]), float(c[2]) + 2.0, blue if c[3] != blue else rust)
	prop("generator", POWER, 24, true, 1.25)
	for p: Array in [[-0.4, -13.8, 10], [1.4, -14.0, -6], [2.6, -5.6, 88], [-15.4, -11.0, 20], [14.6, -9.0, 100]]:
		prop("road_barrier", Vector3(p[0], 0, p[1]), p[2])
	prop("covered_car", Vector3(-8.4, 0, -15.0), 80)
	prop("military_crate", Vector3(1.0, 0, -8.2), 18)
	prop("military_crate", Vector3(1.0, 0.31, -8.2), 27)
	for p: Array in [[13.6, -2.2], [14.4, -2.0], [-16.8, -2.6]]:
		prop("barrel_blue", Vector3(p[0], 0, p[1]), p[0] * 40.0)
	for p: Array in [[-13.6, -16.9, 0], [15.6, -15.8, 90]]:
		prop("tyre", Vector3(p[0], 0, p[1]), p[2], false)
	prop("manhole", Vector3(3.2, 0.005, -11.0), 25, false)
	# quay: barriers in arcs towards the water, open ground to kite across
	for p: Array in [[-2.6, 10.6, 4], [-0.6, 10.9, -5], [4.6, 9.8, 12], [-8.6, 6.0, 86], [-14.2, 9.2, 40], [15.4, 12.6, -30], [2.4, 4.6, 92], [-14.0, 3.6, 4]]:
		prop("road_barrier", Vector3(p[0], 0, p[1]), p[2])
	prop("covered_car", Vector3(-5.6, 0, 13.0), -70)
	prop("covered_car", Vector3(15.2, 0, 6.2), 12)
	for p: Array in [[5.6, 12.8, 20], [6.6, 13.2, -12]]:
		prop("crate_b", Vector3(p[0], 0, p[1]), p[2], true, 1.2)
	prop("utility_box", RADIO, 180)
	prop("trash_can", Vector3(12.4, 0, 7.8), 0)
	for b: Vector3 in [Vector3(-7.6, 0, -25.0), Vector3(9.6, 0, -26.4), Vector3(-14.8, 0, -15.4), Vector3(12.8, 0, -10.4), Vector3(-1.2, 0, -3.0), Vector3(-16.0, 0, 6.6), Vector3(16.8, 0, 2.2), Vector3(-1.6, 0, 6.6), Vector3(12.0, 0, 11.6)]:
		_fuel(b)
	for s: Array in SHOPS:
		var b := BuyPoint.create(s[0], s[3])
		b.position = s[1]
		b.rotation_degrees.y = s[2]
		nav.add_child(b)
		shops.append(b)


func _arena_dressing() -> void:
	pass


func _wired(l: Light3D) -> void:
	_dark_lamps.append([l, l.light_energy])
	l.light_energy = 0.0


func _lamps() -> void:
	var cold := Color(0.80, 0.95, 1.0)
	var warm := Color(1.0, 0.70, 0.38)
	var tube := StandardMaterial3D.new()
	tube.albedo_color = Color(0.8, 0.95, 1.0)
	tube.emission_enabled = true
	tube.emission = cold
	tube.emission_energy_multiplier = 2.2
	_tubes = tube.duplicate()
	_tubes.emission_energy_multiplier = 0.05
	for p: Array in [[-7.6, -29.0, 0], [0.0, -24.0, 1], [7.6, -29.0, 0], [-7.6, -21.4, 0], [7.6, -21.4, 0]]:
		var at := Vector3(p[0], TOP - 0.06, p[1])
		prop("tube_light", at, 0, false, 1.6)
		_strip(at - Vector3(0, 0.10, 0), tube)
		var l := _omni(at - Vector3.UP * 0.6, cold, 5.2, 11.0)
		if p[2] == 1:
			_flicker.append([l, 4.2, at.x * 3.0 + 1.0])
	# the yard has only fire until the generator runs
	_fire_drum(Vector3(3.2, 0, -16.2))
	_fire_drum(Vector3(-14.6, 0, -4.4))
	_fire_drum(Vector3(15.6, 0, -13.6))
	for p: Array in [[-16.6, -10.4], [4.6, -9.6], [16.6, -6.6]]:
		_post(Vector3(p[0], 0, p[1]), warm)
	_fire_drum(Vector3(-17.6, 0, 14.6))
	for p: Array in [[-10.6, 15.3], [4.0, 15.3], [16.4, 15.3], [-17.0, 2.0]]:
		_post(Vector3(p[0], 0, p[1]), warm)
	_strip(Vector3(9.6, 2.3, 7.93), _tubes, 2.4)
	_wired(_omni(Vector3(9.6, 2.0, 9.0), cold, 2.6, 7.0))
	_sound_at(&"fire_loop", Vector3(3.2, 0, -16.2), 1.8, 12.0, -4.0)
	_bed(&"wind_loop", -20.0)
	_bed(&"sea_loop", -19.0)
	_bed(&"rain_loop", -13.0)


func _post(at: Vector3, warm: Color) -> void:
	prop("street_lamp", at, 0, false)
	_box_collider(at + Vector3.UP * 1.5, Vector3(0.3, 3, 0.3))
	_wired(_omni(at + Vector3.UP * 3.5, warm, 4.6, 14.0))


func _strip(at: Vector3, m: Material, long := 1.3) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(long, 0.04, 0.07)
	b.material = m
	mi.mesh = b
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _boundary() -> void:
	_box_collider(Vector3(0, 2, 16.7), Vector3(46, 4, 0.6))
