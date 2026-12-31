class_name SafeBox
extends Node3D
## The customs safe. Its lamp goes from red to green and the door swings when it gives.

var _door: Node3D
var _lamp: StandardMaterial3D
var _light: OmniLight3D


func _ready() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_texture = load("res://assets/textures/plate_d.jpg")
	steel.albedo_color = Color(0.34, 0.40, 0.44)
	steel.metallic = 0.65
	steel.roughness = 0.4
	steel.uv1_triplanar = true
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.07, 0.08)
	dark.metallic = 0.7
	dark.roughness = 0.35
	_lamp = StandardMaterial3D.new()
	_lamp.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lamp.albedo_color = UIKit.BAD
	for p: Array in [[Vector3(0, 0.75, -0.3), Vector3(1.2, 1.5, 0.08)], [Vector3(-0.57, 0.75, 0), Vector3(0.07, 1.5, 0.66)], [Vector3(0.57, 0.75, 0), Vector3(0.07, 1.5, 0.66)], [Vector3(0, 0.05, 0), Vector3(1.2, 0.1, 0.66)], [Vector3(0, 1.46, 0), Vector3(1.2, 0.08, 0.66)], [Vector3(0, 0.75, 0), Vector3(1.08, 0.04, 0.55)]]:
		_box(self, p[0], p[1], steel)
	_door = Node3D.new()
	_door.position = Vector3(-0.54, 0.75, 0.33)
	add_child(_door)
	_box(_door, Vector3(0.54, 0, 0), Vector3(1.06, 1.36, 0.09), steel)
	for i in 3:
		var spoke := _box(_door, Vector3(0.62, 0.05, 0.08), Vector3(0.34, 0.035, 0.035), dark)
		spoke.rotation.z = i * PI / 3.0
	_box(_door, Vector3(0.62, 0.42, 0.06), Vector3(0.22, 0.07, 0.03), _lamp)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 1.4, 0.9)
	_light.omni_range = 4.5
	_light.light_color = UIKit.BAD
	_light.light_energy = 1.6
	add_child(_light)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(1.2, 1.5, 0.75)
	c.shape = s
	c.position.y = 0.75
	body.add_child(c)
	add_child(body)


func _box(to: Node3D, at: Vector3, size: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	mi.mesh = b
	mi.position = at
	to.add_child(mi)
	return mi


func open() -> void:
	_lamp.albedo_color = UIKit.GOOD
	_light.light_color = UIKit.GOOD
	Sfx.at(&"latch", global_position + Vector3.UP, 5.0, 0.5)
	Sfx.at(&"creak", global_position + Vector3.UP, 4.0, 1.1)
	create_tween().tween_property(_door, "rotation:y", -1.9, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
