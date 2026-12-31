class_name ZoneGate
extends Node3D
## A roller shutter between two zones. Only the one that is paid for stays shut until then and shows its price; a free
## one goes up by itself for whoever comes near.

const WIDE := 5.0
const HIGH := 3.3

var index := 0
var is_open := false
var free := false
var _door: Node3D
var _body: StaticBody3D
var _sign: Label3D
var _lamp: OmniLight3D
var _spin := 0.0


static func create(i: int, at: Vector3) -> ZoneGate:
	var g := ZoneGate.new()
	g.index = i
	g.position = at
	return g


func _ready() -> void:
	_door = Node3D.new()
	add_child(_door)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/rust_d.jpg")
	m.normal_enabled = true
	m.normal_texture = load("res://assets/textures/rust_n.jpg")
	m.albedo_color = [Color(0.72, 0.62, 0.40), Color(0.46, 0.60, 0.66)][index]
	m.metallic = 0.5
	m.roughness = 0.55
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.5
	var slat := BoxMesh.new()
	slat.size = Vector3(WIDE, 0.25, 0.16)
	slat.material = m
	var mm := MultiMesh.new()                      # the slats of the shutter, one draw call
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = slat
	mm.instance_count = 13
	for i in 13:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, 0.22), Vector3(0, 0.13 + i * 0.255, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	_door.add_child(mi)
	_body = StaticBody3D.new()                     # not under the navigation region: the floor is baked as if open
	_body.collision_layer = 1
	_body.collision_mask = 0
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(WIDE, HIGH, 0.4)
	c.shape = s
	c.position.y = HIGH * 0.5
	_body.add_child(c)
	add_child(_body)
	for side: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.font = UIKit.font(800)
		l.font_size = 72
		l.pixel_size = 0.0052
		l.outline_size = 16
		l.modulate = UIKit.EMBER
		l.position = Vector3(0, 2.1, side * 0.16)
		l.rotation.y = 0.0 if side > 0.0 else PI
		l.name = "S%d" % int(side)
		_door.add_child(l)
		if side < 0.0:
			_sign = l
	(_door.get_node("S1") as Label3D).visible = false      # only the near side can be read before it opens
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.45, 0.12)
	_lamp.light_energy = 2.0
	_lamp.omni_range = 7.0
	_lamp.position = Vector3(0, 3.5, -1.0)
	add_child(_lamp)


func write(text: String) -> void:
	_sign.text = text


## The sign for people who come from the other side.
func write_back(text: String) -> void:
	var l := _door.get_node("S1") as Label3D
	l.text = text
	l.visible = true


## quietly: it was open before anyone came.
func open(quietly := false) -> void:
	if is_open:
		return
	is_open = true
	_body.collision_layer = 0
	_sign.visible = false
	(_door.get_node("S1") as Label3D).visible = false
	if quietly:
		_door.position.y = HIGH - 0.25
		_door.scale.y = 0.08
		_lamp.light_energy = 0.0
		return
	Sfx.at(&"metal_1", global_position + Vector3.UP * 1.5, 6.0, 0.6)
	Sfx.at(&"siren", global_position + Vector3.UP * 3.0, -4.0 if not Settings.calm_scares else -12.0, 1.3)
	Sfx.at(&"creak", global_position + Vector3.UP * 2.0, 6.0, 0.8)
	var t := create_tween()
	t.tween_property(_door, "position:y", 0.12, 0.12)
	t.tween_property(_door, "position:y", HIGH - 0.25, 2.4).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(_door, "scale:y", 0.08, 2.4).set_trans(Tween.TRANS_SINE)      # rolls up instead of standing above the wall
	t.tween_callback(func() -> void: Sfx.at(&"metal_0", global_position + Vector3.UP * 3.0, 4.0, 0.7))
	t.tween_interval(4.0)
	t.tween_property(_lamp, "light_energy", 0.0, 1.0)


func _process(delta: float) -> void:
	if is_open and _lamp.light_energy > 0.0:
		_spin += delta * 7.0
		_lamp.position = Vector3(sin(_spin) * 1.4, 3.4, -1.0 + cos(_spin) * 0.6)
