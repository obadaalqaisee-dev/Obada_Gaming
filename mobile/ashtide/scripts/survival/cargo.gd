class_name Cargo
extends Node3D
## Something carried in the arms: a can of fuel or the case of medicine. The match decides who holds it.

var kind := "fuel"
var holder: Player
var used := false
var _vis: Node3D
var _ring: MeshInstance3D
var _t := randf() * TAU


static func create(k: String) -> Cargo:
	var c := Cargo.new()
	c.kind = k
	return c


func color() -> Color:
	return Color(1.0, 0.36, 0.20) if kind == "fuel" else Color(0.35, 0.95, 1.0)


func _ready() -> void:
	_vis = Node3D.new()
	add_child(_vis)
	if kind == "fuel":
		var red := _mat(Color(0.55, 0.07, 0.04), 0.35)
		var dark := _mat(Color(0.08, 0.08, 0.09), 0.5)
		_box(Vector3(0, 0.21, 0), Vector3(0.34, 0.42, 0.17), red)
		for x: float in [-0.10, 0.10]:
			_box(Vector3(x, 0.21, 0), Vector3(0.05, 0.34, 0.19), red)
		_box(Vector3(0, 0.49, 0), Vector3(0.24, 0.035, 0.05), dark)
		for x: float in [-0.10, 0.10]:
			_box(Vector3(x, 0.455, 0), Vector3(0.035, 0.07, 0.05), dark)
		_box(Vector3(0.15, 0.455, 0), Vector3(0.07, 0.08, 0.07), dark)
	else:
		var m: Node3D = load("res://assets/models/medical_box.glb").instantiate()
		m.scale = Vector3.ONE * 1.15
		_vis.add_child(m)
	var q := PlaneMesh.new()
	q.size = Vector2(1.7, 1.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/textures/ring.png")
	m.albedo_color = color()
	q.material = m
	_ring = MeshInstance3D.new()
	_ring.mesh = q
	_ring.position.y = 0.03
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = 0.4
	m.roughness = rough
	return m


func _box(at: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	mi.mesh = b
	mi.position = at
	_vis.add_child(mi)


func lift(by: Player) -> void:
	holder = by
	_ring.visible = false


func put(at: Vector3) -> void:
	holder = null
	_ring.visible = true
	global_position = at
	rotation = Vector3.ZERO
	_vis.position = Vector3.ZERO
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_t += delta
	if holder and is_instance_valid(holder):      # at the left hip
		var b := Basis(Vector3.UP, holder._body_yaw)
		global_position = holder.global_position + b * Vector3(0.36, 0.62, 0.02)
		rotation.y = holder._body_yaw + PI * 0.5
	else:
		_vis.rotation.y = _t * 0.7
