class_name Pickup
extends Node3D
## Floating supply that is collected on contact.

signal taken(kind: String)

var kind := "ammo"
var player: Player
var anyone: Array[Player] = []   ## when set, every person here can take it
var taker: Player
var life := 40.0
var _t := randf() * TAU
var _vis: Node3D


static func create(k: String, p: Player) -> Pickup:
	var n := Pickup.new()
	n.kind = k
	n.player = p
	return n


func _ready() -> void:
	var path: String = {"ammo": "ammo_box", "health": "medical_box", "bandage": "medical_box", "shotgun": "shotgun"}[kind]
	_vis = load("res://assets/models/%s.glb" % path).instantiate()
	_vis.scale = Vector3.ONE * {"ammo": 1.7, "health": 1.0, "bandage": 0.8, "shotgun": 1.25}[kind]
	add_child(_vis)
	var g := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1.5, 1.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/textures/ring.png")
	m.albedo_color = {"ammo": Color(1, 0.6, 0.2), "health": Color(0.3, 1, 0.5), "bandage": Color(0.3, 1, 0.5), "shotgun": Color(1, 0.45, 0.15)}[kind]
	q.material = m
	g.mesh = q
	g.position.y = 0.03
	add_child(g)
	if kind == "shotgun":
		life = INF


func _physics_process(delta: float) -> void:
	_t += delta
	life -= delta
	_vis.position.y = 0.55 + sin(_t * 2.4) * 0.07
	_vis.rotation.y = _t * 1.3
	if life < 5.0:
		_vis.visible = fmod(life, 0.4) > 0.15
	if life <= 0.0:
		queue_free()
		return
	for p: Player in (anyone if not anyone.is_empty() else [player] as Array[Player]):
		if p == null or not p.alive or global_position.distance_to(p.global_position) >= 1.35:
			continue
		if kind == "health" and p.health >= p.max_health:
			continue
		if kind == "bandage" and p.bandages >= SurvivalRules.MOST_BANDAGES:
			continue
		taker = p
		taken.emit(kind)
		queue_free()
		return
