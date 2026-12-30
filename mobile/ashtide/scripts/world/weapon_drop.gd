class_name WeaponDrop
extends Node3D
## A gun on the ground. Walk over one you already carry to take its ammunition; press the button to take the gun.

const REACH := 1.7

static var _ring: Texture2D

var data: WeaponData
var rounds := 0
var reserve := 0
var life := 25.0
var people: Array[Player] = []
var ask := Callable()          ## set on a guest's phone: the host has to agree before anything changes hands
var _vis: Node3D
var _t := randf() * TAU


static func create(id: StringName, r: int, extra: int, who: Array[Player]) -> WeaponDrop:
	var w := WeaponDrop.new()
	w.data = load("res://data/weapons/%s.tres" % id)
	w.rounds = r
	w.reserve = extra
	w.people = who
	return w


func _ready() -> void:
	add_to_group("gun_drops")
	_vis = data.model.instantiate()
	_vis.scale = Vector3.ONE * 1.2
	_vis.rotation.z = PI * 0.5
	add_child(_vis)
	var g := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.7, 1.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/textures/ring.png")
	m.albedo_color = Color(0.95, 0.80, 0.45, 0.9)
	q.material = m
	g.mesh = q
	g.position.y = 0.03
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)


func _physics_process(delta: float) -> void:
	_t += delta
	life -= delta
	_vis.position.y = 0.42 + sin(_t * 2.0) * 0.05
	_vis.rotation.y = _t * 0.9
	if life < 5.0:
		_vis.visible = fmod(life, 0.4) > 0.15
	if life <= 0.0:
		queue_free()
		return
	for p in people:
		if not p.local:
			continue
		var near := p.alive and p.global_position.distance_to(global_position) < REACH
		if near and p.arsenal.has(data.id):
			_top_up(p)
			return
		if near and (not is_instance_valid(p.near_drop) or p.near_drop.global_position.distance_to(p.global_position) > global_position.distance_to(p.global_position)):
			p.near_drop = self
		elif not near and p.near_drop == self:
			p.near_drop = null


func _top_up(p: Player) -> void:
	if ask.is_valid():
		if p.arsenal.slots.any(func(s: Arsenal.Slot) -> bool: return s.data.id == data.id and s.reserve < s.data.reserve):
			ask.call()
		return
	for s in p.arsenal.slots:
		if s.data.id == data.id:
			if s.reserve >= s.data.reserve:
				return
			s.reserve = mini(s.data.reserve, s.reserve + rounds + reserve)
	p.arsenal.ammo_changed.emit()
	p.match_ref.toast.emit("PICK_AMMO")
	Sfx.play(&"pickup", -5.0)
	queue_free()


## Into the hands; whatever there was no room for stays here instead.
func take(p: Player) -> void:
	if ask.is_valid():
		ask.call()
		return
	var old := p.arsenal.take(data.id, rounds, reserve)
	p.near_drop = null
	if p.local:
		Sfx.play(&"pickup", -3.0)
		p.match_ref.toast.emit(data.name_key)
	if old:
		p.match_ref.leave_gun(old.data.id, old.rounds, old.reserve, global_position, maxf(life, 15.0))
	queue_free()


func _exit_tree() -> void:
	for p in people:
		if is_instance_valid(p) and p.near_drop == self:
			p.near_drop = null
