class_name Tunnels
extends Harbor
## The service tunnels under the city: two long galleries joined by a pump hall and two cross passages.
## Dark on purpose, with pools of light where people fight. Turned half a circle it is the same map.

const TOP := 3.7

var _wall: Material
var _tile: Material


func _twice(n: String, x: float, z: float, yaw := 0.0, solid := true, scl := 1.0, y := 0.0) -> void:
	prop(n, Vector3(x, y, z), yaw, solid, scl)
	prop(n, Vector3(-x, y, -z), yaw + 180.0, solid, scl)


func _sky_and_light() -> void:
	super()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.01, 0.012, 0.014)
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.ambient_light_color = Color(0.40, 0.50, 0.54)
	environment.ambient_light_energy = 0.62
	environment.fog_light_color = Color(0.045, 0.060, 0.062)
	environment.fog_density = 0.030
	environment.fog_height_density = 0.0
	sun.light_energy = 0.0
	bounds = Rect2(-21.0, -10.8, 42.0, 21.6)


func apply_quality() -> void:
	super()
	sun.shadow_enabled = false                 # no sky down here, so nothing to pay for


func _ground() -> void:
	_floor(Vector2(46, 26), _surface("slab", 0.34, Color(0.62, 0.64, 0.64)))
	_block(Vector3(0, TOP + 0.2, 0), Vector3(46, 0.4, 26), _surface("tunnel", 0.30, Color(0.42, 0.44, 0.45)))


func _buildings() -> void:
	_wall = _surface("tunnel", 0.32, Color(0.62, 0.64, 0.63))
	_tile = _surface("tiles", 0.55, Color(0.62, 0.72, 0.68))
	var h := TOP
	for s: float in [-1.0, 1.0]:
		_block(Vector3(0, h * 0.5, s * 12.0), Vector3(46, h, 1.0), _wall)             # gallery backs
		_block(Vector3(s * 22.2, h * 0.5, 0), Vector3(1.0, h, 26), _wall)              # far ends
		_block(Vector3(s * 9.2, h * 0.5, 0), Vector3(8.2, h, 11.0), _wall)             # rock between hall and passages
		_block(Vector3(s * 19.4, h * 0.5, 0), Vector3(4.8, h, 11.0), _wall)            # rock behind the passages
		# tiled band where the old station was
		_block(Vector3(0, 1.1, s * 11.46), Vector3(18, 2.2, 0.10), _tile, false)
		for x: float in [-5.0, 5.0]:                                                    # hall pillars
			_block(Vector3(x * 0.56, h * 0.5, s * 3.6), Vector3(0.7, h, 0.7), _tile)
		# ribs across the galleries break the long view and the ceiling line
		for x: float in [-17.6, -8.8, 0.0, 8.8, 17.6]:
			_block(Vector3(x, h - 0.18, s * 8.5), Vector3(0.5, 0.36, 6.0), _wall, false)
			for z: float in [5.72, 11.3]:
				_block(Vector3(x, h * 0.5, s * z), Vector3(0.5, h, 0.42), _wall)
	# rails along both galleries
	var steel := _surface("rust", 1.2, Color(0.62, 0.52, 0.46))
	for s: float in [-1.0, 1.0]:
		for z: float in [7.8, 9.2]:
			_block(Vector3(0, 0.05, s * z), Vector3(43, 0.10, 0.09), steel, false)
	# the pump in the middle of the hall
	_block(Vector3(0, 0.55, 0), Vector3(2.0, 1.1, 1.3), steel)
	_block(Vector3(0, 1.35, 0), Vector3(1.1, 0.5, 0.9), steel, false)


func _props() -> void:
	for p: Array in [[-17.0, 11.2, 0.0], [-12.0, 11.2, 0.0], [-3.8, 11.2, 0.0], [4.6, 11.2, 0.0], [12.4, 11.2, 0.0]]:
		_twice("pipe_valve", p[0], p[1], p[2], false, 1.5, 1.2)
	for x: float in [-13.4, -11.4, 2.0, 4.0]:                    # pipes hung along the wall
		for y: float in [2.55, 2.95]:
			var n := prop("pipe_run", Vector3(x, y, 11.25), 0, false, 1.0, Vector3(0, 0, 90))
			n.position.x += 0.98
			var k := prop("pipe_run", Vector3(-x, y, -11.25), 180, false, 1.0, Vector3(0, 0, 90))
			k.position.x -= 0.98
	for p: Array in [[-5.4, 6.7, 4.0], [12.6, 10.4, 184.0], [-15.0, 10.5, 176.0], [3.9, 1.9, 92.0]]:
		_twice("metal_rack", p[0], p[1], p[2])
	for p: Array in [[-10.6, 9.6, 20.0], [1.6, 6.8, -8.0], [16.2, 3.6, 94.0]]:
		_twice("tool_chest", p[0], p[1], p[2], true, 1.25)
	for p: Array in [[-12.4, 7.2, 40.0], [6.8, 9.4, -60.0]]:
		_twice("welding_cart", p[0], p[1], p[2])
	for p: Array in [[-7.0, 9.8, 6.0], [-1.6, 9.0, 84.0], [10.2, 7.4, -8.0], [-18.4, 7.0, 90.0], [-3.2, 1.4, 60.0]]:
		_twice("road_barrier", p[0], p[1], p[2])
	for p: Array in [[-5.9, 10.6, 10.0], [8.4, 10.7, -14.0], [-14.0, 4.4, 30.0]]:
		_twice("military_crate", p[0], p[1], p[2])
		_twice("military_crate", p[0], p[1], p[2] + 11.0, false, 1.0, 0.31)
	for p: Array in [[-19.8, 10.6], [-4.6, 4.7], [14.6, 6.4]]:
		_twice("barrel_blue", p[0], p[1], p[0] * 30.0)
	for p: Array in [[-9.0, 5.75, 0.0], [5.05, 2.6, 90.0]]:
		_twice("power_box", p[0], p[1], p[2], false, 1.5, 1.5)
	for b: Vector3 in [Vector3(-13.6, 0, 9.0), Vector3(4.2, 0, 10.2), Vector3(-16.4, 0, 1.6), Vector3(-1.9, 0, 4.4)]:
		_fuel(b)
		_fuel(Vector3(-b.x, 0, -b.z))


func _arena_dressing() -> void:
	pass


func _lamps() -> void:
	var cold := Color(0.78, 0.94, 1.0)
	var tube := StandardMaterial3D.new()
	tube.albedo_color = Color(0.8, 0.95, 1.0)
	tube.emission_enabled = true
	tube.emission = cold
	tube.emission_energy_multiplier = 2.2
	for p: Array in [[-13.2, 8.5, 0], [-4.4, 8.5, 0], [4.4, 8.5, 1], [13.2, 8.5, 0], [0.0, 2.4, 0]]:
		for s: float in [1.0, -1.0]:
			var at := Vector3(p[0] * s, TOP - 0.08, p[1] * s)
			prop("tube_light", at, 0, false, 1.6)
			_panel_light(at - Vector3(0, 0.10, 0), tube)
			var l := _omni(at - Vector3.UP * 0.5, cold, 3.4, 9.0)
			if p[2] == 1:                                   # one tube in each gallery is dying
				_flicker.append([l, 2.6, at.x * 3.0])
	for s: float in [-1.0, 1.0]:                           # red over the passages
		var l := _omni(Vector3(s * 15.2, 2.9, 0), Color(1.0, 0.14, 0.07), 3.4, 8.0)
		hall.append([l, 3.4, 5.0 + s])
		_flicker.append(hall[-1])
		_omni(Vector3(s * 20.0, 2.6, s * 8.5), Color(1.0, 0.62, 0.30), 2.0, 7.0, true)
		_omni(Vector3(s * 20.0, 2.6, s * -8.5), Color(1.0, 0.62, 0.30), 2.0, 7.0, true)
	_sound_at(&"generator_loop", Vector3(0, 0.6, 0), 1.6, 16.0, -6.0)
	_bed(&"dread_loop", -19.0)


func _panel_light(at: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(1.3, 0.03, 0.06)
	b.material = m
	mi.mesh = b
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _sea() -> void:
	pass


func _boundary() -> void:
	pass
