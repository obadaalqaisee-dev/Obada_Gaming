class_name BuyPoint
extends Node3D
## A place to spend money: a lit locker on the wall with the goods on it. It only describes itself; the match sells.

const COLORS := {"gun": Color(1.0, 0.50, 0.14), "ammo": Color(1.0, 0.84, 0.28), "bandage": Color(0.26, 1.0, 0.52)}
const REACH := 2.1

var kind := "ammo"               ## "ammo", "bandage" or a weapon id
var zone := 0
var stock := -1                  ## -1 sells for ever; the rare gun is there once
var _tag: Label3D
var _goods: Node3D


static func create(k: String, z: int) -> BuyPoint:
	var b := BuyPoint.new()
	b.kind = k
	b.zone = z
	b.stock = 1 if k == "lmg" else -1
	return b


func is_gun() -> bool:
	return SurvivalRules.GUNS.has(kind)


func color() -> Color:
	return COLORS.gun if is_gun() else COLORS[kind]


func price() -> int:
	return SurvivalRules.GUNS[kind] if is_gun() else (SurvivalRules.BANDAGE if kind == "bandage" else 0)


func name_key() -> String:
	return "WPN_" + kind.to_upper() if is_gun() else {"ammo": "PICK_AMMO", "bandage": "BANDAGE"}[kind]


## Where a buyer stands.
func stand() -> Vector3:
	return global_position + global_basis.z * 0.95


func _ready() -> void:
	add_to_group("shops")
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.10, 0.115, 0.13)
	steel.metallic = 0.6
	steel.roughness = 0.45
	var lit := StandardMaterial3D.new()
	lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lit.albedo_color = color()
	lit.disable_fog = true
	var glow := StandardMaterial3D.new()             # a lit back wall, so the goods stand out in the dark
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = color().lerp(Color(0.05, 0.07, 0.09), 0.72)
	var wide := 1.7 if is_gun() else 1.2
	_box(Vector3(0, 1.1, -0.22), Vector3(wide, 2.2, 0.10), steel)
	_box(Vector3(0, 1.32, -0.165), Vector3(wide - 0.12, 0.86, 0.02), glow)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * wide * 0.5, 1.1, -0.15), Vector3(0.045, 2.2, 0.05), lit)
	_box(Vector3(0, 2.2, -0.15), Vector3(wide, 0.045, 0.05), lit)
	if is_gun():
		var d: WeaponData = load("res://data/weapons/%s.tres" % kind)
		_goods = d.model.instantiate()
		_goods.scale = Vector3.ONE * 1.25
		_goods.rotation.y = PI * 0.5
		_goods.position = Vector3(-0.35, 1.2, -0.05)
		add_child(_goods)
	else:
		_box(Vector3(0, 0.45, 0.0), Vector3(0.95, 0.9, 0.42), steel)
		_goods = load("res://assets/models/%s.glb" % {"ammo": "ammo_box", "bandage": "medical_box"}[kind]).instantiate()
		_goods.scale = Vector3.ONE * {"ammo": 1.9, "bandage": 1.05}[kind]
		_goods.position = Vector3(0, 0.9, 0.0)
		add_child(_goods)
	for mi: MeshInstance3D in _goods.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if src:
				var c := src.duplicate() as BaseMaterial3D
				c.emission_enabled = true
				c.emission = Color(0.75, 0.75, 0.75)
				c.emission_texture = src.albedo_texture
				c.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				c.emission_energy_multiplier = 0.9
				mi.set_surface_override_material(i, c)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(wide, 2.2, 0.5)
	c.shape = sh
	c.position = Vector3(0, 1.1, -0.05)
	body.add_child(c)
	add_child(body)
	var q := PlaneMesh.new()
	q.size = Vector2(1.9, 1.9)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = load("res://assets/textures/ring.png")
	m.albedo_color = Color(color(), 0.6)
	q.material = m
	var g := MeshInstance3D.new()
	g.mesh = q
	g.position = Vector3(0, 0.035, 0.95)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	_tag = Label3D.new()
	_tag.font = UIKit.font(800)
	_tag.font_size = 56
	_tag.line_spacing = -22.0
	_tag.pixel_size = 0.0036
	_tag.outline_size = 14
	_tag.modulate = color().lerp(Color.WHITE, 0.35)
	_tag.position = Vector3(0, 1.98, -0.10)
	_tag.visibility_range_end = 17.0
	add_child(_tag)
	refresh()
	Settings.changed.connect(refresh)


func _box(at: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = m
	mi.mesh = b
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func refresh() -> void:
	var cost := "%d$" % price() if price() > 0 else ""
	_tag.text = tr("SOLD_OUT") if stock == 0 else (tr(name_key()) + ("\n\u200e" + cost if cost != "" else ""))
	_goods.visible = stock != 0
